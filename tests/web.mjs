import { session } from './browser.mjs';
import { PNG } from 'pngjs';
import { strict as assert } from 'node:assert';

await session(async ({ page, errors, click, wait, settle }) => {
  // A loaded canvas or a console without errors is insufficient evidence.
  // Probe broad button interiors in design coordinates and compare a restored
  // result card with the one actually seen before leaving the page.
  const landmarks = {
    title: [
      [519, 501, 'ffbf3b'],
      [320, 574, 'fff6d9'],
    ],
    boast: [
      [519, 501, 'fff6d9'],
      [185, 453, 'fffbee'],
    ],
    storm: [
      [320, 574, '087d83'],
      [404, 683, 'ffbf3b'],
    ],
    pause: [
      [934, 320, 'ffbf3b'],
      [519, 501, 'fffbee'],
    ],
    saved: [
      [612, 558, 'ffbf3b'],
      [816, 414, 'fffbee'],
    ],
  };
  let before;
  async function screenshot(name) {
    const image = PNG.sync.read(await page.screenshot({ path: 'build/web-' + name + '.png' }));
    assert.equal(image.width, 1280);
    const tests = landmarks[name === 'after' ? 'storm' : name === 'resume' ? 'title' : name];
    for (const [x, y, target] of tests) {
      const offset = (Math.floor(y * 0.8) * image.width + Math.floor(x * 0.8)) * 4;
      const expected = Buffer.from(target, 'hex');
      for (let c = 0; c < 3; c++) {
        assert.ok(
          Math.abs(image.data[offset + c] - expected[c]) < 10,
          name + ' screen not found at ' + [x, y] + ' got ' + image.data.toString('hex', offset, offset + 3),
        );
      }
    }
    if (name === 'storm') before = image.data;
    if (name === 'after') {
      let pixels = 0;
      for (let y = 210; y < 475; y++) {
        for (let x = 80; x < 580; x++) {
          const p = (y * image.width + x) * 4;
          if (Math.abs(image.data[p] - before[p]) > 4) pixels++;
        }
      }
      assert.ok(pixels < 100, 'Restored different result card, changed pixels ' + pixels);
      console.log('PASS: restored the same result after reload.');
    }
  }
  await screenshot('title');
  await click(360, 495);
  await screenshot('boast');
  await click(572, 547);
  await click(405, 655);
  await wait(1100);
  await screenshot('storm');
  await page.keyboard.press('Escape');
  await wait();
  await screenshot('pause');
  await page.reload();
  await settle();
  await screenshot('resume');
  await click(373, 492);
  await screenshot('saved');
  await click(796, 558);
  await screenshot('after');
  assert.deepEqual(errors, []);
  console.log('No runtime or shader errors');
});
