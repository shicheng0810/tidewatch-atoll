// Use synthetic Web Audio tracks exclusively. Speak through the same local
// worklet, framing, recognizer and intent check as the classroom.
import { studio } from './studio.mjs';
import assert from 'node:assert/strict';

await studio(
  async ({ page, status, state, say, until, wait, shot, messages }) => {
    const watch = (phase) =>
      page.waitForSelector('#micWatch[data-phase="' + phase + '"]', { timeout: 25000 });
    const pressed = async () => {
      await page.click('#runCheck');
      await watch('open');
      assert.equal((await status()).open, 1);
    };
    const fresh = await until({ page: 'title', active: false, room: false, ready: true });
    const storage = () => page.evaluate(() => JSON.stringify(localStorage));
    const saved = await storage();
    const checkIdle = async () => {
      await wait(160);
      const s = await state();
      assert.equal(s.revision, fresh.revision);
      assert.equal(s.page, 'title');
      assert.ok(!s.active && !s.room);
      assert.equal((await status()).open, 0);
      assert.equal(await storage(), saved);
    };
    await page.selectOption('#group', 'B');
    await page.selectOption('#people', '5');
    assert.equal(await page.locator('#language').count(), 0);
    const language = 'en';
    for (const pass of [1, 2]) {
      await page.click('#testAudio');
      await watch('idle');
      await checkIdle();
      assert.equal(await page.textContent('#checkLanguage'), 'English');
      const count = await page.evaluate(() => window.captureTest.calls);
      await pressed();
      await shot(language + pass + '-one');
      assert.ok(await page.locator('#join').isDisabled());
      const input = async (key, lamp) => {
        const before = messages.length;
        await say(key, { language, advance: false });
        await page.waitForFunction(() => !document.querySelector('#micWatch[data-phase="waiting"]'));
        const reply = messages[before];
        assert.equal(messages.length, before + 1);
        assert.equal(reply.name, '/api/check/' + language);
        assert.deepEqual(reply.result, { lamp });
      };
      // A wrong slot stays in the practice, never in the first pupil's diagnostic.
      await input('choice1', 'different');
      assert.equal(await page.locator('#testSentences .pass').count(), 0);
      await input('choice2', 'second');
      await watch('open');
      assert.equal(await page.locator('#testSentences .pass').count(), 1);
      await shot(language + pass + '-two');
      await input('pause', 'pause');
      await watch('done');
      assert.equal(await page.locator('#testSentences .pass').count(), 2);
      assert.equal(await page.evaluate(() => window.captureTest.calls), count + 1);
      await checkIdle();
      await shot(language + pass + '-done');
      await page.click('#closeCheck');
      await checkIdle();
    }
    assert.ok(messages.every((p) => p.name.startsWith('/api/check/') && p.status === 200));
    assert.equal(messages.length, 6);
    await page.click('#testAudio');
    await pressed();
    await page.click('#runCheck');
    await watch('idle');
    await checkIdle();
    await pressed();
    await page.keyboard.press('Escape');
    assert.equal(await page.locator('#soundCheck').isVisible(), false);
    await checkIdle();
    await page.click('#testAudio');
    await pressed();
    await page.evaluate(() => window.dispatchEvent(new Event('blur')));
    await watch('issue');
    await checkIdle();
    await page.evaluate(() => {
      window.captureTest.deny = true;
    });
    await page.click('#runCheck');
    await watch('issue');
    await page.waitForFunction(() =>
      document.getElementById('checkResult').textContent.includes('permission'),
    );
    await checkIdle();
    // A device permission granted after pressing Stop must be discarded.
    await page.evaluate(() => Object.assign(window.captureTest, { deny: false, hold: true }) && true);
    const before = await page.evaluate(() => window.captureTest.calls);
    await page.click('#runCheck');
    await page.waitForFunction(() => !!window.captureTest.grant);
    await page.click('#runCheck');
    await page.evaluate(() => {
      window.captureTest.hold = false;
      window.captureTest.grant();
    });
    await page.waitForFunction((n) => window.captureTest.calls === n + 1, before);
    await checkIdle();
    await pressed();
    await watch('issue');
    assert.match(await page.textContent('#checkResult'), /mute/);
    await checkIdle();
    assert.equal(messages.length, 6);
    await page.click('#closeCheck');
    assert.equal(await page.inputValue('#people'), '5');
    assert.equal(await page.inputValue('#group'), 'B');
    // Now join a real simulated class: 0 probe answers may appear in it.
    await page.click('#join');
    const warm = await until({
      room: true,
      active: true,
      people: 5,
      lesson: 'warm',
      turn: 0,
      task: 'puzzle',
    });
    assert.equal(await page.locator('#testAudio').isVisible(), false);
    await say('choice2', { language: 'en' });
    await until({ room: true, lesson: 'warm', turn: 1 });
    assert.ok(warm.cards.length === 3);
    assert.equal(messages.filter((p) => p.name === '/api/ask').length, 1);
    await page.click('#stop');
    assert.equal((await status()).open, 0);
    assert.equal(await storage(), saved);
    console.log(
      'PASS: repeated English mic check, wrong slot, stop, Escape, blur, denial, late permission, silence, no class changes, fresh join.',
    );
  },
  {
    args: ['--light'],
    dir: 'build/qa/' + (process.env.CLASSROOM_APP ? 'packaged-' : '') + 'mic-check',
    quiet: true,
  },
);
