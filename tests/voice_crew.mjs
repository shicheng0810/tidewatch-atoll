import { studio } from './studio.mjs';
import assert from 'node:assert/strict';

const n = Number(process.env.SPEAKERS || 5);
const dir = 'build/studio-crew' + n;
await studio(
  async ({ page, wait, say, until, state, status, shot, messages }) => {
    await page.selectOption('#course', 'begin');
    await page.selectOption('#people', String(n));
    await page.click('#join');
    await until({ room: true, turn: 0, people: n, phase: 'claim', ready: true });
    await page.waitForFunction(() => window.TidewatchRadio.light === 1);
    await shot('claim');
    for (let i = 0; i < n; i++) {
      const b = await state();
      assert.equal(b.turn, i);
      assert.equal(b.phase, 'claim');
      const after = await say(['sure', 'guess', 'even'][i % 3]);
      if (i === 0 && n > 1) {
        assert.equal((await status()).note, 'Seat 1 · Choice received.');
        await shot('next');
        const old = after.revision;
        await page.keyboard.press('q');
        await page.keyboard.press('2');
        await page.keyboard.press('Enter');
        await wait();
        assert.equal((await state()).revision, old);
      }
    }
    await until({ phase: 'load', turn: 1, ready: true });
    assert.equal((await state()).route, 'twins');
    assert.equal((await state()).caption, 'lesson_split');
    await shot('load');
    for (let i = 0; i < n; i++) {
      assert.equal((await state()).turn, (i + 1) % n);
      if (i === 1) {
        await say('trivia');
        const b = await state();
        assert.equal(b.caption, 'back_load');
        assert.equal(b.turn, (i + 1) % n);
        assert.equal(b.assigned, true);
      }
      await say(i % 2 ? 'deck' : 'box');
    }
    const b = await until({ phase: 'sail', turn: 2 % n, ready: true });
    await page.waitForFunction(() => window.TidewatchRadio.light === 1);
    await shot('sail');
    const target = b.flags.findIndex(([w, s]) => w === b.wind && s === b.sky);
    for (let i = 0; i < n; i++) {
      assert.equal((await state()).turn, (2 + i) % n);
      await say(['left', 'middle', 'right'][target]);
    }
    await until({ phase: 'receipt', leg: 1, ready: true });
    await shot('receipt');
    await say('observe');
    await until({ phase: 'load', turn: 4 % n, ready: true });
    await page.evaluate(() => window.dispatchEvent(new Event('blur')));
    await until({ active: false });
    assert.equal((await status()).open, 0);
    assert.equal(await page.evaluate(() => window.captureTest.calls), 1);
    assert.equal(messages.filter((m) => m.name.includes('/asr/')).length, n * 3 + 2);
    console.log(
      'PASS:',
      n,
      'students, rotating lead, individual answers, refocus preserves student, microphone stops on blur.',
    );
  },
  { dir, args: ['--light'] },
);
