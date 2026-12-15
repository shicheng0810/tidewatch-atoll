/* Check the actual zip under file:// with the network fully disconnected. */
import { engine, offlineContext, openBrowser, suffix } from './local_browser.mjs';
import { execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { strict as assert } from 'node:assert';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { createHash } from 'node:crypto';

const version = JSON.parse(readFileSync('package.json')).version;
const root = 'build/classroom/' + version;
const source = root + '/Tidewatch-Teacher-' + version + '.zip';
const samples = JSON.parse(readFileSync('game/content/radio.json'));
const checksum = (f) => createHash('sha256').update(readFileSync(f)).digest('hex');
const qa = 'build/qa/teacher-desk' + suffix;
mkdirSync(qa, { recursive: true });
assert.equal(checksum(source), readFileSync(source + '.sha256', 'utf8').split(' ')[0]);
const folder = mkdtempSync(join(tmpdir(), 'tidewatch-desk-'));
const base = join(folder, 'Tidewatch Teacher');
const browser = await openBrowser();
try {
  execFileSync('python3', ['-I', '-m', 'zipfile', '-e', source, folder]);
  const url = (name) => pathToFileURL(join(base, name)).href;
  const profile = await offlineContext(browser, { viewport: { width: 1440, height: 945 } });
  const errors = [];
  profile.on('request', (r) => {
    // WebKit can expose a local media buffer as a null-origin blob.
    if (!r.url().startsWith('file:') && !r.url().startsWith('blob:null/')) errors.push(r.url());
  });
  profile.on('weberror', (e) => errors.push(e.error().message));
  profile.on('console', (m) => {
    if (m.type() === 'error') errors.push(m.text());
  });
  const page = await profile.newPage();
  const at = (selector) => page.locator(selector);
  await page.goto(url('Start here.html'));
  const expected = ['Wind Gap', 'Twin Beacons', 'Sun Shoal', 'Ice Reach'];
  assert.equal(await at('#islands button').count(), 4);
  assert.equal(await at('#experiments button').count(), 2);
  assert.equal(
    checksum(join(base, 'Tidewatch-classroom.pdf')),
    checksum('output/pdf/Tidewatch-classroom.pdf'),
  );
  assert.equal(
    checksum(join(base, 'Tidewatch-review.html')),
    checksum('output/teacher/Tidewatch-review.html'),
  );
  for (const name of ['', '-preview']) {
    const file = 'Tidewatch-lesson' + name + '.mp4';
    assert.equal(checksum(join(base, 'media', file)), checksum(join(root, file)));
    const streams = JSON.parse(
      execFileSync('ffprobe', [
        '-v',
        'error',
        '-show_entries',
        'stream=codec_name,width,height:stream_tags=language',
        '-of',
        'json',
        join(base, 'media', file),
      ]),
    ).streams;
    assert.deepEqual(
      streams.map((s) => s.codec_name),
      ['h264', 'aac', 'mov_text'],
    );
    assert.deepEqual(
      streams.slice(1).map((s) => s.tags.language),
      ['eng', 'eng'],
    );
    assert.equal(streams[0].width, 1920);
    assert.equal(streams[0].height, 1080);
  }
  for (const [i, key] of ['wind', 'twins', 'thin', 'ice'].entries()) {
    await at('#islands button').nth(i).click();
    assert.equal(await at('#strip').getAttribute('href'), 'Tidewatch-classroom.pdf#page=7');
    assert.match(await at('#review').getAttribute('href'), new RegExp('island-' + (i + 1) + '$'));
    const ready = profile.waitForEvent('page');
    await at('#review').click();
    const review = await ready;
    await review.waitForSelector('#units button[aria-pressed=true]');
    assert.match(
      await review.locator('#units button[aria-pressed=true]').textContent(),
      new RegExp(expected[i]),
    );
    await review.close();
    for (let j = 0; j < 2; j++) {
      await at('#experiments button').nth(j).click();
      await page.waitForFunction(
        () => document.getElementById('shot').complete && document.getElementById('shot').naturalWidth > 0,
      );
      const selected = await at('#shot').getAttribute('src');
      assert.equal(await at('#zoom').getAttribute('href'), url(selected));
      assert.equal(await at('#original').getAttribute('href'), url(selected));
      assert.doesNotMatch(await at('body').innerText(), /\p{Script=Han}/u);
      await at('#slow').setChecked(j === 1);
      assert.equal(selected, 'media/' + key + '-' + j + '.png');
      assert.equal(
        checksum(join(base, selected)),
        // Compare the frozen package to its companion folder. A fresh
        // Playwright capture can have a different frame of the animated sea.
        checksum(join(root, 'teacher-kit', selected)),
      );
      assert.equal(await at('#quote').textContent(), samples['island_' + key + '_' + (j ? 'two' : 'one')]);
      assert.equal(await at('#voice').getAttribute('src'), 'media/' + key + '-' + j + '.m4a');
      await at('#listen').click();
      await page.waitForFunction(() => {
        const a = document.getElementById('voice');
        return a.currentTime > 0.08 && !a.paused && a.duration > 2;
      });
      await at('#listen').click();
      assert.ok(await at('#voice').evaluate((e) => e.paused));
      assert.equal(await at('#voice').evaluate((e) => e.playbackRate), j === 1 ? 0.8 : 1);
      if (j) await at('.station').screenshot({ path: qa + '/' + key + '.png' });
    }
  }
  for (const [name, duration, n, chapters] of [
    ['preview', 134.76, 42, 9],
    ['full', 263.28, 88, 8],
    ['preview', 134.76, 42, 9],
  ]) {
    await at('#' + name).click();
    await page.waitForFunction(() => {
      const v = document.getElementById('demo');
      return v.videoWidth === 1920 && v.currentTime > 0.08 && !v.paused;
    });
    assert.ok(Math.abs((await at('#demo').evaluate((e) => e.duration)) - duration) < 0.15);
    assert.equal(await at('#chapters button').count(), chapters);
    assert.equal(await at('#player').getAttribute('href'), await at('#demo').getAttribute('src'));
    for (let index = 0; index < chapters; index++) {
      await at('#chapters button').nth(index).click();
      await page.waitForFunction((i) => {
        const v = document.getElementById('demo');
        return (
          !v.seeking &&
          v.readyState > 1 &&
          document.querySelectorAll('#chapters button')[i].getAttribute('aria-current') === 'true'
        );
      }, index);
    }
    const rows = await page.evaluate(
      (name) => JSON.parse(document.querySelector('#kit').textContent).captions[name],
      name,
    );
    assert.equal(rows.length, n);
    assert.ok(
      rows.every(
        ([a, b, en], i) =>
          a < b && b < duration && (!i || a >= rows[i - 1][1]) && /^\[(Pixel|Player)\] /.test(en),
      ),
    );
    const row = rows.find(([a]) => a > 26);
    await at('#demo').evaluate((e, t) => {
      e.pause();
      e.currentTime = t;
    }, row[0] + 0.54);
    await page.waitForFunction((words) => document.getElementById('en').textContent === words, row[2]);
    assert.equal(await at('#cc option').count(), 2);
    assert.equal(rows.filter((r) => r[2].startsWith('[Player]')).length, name === 'full' ? 25 : 11);
    await at('#film').screenshot({ path: qa + '/' + name + '.png' });
    for (const mode of ['none', 'en']) {
      await at('#cc').selectOption(mode);
      assert.equal(await at('#lines').isHidden(), mode === 'none');
      assert.equal(await at('#en').textContent(), mode === 'en' ? row[2] : '');
    }
  }
  const manual = await profile.newPage();
  await manual.goto(url('manual.html') + '#speech');
  assert.match(await manual.locator('#speech').textContent(), /What to say/);
  assert.equal(await manual.locator('table').count(), 3);
  assert.doesNotMatch(await manual.locator('body').innerText(), /[*][*]|^#|\p{Script=Han}/mu);
  const plans = await profile.newPage();
  const words = await profile.newPage();
  await plans.goto(url('plan.html') + '#time');
  assert.equal(await plans.locator('table').count(), 3);
  assert.match(await plans.locator('body').innerText(), /75 minutes/);
  assert.equal(await at('a[href="plan.html#time"]').count(), 1);
  assert.equal(await at('a[href="words.html"]').count(), 1);
  await words.goto(url('words.html'));
  const pick = words.locator('#pick');
  const lesson = (id) => words.locator('#' + id);
  const cues = JSON.parse(readFileSync('tools/class_words.json')).flatMap(([, group]) => group);
  assert.equal(cues.length, 34);
  assert.equal(await pick.inputValue(), 'likely');
  assert.equal(await words.locator('#all button').count(), cues.length);
  for (const [id, label, ask] of cues) {
    await pick.selectOption(id);
    assert.equal(await lesson('question').textContent(), '“' + ask + '”');
    assert.equal(await words.locator('#all [aria-current=true]').textContent(), label);
    for (const [button, line, kind] of [
      ['define', 'definition', 'word'],
      ['show', 'example', 'example'],
    ]) {
      assert.equal(await lesson(line).textContent(), samples[kind + '_' + id]);
      const duration = [];
      for (const speed of ['radio', 'slow']) {
        const src = 'media/' + (speed === 'slow' ? 'slow_' : '') + kind + '_' + id + '.m4a';
        assert.equal(checksum(join(base, src)), checksum(join(root, 'teacher-kit', src)));
        if (speed === 'radio') {
          if (await lesson('slower').isChecked()) {
            await words.locator('input[value="radio"]').check();
          }
          await lesson(button).click();
        } else {
          await lesson('slower').check();
        }
        await words.waitForFunction(
          (file) => {
            const a = document.getElementById('player');
            return a.currentTime > 0.04 && !a.paused && a.duration > 1.0 && a.src.endsWith(file);
          },
          src,
          { timeout: 6000 },
        );
        assert.equal(await words.locator('.listen[aria-pressed=true]').count(), 1);
        duration.push(await lesson('player').evaluate((el) => el.duration));
      }
      assert.ok(duration[1] > duration[0] * 1.1, JSON.stringify({ id, kind, duration }));
    }
  }
  await lesson('next').click();
  assert.equal(await pick.inputValue(), cues[0][0]);
  assert.ok(await lesson('player').evaluate((a) => a.paused));
  await lesson('prev').click();
  assert.equal(await pick.inputValue(), cues.at(-1)[0]);
  await words.getByRole('button', { name: 'Likely', exact: true }).click();
  assert.equal(await pick.inputValue(), 'likely');
  await lesson('define').click();
  await lesson('define').click();
  assert.equal(await words.locator('.listen[aria-pressed=true]').count(), 0);
  await words.evaluate(() => scrollTo(0, 0));
  if (engine === 'chromium') {
    const paper = join(qa, 'class-words-print.pdf');
    await words.pdf({
      path: paper,
      format: 'Letter',
      margin: { top: '0.5in', bottom: '0.5in', left: '0.55in', right: '0.55in' },
    });
    const printed = execFileSync('pdftotext', [paper, '-']).toString();
    assert.equal(printed.split('\f').filter((p) => p.trim()).length, 6);
    assert.equal(printed.match(/Example ·/g).length, 34);
  }
  await at('#islands button').first().click();
  for (const width of [1920, 1440, 1280, 1024, 900, 816, 768, 620, 480, 390, 360, 320]) {
    for (const p of [page, manual, plans, words]) {
      await p.setViewportSize({ width, height: 900 });
      assert.ok(
        await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1),
        p.url().split('/').pop() + ' overflow ' + width,
      );
    }
    if ([1440, 390].includes(width)) {
      for (const [name, p] of [
        ['overview', page],
        ['manual', manual],
        ['words', words],
        ['plans', plans],
      ]) {
        await p.evaluate(() => scrollTo(0, 0));
        await p.screenshot({ path: qa + '/' + name + '-' + width + '.png', fullPage: true });
      }
    }
  }
  assert.deepEqual(errors, []);
  console.log(
    'PASS: offline teacher ZIP, 4 lesson plans, 136 word clips at two speeds, 8 voiced experiments, 4 matching review forms, 2 English films, 130 captions, 17 chapter links, 12 widths and no network.',
  );
} finally {
  await browser.close();
  rmSync(folder, { recursive: true, force: true });
}
