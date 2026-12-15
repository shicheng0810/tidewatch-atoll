import { studio } from './studio.mjs';
import assert from 'node:assert/strict';

await studio(
  async ({ page, wait, until, state, status, text, shot, messages }) => {
    assert.ok(await page.locator('#testAudio').isHidden());
    await shot('intro');
    await page.selectOption('#course', 'begin');
    await page.click('#silent');
    await until({ active: true, room: true, ready: true });
    await shot('start');
    await text('I choose number two');
    assert.equal((await status()).note, 'Seat 1 · I heard “A storm is more likely”.');
    assert.equal((await state()).phase, 'load');
    await shot('after');
    await text('Let’s try the ice route');
    assert.equal((await state()).route, 'ice');
    await text('Can we talk about dinosaurs?');
    assert.equal((await state()).caption, 'back_load');
    await text('I think a storm is coming. Box one.');
    await until({ phase: 'sail', task: 'flag', ready: true });
    await text('Pause the game');
    await until({ task: 'resume' });
    await text('Keep going');
    await until({ task: 'flag' });
    await shot('sail');
    await text('Middle');
    await until({ task: 'continue', ready: true });
    await page.click('#keys');
    await until({ room: false });
    assert.equal((await status()).open, 0);
    assert.equal(await page.evaluate(() => window.captureTest.calls), 0);
    console.log('Text classroom passed', messages.filter((m) => m.name === '/api/ask').length, 'questions');
  },
  { args: ['--light', '--text'] },
);
