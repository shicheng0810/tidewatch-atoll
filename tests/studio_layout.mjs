import assert from 'node:assert/strict';
import { studio } from './studio.mjs';

const sizes = [
  [1920, 1080],
  [1366, 768],
  [1280, 720],
  [1152, 864],
  [1111, 720],
  [1024, 768],
  [965, 644],
  [940, 624],
  [820, 620],
  [768, 542],
  [655, 480],
  [600, 650],
  [480, 740],
  [390, 860],
  [320, 760],
];
await studio(
  async ({ page, wait, until, shot }) => {
    const failures = [];
    async function verify(section) {
      for (const [width, height] of sizes) {
        await page.setViewportSize({ width, height });
        await wait(110);
        const issues = await page.evaluate(() => {
          const problems = [];
          const visible = [
            ...document.querySelectorAll(
              '#studio select, #studio button,#studio input,#signal,#line,#network,#canvas',
            ),
          ].filter((x) => x.getClientRects().length);
          const liveDialog = document.querySelector('dialog[open]');
          const elements = liveDialog
            ? [...liveDialog.querySelectorAll('button,select')].filter((x) => x.getClientRects().length)
            : visible;
          if (!liveDialog && document.documentElement.scrollWidth > innerWidth + 1) problems.push('overflow');
          for (let i = 0; i < elements.length; i++) {
            const el = elements[i],
              r = el.getBoundingClientRect();
            if (r.left < -0.5 || r.right > innerWidth + 0.5 || (!liveDialog && r.bottom > innerHeight + 1))
              problems.push(el.id + ' outside');
            if (el.matches('button,select,input') && (r.width < 39 || r.height < 36))
              problems.push(el.id + ' small');
            if (el.matches('button') && el.scrollWidth > r.width + 2) problems.push(el.id + ' truncated');
            for (const y of elements.slice(0, i)) {
              const b = y.getBoundingClientRect();
              if (r.x < b.right - 1 && r.right > b.x + 1 && r.y < b.bottom - 1 && r.bottom > b.y + 1)
                problems.push('overlap ' + el.id + ' ' + y.id);
            }
          }
          return problems;
        });
        if (issues.length) failures.push({ section, width, issues });
        if ([1366, 768, 390].includes(width)) await shot(section + width);
      }
    }
    await verify('lobby');
    await page.click('#testAudio');
    await verify('test');
    await page.click('#closeCheck');
    await page.click('#showLog');
    await verify('map');
    await page.click('#record button[value=close]');
    await page.setViewportSize({ width: 1366, height: 768 });
    await page.click('#silent');
    await until({ room: true, active: true, ready: true });
    await verify('answer');
    assert.deepEqual(failures, []);
    console.log('PASS:', sizes.length, 'sizes, launch, mic check, map and speaking rail');
  },
  { dir: 'build/studio-layout', args: ['--light'] },
);
