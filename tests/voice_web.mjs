import { studio } from './studio.mjs';
import { suffix } from './local_browser.mjs';
import { writeFileSync } from 'node:fs';
import assert from 'node:assert/strict';

const language = 'en';
const out = 'build/studio-' + language + suffix + (process.env.RUN_ID || '');
const onlySpeech = process.env.BASIC === '1';
await studio(
  async ({ page, wait, state, until, status, shot, say, messages, timeline }) => {
    await page.selectOption('#course', 'begin');
    await page.waitForFunction(() => !document.querySelector('#join').disabled);
    await shot('00-title');
    await page.click('#join');
    await until({ room: true, active: true, phase: 'claim', ready: true });
    await shot('01-start');
    const voice = (key) => say(key, { language });
    async function deliver(n, load, extra = false) {
      await until({ phase: 'load', ready: true });
      await voice(load);
      await until({ phase: 'sail', task: 'flag', ready: true });
      if (extra) {
        await voice('dark');
        assert.equal((await state()).caption, 'voice_need_clue');
        await wait(330);
        await shot('03-clarify');
      }
      const b = await state();
      const idx = b.flags.findIndex(([wind, sky]) => wind === b.wind && sky === b.sky);
      assert.ok(idx >= 0);
      await page.waitForFunction(() => window.TidewatchRadio.light === 1, null, { timeout: 35000 });
      await shot('04-sail' + n);
      await voice(['left', 'middle', 'right'][idx]);
      await until({ phase: 'receipt', leg: n });
      await shot('05-receipt' + n);
      await voice(n === 1 ? 'observe' : n === 2 ? 'clear' : 'continue');
    }
    try {
      if (!onlySpeech) {
        await voice('trivia');
        assert.equal((await state()).caption, 'back_claim');
        await shot('02-refocus');
        await voice('count');
        assert.equal((await state()).caption, 'count');
      }
      await voice('sure');
      await until({ phase: 'load', route: 'twins' });
      if (!onlySpeech) {
        await voice('conflict');
        assert.equal((await state()).caption, 'voice_conflict');
        await voice('pause');
        await until({ task: 'resume' });
        await voice('resume');
        await until({ task: 'pick' });
      }
      await deliver(1, 'box', !onlySpeech);
      await deliver(2, 'deck');
      await until({ task: 'explain', theme: 'twins' });
      await shot('07-teach-back');
      await voice('because');
      await until({ task: 'revisit', stage: 'shared' });
      await shot('08-reason');
      await voice('continue');
      await until({ phase: 'review', ready: true });
      await voice('choice2');
      await until({ phase: 'transfer', route: 'ice', ready: true });
      await voice('choice1');
      await deliver(3, 'box');
      await until({ phase: 'results', ready: true });
      await shot('06-results');
      await voice('port');
      await until({ room: false, page: 'title' });
      await wait(700);
      assert.equal((await status()).open, 0);
      assert.equal(await page.evaluate(() => window.captureTest.calls), 1);
      assert.ok(messages.every((x) => x.status === 200));
      if (!onlySpeech) assert.equal(messages.filter((x) => x.name === '/api/speak').length, 1);
      console.log('PASS', language, timeline.length, 'utterances. No input devices used after start.');
    } finally {
      writeFileSync(
        out + '/result.json',
        JSON.stringify(
          { timeline, messages, states: await page.evaluate(() => window.captureTest.states) },
          null,
          2,
        ) + '\n',
      );
    }
  },
  { dir: out, args: onlySpeech ? ['--light'] : [] },
);
