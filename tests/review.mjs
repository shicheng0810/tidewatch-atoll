// The private paper-based probe and the offline sheet must stay aligned.
import { engine, offlineContext, openBrowser, suffix } from './local_browser.mjs';
import { execFileSync } from 'node:child_process';
import assert from 'node:assert/strict';
import { readFileSync, mkdirSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const dir = 'build/qa/observations' + suffix;
mkdirSync(dir, { recursive: true });
const url = pathToFileURL(resolve('output/teacher/Tidewatch-review.html')).href;
const onPaper = JSON.parse(
  execFileSync('python3', [
    '-c',
    "import ast, pathlib, json; print(json.dumps(next(ast.literal_eval(s.value) for s in ast.parse(pathlib.Path('tools/classroom.py').read_text()).body if isinstance(s, ast.Assign) and getattr(s.targets[0],'id',None)=='PROBES')))",
  ]),
);
const browser = await openBrowser();
try {
  const ctx = await offlineContext(browser, {
    timezoneId: 'America/Los_Angeles',
    acceptDownloads: true,
    viewport: { width: 1366, height: 900 },
  });
  const page = await ctx.newPage();
  const failures = [];
  page.on('request', (req) => {
    if (!req.url().startsWith('file:') && !req.url().startsWith('blob:')) failures.push(req.url());
  });
  page.on('pageerror', (e) => failures.push(String(e)));
  page.on('console', (m) => {
    if (m.type() === 'error') failures.push(m.text());
  });
  page.setDefaultTimeout(3500);
  const at = (s) => page.locator(s);
  const unit = (n) => at('#units button').nth(n).click();
  const phase = (n) => at('#stages button').nth(n).click();
  const mark = (i, v) =>
    at('.seat')
      .nth(i)
      .locator('[data-val="' + v + '"]')
      .click();
  const record = (i) => at('.seat').nth(i).locator('[aria-checked=true]').getAttribute('data-val');
  const status = () => at('#results strong').allTextContents();
  const stamp = async (value) => {
    await at('#when').fill(value);
    await at('#when').dispatchEvent('change');
    await at('#when').blur();
    assert.equal(await at('#when').inputValue(), value);
  };
  const importFile = async (obj) => {
    await at('#file').setInputFiles({
      name: 'test.json',
      mimeType: 'application/json',
      buffer: Buffer.from(typeof obj === 'string' ? obj : JSON.stringify(obj)),
    });
  };
  const download = async (selector) => {
    const ready = page.waitForEvent('download');
    await at(selector).click();
    const d = await ready;
    assert.ok(!(await d.failure()));
    return readFileSync(await d.path(), 'utf-8');
  };
  await page.goto(url);
  assert.deepEqual(JSON.parse(await at('#bank').textContent()), onPaper);
  assert.equal(await at('.seat').count(), 5);
  assert.equal(await at('.option[aria-checked=true]').count(), 0);
  await page.screenshot({ path: dir + '/desk.png', fullPage: true });
  await unit(1);
  assert.equal(await at('.probe').count(), 2);
  assert.equal(await at('.probe h3').nth(0).textContent(), 'ASeats 1, 3, 5');
  assert.match(await at('#paper').textContent(), /marble/);
  assert.equal(await at('#key').isVisible(), false);
  await mark(0, 'I');
  assert.ok(await at('#when').inputValue());
  await at('.undo').first().click();
  assert.equal(await at('#when').inputValue(), '');
  await stamp('2025-05-01T08:20');
  for (const [i, v] of ['I', 'R', 'P', '?', 'I'].entries()) await mark(i, v);
  await phase(1);
  assert.deepEqual(await at('.seat strong small').allTextContents(), ['B', 'A', 'B', 'A', 'B']);
  await stamp('2025-05-01T09:00');
  for (const [i, v] of ['I', 'I', 'P', 'I', '?'].entries()) await mark(i, v);
  assert.deepEqual(await status(), ['1 / 3 → 2 / 3 seats']);
  await phase(2);
  assert.equal(await at('.probe').count(), 1);
  assert.equal(await at('#paper .strip').count(), 5);
  assert.match(await at('#paper').textContent(), /star cards/);
  await stamp('2025-05-02T08:59');
  for (const [i, v] of ['P', 'I', 'I', '?', 'I'].entries()) await mark(i, v);
  await page.waitForSelector('#notice');
  assert.match(await at('#notice').textContent(), /practice only/);
  assert.deepEqual(await status(), ['1 / 3 → 2 / 3 seats']);
  await stamp('2025-05-02T09:00');
  assert.deepEqual(await status(), ['1 / 3 → 2 / 3 seats', '2 / 3 → 2 / 3 seats']);
  assert.ok(await at('#notice').isHidden());
  assert.match(await at('#results article').last().textContent(), /Needed help again · 1/);
  await at('#answers summary').click();
  assert.ok(await at('#key').isVisible());
  await at('#observations summary').click();
  await page.screenshot({ path: dir + '/matched.png', fullPage: true });
  const csv = (await download('#export'))
    .trim()
    .split(/\r?\n/)
    .map((row) => row.split(','));
  assert.equal(csv.length, 6);
  assert.ok(csv.every((r) => r.length === 17));
  assert.deepEqual(csv[1].slice(0, 6), ['A', '5', 'Twin Beacons', '1', 'A', 'I']);
  assert.deepEqual(csv[4].slice(13, 16), ['0', '0', '24.000']);
  assert.deepEqual(csv[2].slice(13, 16), ['1', '1', '24.000']);
  // A saved gap of less than a day never becomes a delayed result as the clock advances.
  await stamp('2025-05-01T10:00');
  const JSONfile = JSON.parse(await download('#save'));
  assert.equal(JSONfile.sheets.length, 1);
  assert.deepEqual(JSONfile.view, { crew: 'A', size: 5, unit: 1, phase: 2 });
  await phase(0);
  await at('#crew').selectOption('B');
  await mark(0, 'P');
  await at('#size').selectOption('1');
  assert.equal(await at('.probe').count(), 1);
  assert.equal(await at('.option[aria-checked=true]').count(), 0);
  await phase(1);
  assert.match(await at('.probe h3').textContent(), /^B/);
  await mark(0, 'R');
  await unit(2);
  assert.equal(await at('.option[aria-checked=true]').count(), 0);
  const backup = JSON.parse(await download('#save'));
  assert.equal(backup.sheets.length, 3);
  await importFile(JSONfile);
  await page.waitForFunction(() => document.querySelector('#status').textContent.includes('Opened'));
  assert.deepEqual(await status(), ['1 / 3 → 2 / 3 seats']);
  assert.match(await at('#notice').textContent(), /practice only/);
  assert.equal(await record(0), 'P');
  await phase(0);
  await stamp('2025-05-01T09:01');
  assert.deepEqual(await status(), []);
  assert.match(await at('#notice').textContent(), /earlier than the before/);
  await stamp('2025-05-01T08:20');
  await mark(0, 'R');
  const dialog = page.waitForEvent('dialog').then((e) => e.dismiss());
  await importFile(backup);
  await dialog;
  assert.equal(await record(0), 'R');
  for (const change of [
    (data) => {
      data.sheets.push(data.sheets[0]);
    },
    (data) => {
      data.sheets[0].marks[1][2] = '=IGNORE()';
    },
    (data) => {
      data.sheets[0].when[0] = null;
    },
    (data) => {
      data.sheets[0].when[2] = Date.now() + 1e8;
    },
    (data) => {
      data.view.phase = 3;
    },
    (data) => {
      data.sheets[0].name = 'unexpected field';
    },
    (data) => {
      data.view.size = 80;
    },
    (data) => {
      data.sheets[0].marks[2] = ['I'];
    },
  ]) {
    const bad = structuredClone(JSONfile);
    change(bad);
    await at('#status').evaluate((n) => {
      n.textContent = '';
    });
    await importFile(bad);
    await page.waitForFunction(() =>
      document.querySelector('#status').textContent.includes('Could not open'),
    );
    assert.equal(await record(0), 'R');
  }
  await download('#save');
  await importFile(backup);
  await page.waitForFunction(() => document.querySelector('#status').textContent.includes('Opened'));
  await unit(1);
  assert.equal(await record(0), 'R');
  await at('#size').selectOption('5');
  await phase(0);
  assert.equal(await record(0), 'P');
  await at('#crew').selectOption('A');
  assert.equal(await record(0), 'I');
  await at('.option[aria-checked=true]').first().focus();
  await page.keyboard.press('ArrowRight');
  assert.equal(await record(0), 'P');
  await page.keyboard.press('ArrowLeft');
  assert.equal(await record(0), 'I');

  // This fixture was exported in the five-seat dry run. Only its date is fixed.
  const source = readFileSync('tests/fixtures/five-seats.csv', 'utf8');
  const upload = (content) =>
    at('#receiptFile').setInputFiles({
      name: 'Tidewatch-B-5.csv',
      mimeType: 'text/csv',
      buffer: Buffer.from(content),
    });
  const pending = () => page.waitForSelector('#checkFile:not([hidden])');
  await upload(source);
  await page.waitForFunction(() => document.getElementById('feedback').textContent.includes('Not added'));
  assert.ok(await at('#sideBySide').isHidden());
  await at('#crew').selectOption('B');
  await upload(source);
  await pending();
  await unit(2);
  assert.ok(await at('#checkFile').isHidden());
  await unit(1);
  await stamp('2025-05-01T08:00');
  await phase(1);
  await stamp('2025-05-01T09:15');
  await mark(0, 'R');
  await mark(1, 'I');
  await upload(source);
  await pending();
  assert.ok(await at('#sideBySide').isHidden());
  await at('#matchGame').click();
  assert.equal(await record(0), 'R');
  assert.equal(await record(1), 'I');
  assert.match(await at('#followup').textContent(), /Seat 1 · Independent in the game/);
  assert.match(await at('#followup').textContent(), /Seat 2 · Independent after class/);
  assert.equal(await at('#pairings article').count(), 5);
  assert.match(await at('#pairings article').nth(1).textContent(), /Check reason.*Retry · both matched/);
  assert.match(await at('#pairings article').nth(2).textContent(), /Matched with a hint/);
  assert.match(await at('#pairings article').nth(3).textContent(), /Unsure/);
  const previousPairings = await at('#pairings').innerText();
  const wordOnly = source.replace('Match,Match,Yes,Match,Match,No', 'Match,Match,Word,Match,Match,Both');
  await upload(wordOnly);
  await pending();
  await at('#matchGame').click();
  assert.match(
    await at('#pairings article').nth(2).textContent(),
    /Matched with word help.*Retry · both matched, with word help and a hint/,
  );
  assert.doesNotMatch(await at('#pairings article').nth(2).textContent(), /^03Independent/);
  const wordBook = JSON.parse(await download('#save'));
  await importFile(wordBook);
  const wordCsv = (await download('#export'))
    .trim()
    .split(/\r?\n/)
    .map((line) => line.split(','));
  assert.deepEqual(wordCsv[3].slice(-6), ['Match', 'Match', 'Word', 'Match', 'Match', 'Both']);
  await page.screenshot({ path: dir + '/word-help.png', fullPage: true });
  await upload(readFileSync('tests/fixtures/legacy-seats.csv', 'utf8'));
  await pending();
  await at('#matchGame').click();
  assert.equal(await at('#pairings').innerText(), previousPairings);
  assert.doesNotMatch(await at('body').innerText(), /\p{Script=Han}/u);
  const pairedBook = JSON.parse(await download('#save'));
  const pairedCsv = (await download('#export'))
    .trim()
    .split(/\r?\n/)
    .map((line) => line.split(','));
  assert.ok(pairedCsv.every((row) => row.length === 26));
  assert.deepEqual(pairedCsv[2].slice(-6), ['Match', 'Check', 'No', 'Match', 'Match', 'No']);
  for (const broken of [
    source.replace('B-5,2', 'B-5,1'),
    source.replace('Match', 'bad'),
    wordOnly.replace(',Word,', ',Personal note,'),
    source.replace('B-5', 'D-5'),
    source.replaceAll('Twin Beacons', 'Wind Gap'),
    source.replace('2025-05-01', '2036-05-01'),
    source + '\n,,,,,,,\n',
  ]) {
    await upload(broken);
    await page.waitForFunction(() => document.getElementById('feedback').textContent.includes('Not added'));
    assert.ok(await at('#checkFile').isHidden());
    assert.equal(await record(0), 'R');
  }
  await page.screenshot({ path: dir + '/bridge.png', fullPage: true });
  const ok = page.waitForEvent('dialog').then((d) => d.accept());
  await at('#detach').click();
  await ok;
  assert.ok(await at('#sideBySide').isHidden());
  assert.equal(await record(1), 'I');
  await download('#save');
  await importFile(pairedBook);
  await page.waitForSelector('#sideBySide:not([hidden])');
  assert.equal(await at('#pairings article').count(), 5);
  const replay = source
    .trim()
    .split(/\r?\n/)
    .map((line, i) => {
      if (!i) return line;
      const row = line.split(',');
      row[0] = 'temp-5';
      row[4] = 'Review';
      row[13] = 'Twin Beacons';
      row[14] = '26';
      row.splice(15, 3, 'Check', 'Check', 'No');
      return row.join(',');
    })
    .join('\n');
  await upload(replay);
  await pending();
  assert.match(await at('#confirmReceipt').textContent(), /Guest/);
  await at('#matchGame').click();
  assert.match(await at('#receiptTime').textContent(), /Review/);
  assert.match(await at('#pairings article').first().textContent(), /Check choice/);
  await at('#crew').selectOption('A');
  assert.ok(await at('#sideBySide').isHidden());
  await at('#crew').selectOption('B');
  assert.ok(await at('#sideBySide').isVisible());
  await at('#size').selectOption('10');
  for (let n = 0; n < 4; n++) {
    await unit(n);
    for (let q = 0; q < 3; q++) {
      await phase(q);
      assert.equal(await at('#paper .strip').count(), 10);
      assert.equal(await at('#seats .seat').count(), 10);
      const strips = await at('#paper .strip').allTextContents();
      for (const [i, str] of strips.entries()) {
        const code = q === 2 ? 'C' : (i + q) % 2 === 0 ? 'A' : 'B';
        assert.ok(onPaper[code][n].every((line) => str.includes(line)));
      }
    }
  }
  await phase(0);
  await at('#answers summary').click();
  await page.emulateMedia({ media: 'print' });
  assert.ok(await at('#key').isHidden());
  assert.ok(await at('#paper').isVisible());
  assert.ok(await at('#ratings').isHidden());
  if (engine === 'chromium') await page.pdf({ path: dir + '/strips.pdf', format: 'Letter' });
  await page.emulateMedia({ media: 'screen' });
  for (const width of [1920, 1366, 1100, 1050, 920, 901, 900, 768, 550, 390, 320]) {
    await page.setViewportSize({ width, height: 830 });
    const issues = await page.evaluate(() => {
      const out = [];
      if (document.scrollingElement.scrollWidth > innerWidth) out.push('scroll');
      for (const e of document.querySelectorAll(
        'button,select,.seat,.option,.panel,.probe,#time,.mast,#stages,main',
      )) {
        if (e.scrollWidth > e.clientWidth + 1)
          out.push(
            [
              e.className || e.id || e.tagName,
              e.textContent.trim().slice(0, 40),
              e.clientWidth,
              e.scrollWidth,
            ].join(' '),
          );
      }
      return [...new Set(out)];
    });
    assert.deepEqual(issues, [], 'Layout ' + width + ' ' + issues.join(','));
    if (width === 390 || width === 920)
      await page.screenshot({ path: dir + '/review-' + width + '.png', fullPage: true });
  }
  assert.deepEqual(failures, []);
  console.log(
    'PASS: 12 printed probes, 11 widths, all 3 phases, seat matching, 23h59 / 24h, I/P/R/?, file restore, validation, five-seat game and paper comparisons',
  );
} finally {
  await browser.close();
}
