// Load the generated distribution page with file:// access only.
// Archive contents and byte digests are checked separately by tools/delivery.py.
import { offlineContext, openBrowser, suffix } from './local_browser.mjs';
import { strict as assert } from 'node:assert';
import { existsSync, readFileSync, mkdirSync, statSync } from 'node:fs';
import { basename, relative, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const version = JSON.parse(readFileSync('package.json')).version;
const folder = 'build/qa/delivery' + suffix;
mkdirSync(folder, { recursive: true });
const base = resolve('build');
const source = pathToFileURL(resolve(base, 'Play Tidewatch.html')).href;
const checksums = new Map(
  readFileSync(resolve(base, 'Tidewatch-' + version + '-SHA256SUMS.txt'), 'utf8')
    .trim()
    .split('\n')
    .map((line) => line.split('  ').reverse()),
);
assert.equal(checksums.size, 18);
const widths = [320, 360, 390, 480, 640, 641, 708, 768, 875, 1024, 1120, 1280, 1440, 1920];
const expected = ['macOS-AppleSilicon', 'Windows-x64', 'Linux-x64', 'Linux-ARM64'];
const bad = [],
  found = new Set();
const browser = await openBrowser({ headless: true, args: ['--disable-gpu'] });
try {
  const context = await offlineContext(browser, { viewport: { width: 1280, height: 880 } });
  const page = await context.newPage();
  page.on('pageerror', (e) => bad.push(String(e)));
  page.on('console', (m) => {
    if (m.type() === 'error') bad.push(m.text());
  });
  page.on('request', (r) => {
    // WebKit exposes local file media buffers as null-origin blobs.
    if (process.env.QA_BROWSER === 'webkit' && /^blob:null\/[\da-f-]+$/i.test(r.url())) return;
    if (!r.url().startsWith('file:')) bad.push(r.url());
  });
  let downloading = '';
  page.on('requestfailed', (r) => {
    // The browser cancels navigation when handing this exact URL to its download manager.
    if (
      r.resourceType() === 'document' &&
      r.url() === downloading &&
      r.failure()?.errorText === 'net::ERR_ABORTED'
    )
      return;
    // Local video metadata reads close their first byte range upon seek/navigation.
    // Verify the corresponding source by decoding and playing a frame below.
    if (
      r.resourceType() === 'media' &&
      r.failure()?.errorText === 'net::ERR_ABORTED' &&
      r.url().endsWith('/teacher-kit/media/Tidewatch-lesson-preview.mp4')
    )
      return;
    bad.push([r.url(), r.failure(), r.resourceType()]);
  });
  assert.ok(
    readFileSync(resolve(base, 'Play Tidewatch.html')).equals(readFileSync(resolve(base, '开始试玩.html'))),
  );
  await page.goto(source);
  await page.waitForFunction(
    () => {
      const a = document.querySelector('#classroom');
      return (a.dataset.archive || a.href).endsWith('.zip');
    },
    null,
    {
      timeout: 4000,
    },
  );
  assert.ok((await page.title()).includes(version));
  const finder = process.env.QA_BROWSER === 'webkit';
  assert.equal(await page.locator('html').getAttribute('lang'), 'en');
  assert.doesNotMatch(await page.locator('body').innerText(), /\p{Script=Han}/u);
  assert.equal(await page.locator('a[data-archive]:not([href])').count(), finder ? 5 : 0);
  async function verifyLinks(platform) {
    const anchors = await page.locator('a').evaluateAll((nodes) =>
      nodes.map((a) => ({
        id: a.id,
        href: a.dataset.archive || a.href,
        name: a.download,
        weight: a.querySelector('.weight')?.textContent || '',
        data: [...a.parentElement.querySelectorAll('code')].map((n) => n.textContent),
      })),
    );
    assert.equal(anchors.filter((a) => a.href.endsWith('.zip')).length, 5);
    for (const a of anchors) {
      const file = fileURLToPath(a.href);
      const name = relative(base, file);
      assert.ok(!name.startsWith('..') && existsSync(file), a.href);
      if (!name.endsWith('.zip')) continue;
      if (a.id === 'classroom')
        assert.ok(name.endsWith('/Tidewatch-Classroom-' + version + '-' + platform + '.zip'), name);
      if (a.id === 'desktop')
        assert.ok(
          name.endsWith('/Tidewatch-Atoll-' + version + '-' + platform.split('-Apple')[0] + '.zip'),
          name,
        );
      assert.equal(a.name, basename(file));
      assert.equal(a.weight, (statSync(file).size / 2 ** 20).toFixed(1) + ' MiB');
      assert.ok(checksums.has(name));
      if (['classroom', 'desktop'].includes(a.id)) {
        assert.deepEqual(a.data, [a.name, checksums.get(name)]);
      }
      found.add(name);
    }
  }
  const files = await page
    .locator('input[type="radio"]')
    .evaluateAll((list) => list.map((input) => input.value));
  assert.deepEqual(files, expected);
  await page.locator('input:checked').focus();
  for (const platform of expected) {
    assert.equal(await page.locator('input:checked').inputValue(), platform);
    await verifyLinks(platform);
    await page.keyboard.press('ArrowRight');
  }
  assert.equal(found.size, 11);
  assert.ok(
    await page
      .locator('img')
      .evaluateAll((list) => list.length === 2 && list.every((img) => img.naturalWidth > 0)),
  );
  for (const width of widths) {
    await page.setViewportSize({ width, height: width < 650 ? 844 : 900 });
    const dimensions = async () =>
      page.evaluate(() => {
        const outside = [...document.querySelectorAll('a,code,h2,h3,summary,li,label')].filter((n) => {
          const r = n.getBoundingClientRect();
          return (
            r.width > 0 &&
            (r.left < -1 ||
              r.right > innerWidth + 1 ||
              (n.scrollWidth > n.clientWidth + 2 && n.clientWidth > 0))
          );
        });
        return [
          document.documentElement.scrollWidth > innerWidth + 1,
          ...outside.map((n) => n.textContent.trim().slice(0, 30)),
        ];
      });
    assert.deepEqual(await dimensions(), [false], String(width));
    if ([320, 390, 641, 875, 1280, 1920].includes(width)) {
      await page.screenshot({ path: folder + '/' + width + '.png', fullPage: true });
    }
    if (width === 320 || width === 1024) {
      for (const control of await page.locator('details summary').all()) await control.click();
      assert.deepEqual(await dimensions(), [false], 'digest ' + width);
      for (const control of await page.locator('details summary').all()) await control.click();
    }
  }
  await page.locator('label').nth(1).click();
  assert.ok((await page.textContent('#detail')).includes('.cmd'));
  if (finder) {
    const dialog = page.locator('dialog#location');
    for (const id of ['classroom', 'desktop', 'web', 'press', 'materials']) {
      const control = page.locator('#' + id);
      assert.equal(await control.getAttribute('href'), null);
      assert.equal(await control.getAttribute('role'), 'button');
      const file = fileURLToPath(await control.getAttribute('data-archive'));
      if (id === 'web') await control.press('Enter');
      else if (id === 'classroom') await control.press('Space');
      else await control.click();
      assert.equal(page.url(), source);
      assert.ok(await dialog.isVisible());
      assert.equal(await page.locator('#localPath').inputValue(), file);
      await page.locator('#selectPath').click();
      assert.ok(
        await page
          .locator('#localPath')
          .evaluate((e) => e.readOnly && e.selectionStart === 0 && e.selectionEnd === e.value.length),
      );
      await page.keyboard.press('Escape');
      assert.ok(await dialog.isHidden());
    }
  } else {
    // A link is only useful if a browser can actually copy a ZIP off file://.
    downloading = await page.locator('#web').evaluate((a) => a.href);
    const nextDownload = page.waitForEvent('download', { timeout: 6000 });
    await page.locator('#web').click();
    const copy = await nextDownload;
    assert.equal(await copy.failure(), null);
    assert.equal(copy.suggestedFilename(), 'Tidewatch-Atoll-' + version + '-Web.zip');
    assert.equal(copy.url(), downloading);
    const original = fileURLToPath(downloading);
    downloading = '';
    assert.ok(readFileSync(await copy.path()).equals(readFileSync(original)));
    await copy.delete();
  }
  await verifyLinks('Windows-x64');
  await page.locator('a[href$="#film"]').click();
  await page.waitForURL('**#film');
  assert.equal(await page.locator('section#film video').count(), 1);
  await page.waitForFunction(() => document.querySelector('#demo')?.videoWidth === 1920, null, {
    timeout: 4000,
  });
  assert.ok(
    await page.locator('#demo').evaluate((el) => el.duration > 134 && el.duration < 136 && !el.error),
  );
  await page.locator('#demo').evaluate(async (el) => {
    el.muted = true;
    await el.play();
  });
  await page.waitForFunction(() => document.querySelector('#demo')?.currentTime > 0.1, null, {
    timeout: 4000,
  });
  await page.locator('#demo').evaluate((el) => el.pause());
  await page.goBack();
  const current = await page.locator('input:checked').inputValue();
  await verifyLinks(current);
  await page.locator('a[href$="#try"]').click();
  await page.waitForURL('**#try');
  assert.equal(await page.locator('#islands button').count(), 4);
  assert.deepEqual(bad, []);
  console.log(
    'PASS: local index, ' +
      widths.length +
      ' widths, ' +
      found.size +
      ' packages, 4 platforms, click, keyboard, offline links, responsive hashes.',
  );
} finally {
  await browser.close();
}
