// Film our own loopback page with a scripted adult test voice on a fake track.
// Capture only the game audio bus. No real microphone or desktop is opened.
import { studio } from './studio.mjs';
import assert from 'node:assert/strict';
import { mkdirSync } from 'node:fs';
import { captureGame } from './game_audio.mjs';

const trial = process.env.CHECK_CAPTURE === '1';
const out = 'build/' + (trial ? 'camera-check' : 'lesson-camera');
mkdirSync(out, { recursive: true });
const cuts = [];
let time;
const capture = (page, context) =>
  captureGame(page, context, out, cuts, (clock) => {
    time = clock;
  });

const commands = ['choice1', 'choice2', 'choice3'];
const predictions = { wind: 2, twins: 1, thin: 2, ice: 0 };
await studio(
  async ({ page, state, until, status, say, wait, messages, timeline }) => {
    const mark = async (id) => {
      const s = await state();
      cuts.push({ id, at: await time(), cue: s.caption, task: s.task, trial: s.trial, stage: s.lesson });
      console.log(cuts.length, id, cuts.at(-1).at, s.caption, s.task);
    };
    async function speak(key, id = key) {
      await page.waitForFunction(() => window.TidewatchRadio.light === 1, null, { timeout: 40000 });
      await wait(220);
      await mark('say-' + id);
      const s = await say(key, { language: 'en', timeout: 45000 });
      cuts.at(-1).at = await page.evaluate(() => window.movie.lastInput);
      cuts.at(-1).input = key;
      await mark('see-' + id);
      cuts.at(-1).input = key;
      if (timeline.at(-1)?.calls)
        console.log('  simulated audio', JSON.stringify(timeline.at(-1).calls).slice(0, 195));
      if (s.task === 'verify') await speak('yes', 'yes-' + id);
      return state();
    }
    await page.selectOption('#course', 'unit1');
    await page.selectOption('#group', 'B');
    await page.waitForFunction(() => !document.querySelector('#join').disabled);
    await page.mouse.move(3, 3);
    await mark('front');
    await wait(3000);
    await page.click('#join');
    await page.mouse.move(3, 3);
    await until({ room: true, task: 'puzzle', subject: 1, lesson: 'warm' });
    await mark('arrival');
    if (trial) {
      await wait(9500);
      return;
    }
    await speak('trivia');
    assert.equal((await state()).caption, 'island_back');
    await speak(commands[(await state()).cards.indexOf(30)], 'first');
    await until({ task: 'reflect', subject: 1 });
    await speak('ten_again');
    assert.equal((await state()).trial[1], 10);
    await speak('hundred');
    assert.equal((await state()).trial[1], 100);
    await speak('ready', 'launch');
    await until({ task: 'pick', phase: 'load', leg: 0 });
    await speak('ice');
    assert.equal((await state()).queued, 'ice');
    for (let leg = 0; leg < 3; leg++) {
      const s = await until({ task: 'pick', phase: 'load', leg });
      assert.equal(s.route, leg === 2 ? 'ice' : 'twins');
      await speak(leg === 1 ? 'deck' : 'box', 'load-' + leg);
      const b = await until({ phase: 'sail', task: 'flag' });
      const pos = b.flags.findIndex(([w, k]) => w === b.wind && k === b.sky);
      assert.ok(pos >= 0);
      await speak(['left', 'middle', 'right'][pos], 'sail-' + leg);
      await until({ phase: 'receipt', leg: leg + 1 });
      await mark('receipt-' + leg);
      if (leg !== 1) await speak('continue', 'continue-' + leg);
      else {
        await until({ task: 'observe', subject: 1 });
        await speak('changed');
        await until({ task: 'explain', theme: 'twins' });
        await speak('because');
        await until({ task: 'revisit', stage: 'shared' });
        await speak('ready', 'next');
        for (const phase of ['review', 'transfer']) {
          const vote = await until({ task: 'pick', phase, ready: true });
          await speak(commands[predictions[vote.route]], phase);
        }
      }
    }
    const test = await until({ task: 'puzzle', lesson: 'test', subject: 1 });
    await speak(commands[test.cards.indexOf(28)], 'answer');
    await until({ task: 'basis' });
    await speak('always');
    await until({ task: 'reflect', lesson: 'coach' });
    await speak('ready', 'practice');
    const extra = await until({ task: 'puzzle', lesson: 'practice', subject: 1 });
    await speak(commands[extra.cards.indexOf(24)], 'tryagain');
    await until({ task: 'basis' });
    await speak('chance');
    const result = await until({ task: 'dock' });
    assert.deepEqual(result.findings.seats[0].slice(3, 9), [1, 0, 0, 1, 1, 0]);
    await speak('port');
    await until({ room: false, page: 'title' });
    assert.equal((await status()).open, 0);
    assert.equal(await page.evaluate(() => window.captureTest.calls), 1);
    assert.ok(messages.every((m) => m.status === 200));
    await page.click('#showLog');
    await page.mouse.move(3, 3);
    await wait(300);
    await mark('records');
    await wait(9000);
    await mark('end');
    console.log(
      'PASS: simulated spoken classroom, live experiments, changed route, no physical inputs during lesson.',
      timeline.length,
    );
  },
  {
    args: ['--light'],
    lines: 'build/lesson-camera/learner',
    dir: out,
    size: { width: 1536, height: 960 },
    capture,
    quiet: true,
  },
);
