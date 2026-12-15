import { studio } from './studio.mjs';
import assert from 'node:assert/strict';

await studio(
  async ({ page, until, wait, shot, status, state, messages, say }) => {
    const voice = (key) => say(key, { language: 'en' });
    await page.selectOption('#course', 'begin');
    await page.click('#join');
    await page.waitForSelector('#consent[open]');
    assert.ok(await page.locator('#testAudio').isHidden());
    await shot('consent');
    assert.equal(await page.evaluate(() => window.captureTest.calls), 0);
    assert.equal(messages.length, 0);
    await page.click('#cancelDemo');
    await wait(330);
    assert.equal((await status()).open, 0);
    assert.equal(messages.length, 0);
    await page.click('#join');
    await page.click('#acceptDemo');
    await until({ active: true, room: true, phase: 'claim', ready: true });
    assert.equal((await status()).open, 1);
    await voice('trivia');
    await until({ phase: 'claim', caption: 'back_claim', turn: 0 });
    await voice('count');
    await page.waitForFunction(() => window.TidewatchRadio.streaming);
    assert.match(await page.evaluate(() => window.TidewatchRadio.words), /ten matching days/);
    await shot('reply');
    await page.waitForFunction(() => window.TidewatchRadio.light === 1);
    assert.equal(await page.evaluate(() => window.TidewatchRadio.words), '');
    assert.equal(messages.filter((m) => m.name === '/api/speak' && m.status === 200).length, 1);
    await voice('choice2');
    await until({ phase: 'load', ready: true });
    await voice('ice');
    await until({ phase: 'load', route: 'ice', ready: true });
    await shot('ice');
    await voice('box_question');
    await until({ phase: 'load', caption: 'cargo', assigned: false });
    await voice('pause');
    await until({ task: 'resume' });
    await voice('resume');
    await until({ task: 'pick', phase: 'load' });
    await voice('help_mixed');
    await until({ active: false });
    assert.equal((await status()).open, 0);
    assert.equal((await state()).page, 'survey');
    assert.equal(await page.evaluate(() => window.captureTest.calls), 1);
    await wait(350);
    await shot('handoff');
    assert.equal(messages.filter((m) => m.name === '/api/rehearse/en').length, 8);
    assert.equal(messages.filter((m) => m.name === '/api/end').length, 1);
    assert.ok(messages.every((m) => m.status === 200));
    assert.ok(messages.every((m) => !m.result?.text && !m.result?.words));
    assert.ok(messages.every((m) => !m.name.startsWith('/api/asr/') && m.name !== '/api/ask'));
    console.log(
      'PASS: loopback, one model, no local models, adult opt-in, 8 voice turns, readback, game change, human handoff.',
    );
  },
  {
    python: '.cache/voice/realtime/bin/python',
    entry: 'tests/rehearsal_loopback.py',
    args: ['--openai-demo'],
    dir: 'build/studio-demo',
  },
);
