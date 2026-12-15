// Run the actual release WASM at wall-clock speed, with no in-game test API.
// DURATION=3600 schedules a full hour. Default is an accelerated human-input run.
import { session } from './browser.mjs';
import { PNG } from 'pngjs';
import { readFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { strict as assert } from 'node:assert';
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
const keycaps = ['q', 'y', 'p', 'Space', 'z'];
const N = keycaps.length;
const seconds = Math.max(0, Number(process.env.DURATION || 0));
const label = process.env.RUN_ID || (seconds ? 'long-' + seconds : 'class');
assert.match(label, /^[a-z0-9_-]+$/i);
const folder = 'build/' + label;
mkdirSync(folder, { recursive: true });
const weather = JSON.parse(readFileSync('tests/weather.json')).streams;
const log = JSON.parse(readFileSync('game/content/season.json')).log;
const strips = (stage) =>
  keycaps.map(
    (_, i) =>
      log
        .slice(i * 6, (i + 1) * 6)
        .filter((d) => d[0] === 'gusty' && d[1] === 'dark' && (!stage || d[2] === 'storm')).length,
  );
const fill = (n) => keycaps.map(() => n);
const steps = [];
function ack(id, tag = 'next') {
  steps.push({ id, tag });
}
function vote(id, values, tag = 'vote', withReading = true) {
  steps.push({ id, tag, values: Array.isArray(values) ? values : fill(values) });
  if (withReading) ack(id, 'read');
}
function leg(id, flags, beat = 3.45) {
  steps.push({ id, tag: 'sail', flags, beat });
  ack(id, 'land');
}
vote(0, [0, 1, 0, 1, 1], 'boast');
ack(1);
leg(2, Array(7).fill(true));
ack(3);
vote(4, [0, 0, 0, 0, 0], 'wrong-count');
vote(4, strips(0), 'count');
vote(5, strips(1), 'storms');
vote(6, 0);
leg(
  7,
  [0, 1, 2, 4, 3, 6, 5, 0].map((j) => weather.s4[j][6] * 2 > weather.s4[j][5]),
  4.33,
);
ack(8);
for (let i = 0; i < 6; i++) {
  vote(9 + i + (i >= 3 ? 1 : 0), weather.s3[i][9] - 1, 'cargo');
  if (i === 2) vote(12, 1);
}
vote(16, 1, 'estimate', false);
ack(17, 'audit');
vote(18, 1);
ack(19);
vote(20, [0, 0, 1, 0, 1]);
vote(21, 0);
leg(22, [1, 0, 1, 0, 0, 1, 1, 0]);
vote(23, 2);
ack(24);
for (let i = 0; i < 12; i++) {
  if (i === 6) leg(31, Array(7).fill(true));
  vote(25 + i + (i >= 6 ? 1 : 0), [3, 2, 0, 3, 1, 1, 2, 1, 1, 1, 1, 3][i], 'match');
}
ack(38);
vote(39, [0, 0, 1, 1, 1], 'split-vote');
vote(39, 1, 'corrected');
vote(40, [0, 0, 0, 0, 1]);
vote(41, 2);
vote(42, 2, 'transfer');
const result = { seats: N, steps: steps.length, seconds, checkpoints: [], resources: [], errors: [] };
const save = () => writeFileSync(folder + '/result.json', JSON.stringify(result, null, 2) + '\n');
const digest = (buffer) => createHash('sha256').update(buffer).digest('hex');
result.package = digest(readFileSync((process.env.TW_SITE || 'build/web') + '/index.pck'));
result.loader = digest(readFileSync((process.env.TW_SITE || 'build/web') + '/index.js'));
result.engine = digest(readFileSync((process.env.TW_SITE || 'build/web') + '/index.wasm'));
const start = performance.now();
const time = () => Math.round((performance.now() - start) / 1000);
await session(async ({ page, errors, browser, click, wait, settle }) => {
  const cdp = await browser.newBrowserCDPSession();
  const tab = await page.context().newCDPSession(page);
  async function profile() {
    const info = await cdp.send('SystemInfo.getProcessInfo');
    const renderer = info.processInfo.filter((p) => p.type === 'renderer');
    const rss = renderer.map((p) => {
      try {
        return (
          Number(execFileSync('/bin/ps', ['-p', String(p.id), '-o', 'rss='], { encoding: 'utf-8' }).trim()) ||
          0
        );
      } catch {
        return 0;
      }
    });
    result.resources.push({
      at: time(),
      rssKiB: rss,
      jsBytes: (await tab.send('Runtime.getHeapUsage')).usedSize,
      rendererSec: renderer.map((p) => Math.round(p.cpuTime)),
    });
  }
  async function snapshot(tag) {
    const frame = await page.screenshot({ path: folder + '/' + tag + '.png' });
    assert.ok(frame.length > 50000, 'blank canvas at ' + tag);
    return digest(frame);
  }
  const press = async (k) => {
    await page.keyboard.press(k, { delay: 29 });
  };
  async function hands(values = fill(0)) {
    for (let j = 0; j <= Math.max(...values); j++) {
      for (let i = 0; i < N; i++) if (j <= values[i]) await press(keycaps[i]);
      if (j < Math.max(...values)) await wait(140);
    }
  }
  async function read() {
    const raw = await page.evaluate(async () => {
      const done = (req) =>
        new Promise((ok, fail) => {
          req.onsuccess = () => ok(req.result);
          req.onerror = () => fail(req.error);
        });
      const db = await done(indexedDB.open('/userfs'));
      const record = await done(
        db
          .transaction('FILE_DATA')
          .objectStore('FILE_DATA')
          .get('/userfs/godot/app_userdata/Tidewatch Atoll/voyages/crew.tws'),
      );
      db.close();
      return record ? new TextDecoder().decode(record.contents) : '';
    });
    if (!raw) return null;
    const [checksum, content] = raw.split('\n');
    assert.equal(digest(content), checksum, 'bad IndexedDB checksum');
    return JSON.parse(content);
  }
  async function checkpoint(n) {
    let data = null;
    for (let attempt = 0; attempt < 65; attempt++) {
      data = await read();
      if (data && data.events.length >= n) break;
      await wait(220);
    }
    assert.ok(data, 'save not found');
    assert.equal(data.events.length, n, 'missed or extra action at ' + n);
    assert.equal(data.first, N);
    if (!n) return data;
    const step = steps[n - 1];
    const [id, crew, values] = data.events.at(-1);
    assert.equal(id, step.id, 'wrong lesson step');
    assert.equal(crew, N);
    if (step.values) assert.deepEqual(values, step.values, 'wrong input ' + id);
    else if (step.flags)
      assert.deepEqual(values, Array(step.flags.length * N).fill(1), 'mistimed channel input ' + id);
    else assert.equal(values.length, 0);
    const record = { n, id, at: time(), tag: step.tag };
    if (step.flags) record.caught = values.reduce((a, b) => a + b, 0);
    result.checkpoints.push(record);
    if (n % 5 === 0 || step.flags || n === steps.length)
      console.log(time() + 's', n, 'of', steps.length, step.tag, 'step', id);
    save();
    return data;
  }
  try {
    await click(351, 601);
    await hands();
    await wait(390);
    await press('Enter');
    await wait(700);
    await hands();
    await wait(2040);
    await checkpoint(0);
    await snapshot('opening');
    await page.context().setOffline(true);
    result.offlineFrom = time();
    await profile();
    const started = performance.now();
    for (const [i, s] of steps.entries()) {
      const scheduled = started + (1000 * seconds * (i + 1)) / steps.length;
      const remaining = (scheduled - performance.now()) / 1000;
      const actionTime = s.flags ? s.flags.length * s.beat + 3 : s.values ? 3.35 : 1.4;
      if (i === 0) {
        // Four votes must remain pending until the absent player joins.
        for (let j = 0; j < N - 1; j++) {
          for (let x = 0; x <= s.values[j]; x++) {
            await press(keycaps[j]);
            await wait(150);
          }
        }
        await wait(Math.max(2810, (remaining - actionTime - 1.2) * 1000));
        await checkpoint(0);
        await snapshot('waiting-for-five');
        await press(keycaps[4]);
        await wait(170);
        await press(keycaps[4]);
      } else {
        await wait(Math.max(s.tag === 'audit' ? 9500 : 550, (remaining - actionTime) * 1000));
        await hands(s.values);
      }
      if (s.flags) {
        await wait(1980);
        let epoch = performance.now();
        for (let j = 0; j < s.flags.length; j++) {
          const next = epoch + (j + 0.41) * s.beat * 1000;
          await wait(Math.max(15, next - performance.now()));
          if (s.flags[j]) await hands();
          if (j === 1) {
            await snapshot('channel-' + s.id);
            if (s.id === 2) {
              await press('Escape');
              await wait(930);
              const frozen = await snapshot('pause');
              await wait(seconds ? 8800 : 1150);
              assert.equal(await snapshot('pause-after'), frozen, 'pause moved');
              await press('Escape');
              epoch += seconds ? 9840 : 2180;
            }
          }
        }
      }
      if (s.values) await wait(2480);
      if (!s.values && !s.flags) await wait(980);
      await checkpoint(i + 1);
      if (i % 8 === 0 || i === steps.length - 1) {
        await profile();
        await snapshot('after-' + String(i + 1).padStart(2, '0'));
      }
      assert.deepEqual(errors, []);
    }
    result.offlineUntil = time();
    const completed = await read();
    assert.equal(completed.events.at(-1)[0], 42);
    await wait(666);
    await click(366, 644);
    await snapshot('report');
    await page.context().setOffline(false);
    await page.reload();
    await settle();
    assert.deepEqual(await read(), completed, 'reload changed saved history');
    await click(351, 601);
    await click(801, 558);
    await snapshot('reopened');
    await click(367, 640);
    await snapshot('reopened-report');
    // Compare only the opaque evidence area. Water and fireworks move
    // outside it. A wrong first vote stays amber after the corrected vote.
    const reports = ['report', 'reopened-report'].map((name) =>
      PNG.sync.read(readFileSync(folder + '/' + name + '.png')),
    );
    const rgb = (image, x, y) =>
      image.data.toString('hex', (y * image.width + x) * 4, (y * image.width + x) * 4 + 3);
    for (const shot of reports) {
      assert.equal(rgb(shot, 210, 238), 'fff6d9', 'lost split first vote');
      assert.equal(rgb(shot, 210, 298), 'dff2ec', 'lost second result');
    }
    let different = 0;
    for (let y = 148; y < 579; y++) {
      for (let x = 200; x < 1080; x++) {
        const at = (y * 1280 + x) * 4;
        for (let c = 0; c < 3; c++) {
          if (Math.abs(reports[0].data[at + c] - reports[1].data[at + c]) > 3) {
            different++;
            break;
          }
        }
      }
    }
    result.differentReportPixels = different;
    assert.ok(different < 20, 'reloaded report differs in ' + different + ' pixels');
    assert.deepEqual(errors, []);
    result.finishedAt = time();
    result.status = 'PASS';
    console.log(
      'PASS: ' +
        N +
        ' seats, ' +
        steps.length +
        ' persisted events, offline for ' +
        (result.offlineUntil - result.offlineFrom) +
        's, reload intact.',
    );
  } catch (e) {
    result.errors.push(String(e), ...errors);
    result.status = 'FAIL';
    await snapshot('failure').catch(() => {});
    throw e;
  } finally {
    save();
  }
});
