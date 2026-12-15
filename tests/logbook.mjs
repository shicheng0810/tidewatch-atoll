// Synthetic result packets through the classroom's real record viewer and CSV writer.
// No model, game, microphone, school records, system clock changes or network.
import { chromium } from 'playwright';
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';

const start = Date.UTC(2026, 11, 1, 14);
const day = 86400000;
const local = new URL('../radio/studio.html', import.meta.url);
const browser = await chromium.launch({ headless: true, args: ['--disable-gpu'] });
try {
  const context = await browser.newContext({ offline: true });
  const page = await context.newPage();
  const errors = [];
  page.on('pageerror', (e) => errors.push(e.message));
  page.setDefaultTimeout(6000);
  async function boot() {
    await page.goto(local.href);
    await page.addScriptTag({ path: 'radio/logbook.js' });
    await page.evaluate(() => {
      const seats = document.querySelector('#people');
      for (let n = 1; n <= 10; n++) seats.add(new Option(String(n), String(n)));
    });
  }
  async function choose(group, size, course = 'unit0') {
    await page.selectOption('#people', String(size));
    await page.selectOption('#group', group);
    await page.selectOption('#course', 'unit0');
    await page.evaluate(() => window.IslandLog.update());
    await page.selectOption('#course', course);
    await page.evaluate(() => window.IslandLog.update());
  }
  async function complete(from, to = from) {
    return page.evaluate(
      ([first, last]) => {
        const log = window.IslandLog;
        const n = Number(document.querySelector('#people').value);
        const originalClock = Date.now;
        try {
          Date.now = () => first;
          const p = log.packet(document.querySelector('#course').value, n, 0);
          const review = p.unit === -1;
          const sample = {
            v: 1,
            unit: review ? p.previous : p.unit,
            previous: p.previous,
            sequence: p.sequence,
            review,
            seats: Array.from({ length: n }, () => [
              ...(review ? [-1, -1, 0, -1, -1, 0] : [1, -1, 0, 1, 1, 0]),
              -1,
              -1,
              0,
              ...(p.previous < 0 ? [-1, -1, 0] : [1, 1, 0]),
            ]),
            wordHelp: Array.from({ length: n }, () => [0, 0, 0, 0]),
          };
          Date.now = () => last;
          log.collect(sample);
          log.collect(sample); // Repeated state notification must be idempotent.
          return p;
        } finally {
          Date.now = originalClock;
        }
      },
      [from, to],
    );
  }
  const rows = (key) =>
    page.evaluate((k) => JSON.parse(localStorage.getItem('tidewatch.islands.1.' + k) || '[]'), key);
  const open = () => page.evaluate(() => window.IslandLog.open());
  const close = () => page.click('#record button[value=close]');
  async function receipt() {
    await open();
    const message = await page.textContent('#reviewStatus');
    const [csv] = await Promise.all([page.waitForEvent('download'), page.click('#saveCsv')]);
    const data = readFileSync(await csv.path(), 'utf8')
      .trim()
      .split(/\r?\n/);
    const gap = data[0].split(',').indexOf('Review gap hours');
    assert.ok(gap >= 0);
    const hours = [...new Set(data.slice(1).map((r) => r.split(',')[gap]))];
    await close();
    console.log(message, 'CSV hours:', hours.join(','));
    return { message, hours };
  }
  await boot();
  for (const [group, wait, label, expected] of [
    ['A', day - 60000, /Practice only\. Under 24 hours/, '23'],
    ['B', day, /Delayed review/, '24'],
    ['C', day + 60000, /Delayed review/, '24'],
  ]) {
    await choose(group, 5);
    await complete(start - 300000, start);
    await choose(group, 5, 'recall');
    const p = await complete(start + wait, start + wait + 120000);
    assert.equal(p.previous, 0);
    await boot();
    await choose(group, 5);
    const r = await receipt();
    assert.match(r.message, label);
    assert.deepEqual(r.hours, [expected]);
    assert.equal((await rows(group + '-5')).length, 2);
  }

  // Historic entries have no start time. Keep the marks, avoid inferring a delay.
  await page.evaluate(() => {
    const k = 'tidewatch.islands.1.B-5';
    const log = JSON.parse(localStorage.getItem(k));
    for (const r of log) {
      delete r.started;
      delete r.wordHelp;
    }
    localStorage.setItem(k, JSON.stringify(log));
  });
  await choose('B', 5);
  const old = await receipt();
  assert.match(old.message, /Review gap unknown/);
  assert.deepEqual(old.hours, ['—']);
  await choose('B', 5, 'recall');
  await complete(start + 3 * day, start + 3 * day - 1000);
  const changed = await receipt();
  assert.match(changed.message, /Review gap unknown/);
  assert.deepEqual(changed.hours, ['—']);

  // The rolling history cap must work for a full crew and stay scoped to the group.
  await choose('A', 10);
  for (let i = 0; i < 13; i++) await complete(start + i * 60000);
  const ledger = await rows('A-10');
  assert.deepEqual(
    ledger.map((r) => r.sequence),
    Array.from({ length: 12 }, (_, i) => i + 1),
  );
  await choose('temp', 10);
  await complete(start);
  assert.deepEqual(await rows('temp-10'), []);
  await boot();
  await choose('temp', 10);
  assert.equal(await page.textContent('#showLog'), 'Reports');
  await choose('A', 10);
  await open();
  assert.equal(await page.locator('#histories option').count(), 12);
  assert.equal(await page.locator('#results tr').count(), 10);
  await page.click('#erase');
  await page.click('#eraseYes');
  assert.deepEqual(await rows('A-10'), []);
  assert.equal((await rows('A-5')).length, 2);
  assert.equal((await rows('B-5')).length, 3);
  // A refused write leaves a temporary, exportable result and the previous file intact.
  await choose('C', 5);
  const before = await rows('C-5');
  await page.evaluate(() => {
    Storage.prototype.setItem = () => {
      throw new DOMException('Test only', 'QuotaExceededError');
    };
  });
  await complete(start + 3 * day);
  await open();
  assert.match(await page.textContent('#storageNote'), /temporary/i);
  assert.equal(await page.locator('#histories option').count(), 3);
  await close();
  assert.deepEqual((await receipt()).hours, ['47']);
  assert.deepEqual(await rows('C-5'), before);
  await boot();
  await choose('C', 5);
  assert.equal(await page.textContent('#showLog'), 'Reports · 2');
  assert.deepEqual(errors, []);
  console.log(
    'PASS: review timing, record compatibility, history limit, roster isolation and storage fallback',
  );
} finally {
  await browser.close();
}
