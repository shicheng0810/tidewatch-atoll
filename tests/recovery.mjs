/* Real local recognizer and web build. A test-only host terminates its own
 * reader, with no microphone or network involved. Failed audio must never
 * turn into a scored answer or be sent a second time. */
import assert from 'node:assert/strict';
import { studio } from './studio.mjs';

await studio(
  async ({ page, until, wait, shot, say, status, state, messages, text }) => {
    await page.selectOption('#people', '5');
    await page.selectOption('#course', 'unit0');
    await page.click('#join');
    const initial = await until({ active: true, task: 'puzzle', turn: 0, lesson: 'warm' });
    const ask = () => messages.filter((m) => m.name === '/api/ask');
    const heard = () => messages.filter((m) => m.name === '/api/asr/en');
    const block = async (seat, n) => {
      const was = await state();
      const done = say('choice1', { language: 'en', timeout: 45000 });
      await page.waitForFunction(
        () => document.querySelector('#line').textContent.includes('Restarting speech'),
        null,
        { timeout: 40000 },
      );
      assert.equal((await status()).gate, 3); // Processing, never listening (1).
      assert.equal((await state()).turn, seat);
      await shot('waiting-' + n);
      const now = await done;
      assert.equal(now.task, 'puzzle');
      assert.equal(now.turn, seat);
      assert.deepEqual(now.cards, was.cards);
      assert.equal(now.caption, 'island_hear');
      assert.equal(heard().length, n);
      assert.ok(heard().at(-1).result.recovery);
      assert.equal(ask().length, seat);
      await shot('repeat-' + n);
    };
    assert.ok(initial.cards.length === 3);
    await block(0, 1);
    await say('choice2', { language: 'en' });
    await until({ turn: 1, task: 'puzzle' });
    assert.equal(ask().length, 1);
    assert.equal(ask()[0].result.packet.value, 1);
    assert.equal(ask()[0].result.packet.turn, 0);
    await block(1, 3);
    await say('choice1', { advance: false, language: 'en' });
    await page.waitForFunction(() =>
      window.captureTest.voices.every((v) =>
        v.target.stream.getTracks().every((t) => t.readyState === 'ended'),
      ),
    );
    await wait();
    assert.equal((await state()).turn, 1);
    assert.equal((await status()).open, 0);
    assert.equal(ask().length, 1);
    assert.equal(heard().length, 4);
    assert.equal(heard()[3].result.recovery, 'off');
    assert.equal(await page.evaluate(() => window.captureTest.calls), 1);
    await shot('stopped');
    await text('I choose number three.');
    await until({ turn: 2, task: 'puzzle' });
    assert.equal(ask().length, 2);
    assert.equal(ask()[1].result.packet.value, 2);
    assert.equal(ask()[1].result.packet.turn, 1);
    assert.ok(messages.every((m) => m.status === 200));
    console.log(
      'PASS: three reader losses, two CPU restarts, no resubmission, same seats, one authorization, stop then text.',
    );
  },
  { dir: 'build/qa/recovery', entry: 'tests/listener_outage.py', args: ['--light'], bootTimeout: 90000 },
);
