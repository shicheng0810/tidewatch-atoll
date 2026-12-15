// Classroom outcomes remain browser-local. The student test fixture reads only
// the visible option codes. It does not invoke game internals or a model API.
import { studio } from './studio.mjs';
import { readFileSync, writeFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { PNG } from 'pngjs';
const lang = 'en';
const audio = process.env.ACOUSTIC === '1';
const out = 'build/islands-' + (audio ? 'audio-' : 'text-') + lang;
const keys = ['choice1', 'choice2', 'choice3'];
const ports = ['wind', 'twins', 'thin', 'ice'];
const wetAnswers = { wind: 2, twins: 1, thin: 2, ice: 0 };
const evidence = {
  wind: ['pair', 'I checked both the wind and the sky'],
  twins: ['because', 'There were three clear days in our log'],
  thin: ['small', 'The sample is too small'],
  ice: ['absence', 'We have no ice wind records'],
};
await studio(
  async ({ page, state, shot, wait, until, text, say, status, messages, timeline, errors }) => {
    await page.route('**/api/ask', async (route) => {
      const body = route.request().postDataJSON();
      assert.ok(!Object.hasOwn(body.state, 'findings'));
      await route.continue();
    });
    await page.selectOption('#group', 'A');
    const readLog = () =>
      page.evaluate(() => JSON.parse(localStorage.getItem('tidewatch.islands.1.A-1') || '[]'));
    const mark = async (id) => {
      await wait(220);
      await shot(id);
    };
    // Compare the actual question and all eight records. A word request may
    // change the speech bubble, never highlight a matching day or reveal a hint.
    function cardDifference(first, second) {
      const a = PNG.sync.read(readFileSync(out + '/' + first + '.png'));
      const b = PNG.sync.read(readFileSync(out + '/' + second + '.png'));
      const { width: w, height: h } = a;
      assert.equal(w, b.width);
      assert.equal(h, b.height);
      let total = 0,
        changed = 0;
      for (let y = Math.floor(0.27 * h); y < 0.5 * h; y++)
        for (let x = Math.floor(0.08 * w); x < 0.91 * w; x++) {
          const p = (y * w + x) * 4;
          total++;
          if ([0, 1, 2].some((n) => Math.abs(a.data[p + n] - b.data[p + n]) > 12)) changed++;
        }
      return changed / total;
    }
    function move(key, words) {
      return audio ? say(key, { language: lang }) : text(words);
    }
    async function pick(i) {
      assert.ok(i >= 0 && i < 3);
      await move(keys[i], 'I choose number ' + (i + 1));
      if ((await state()).task === 'verify') await move('yes', 'Yes');
    }
    async function experiment(unit) {
      const jobs = [
        [
          ['onlysky', 'Sky only'],
          ['both_lab', 'Both clues'],
        ],
        [
          ['ten_again', 'Try ten nights'],
          ['hundred', 'Try a hundred nights'],
        ],
        [
          ['dark_lab', 'Add a dark night'],
          ['glow_lab', 'Add a glow'],
        ],
        [
          ['old_lab', 'Old wind'],
          ['new_lab', 'Missing wind'],
        ],
      ];
      const original = await until({ task: 'reflect', subject: unit, experiment: -1 });
      assert.deepEqual(original.trial, [0, 0, 0, -1, 0]);
      for (const [operation, words] of [...jobs[unit], ['reset_lab', 'Start over']].entries()) {
        await move(...words);
        if ((await state()).task === 'verify') await move('yes', 'Yes');
        const view = await until(
          { task: 'reflect', subject: unit, experiment: operation === 2 ? -1 : operation },
          6500,
        );
        assert.equal(view.turn, original.turn);
        if (operation === 2) assert.deepEqual(view.trial, original.trial);
        else {
          if (unit === 1) assert.equal(view.trial[1], operation === 1 ? 100 : 10);
          if (unit >= 2) assert.equal(view.trial[2], operation + 1);
          await wait(1150);
          await shot('03-lab-' + unit + '-' + operation);
        }
      }
    }
    async function voyage(unit) {
      for (let leg = 0; leg < 3; leg++) {
        const s = await until({ lesson: 'water', phase: 'load', leg, ready: true });
        if (leg < 2) assert.equal(s.route, ports[unit]);
        if (!audio && leg === 0) {
          await text(unit === 3 ? 'Try a smaller sample' : 'Let’s try the ice route');
          const after = await state();
          assert.equal(after.route, s.route);
          assert.equal(after.queued, unit === 3 ? 'thin' : 'ice', JSON.stringify(after));
        }
        await move('box', 'Box one');
        const b = await until({ task: 'flag', phase: 'sail', ready: true });
        const at = b.flags.findIndex(([wind, sky]) => b.wind === wind && b.sky === sky);
        assert.ok(at >= 0);
        if (leg === 0) await mark('04-sail-' + unit);
        await move(['left', 'middle', 'right'][at], ['Left', 'Middle', 'Right'][at]);
        await until({ phase: 'receipt', leg: leg + 1, ready: true });
        if (leg === 1) {
          const witness = await until({ task: 'observe', subject: unit });
          assert.ok(!Object.hasOwn(witness, 'observed'));
          await mark('04-watch-' + unit);
          if (!audio && unit === 0) {
            await text('The sky');
            assert.equal((await state()).task, 'observe');
            assert.equal((await state()).caption, 'focus_wind');
          }
          await move(
            ['wind_changed', 'changed', 'four_nights', 'two_days'][unit],
            ['The wind changed', 'The weather was different', 'Four days', 'Two days'][unit],
          );
          if ((await state()).task === 'verify') await move('yes', 'Yes');
        } else await move('continue', 'Keep going');
        if (leg === 1) {
          await until({ task: 'explain', theme: ports[unit] });
          await mark('05-explain-' + unit);
          await move(...evidence[ports[unit]]);
          await until({ task: 'revisit', stage: 'shared' });
          await move('continue', 'I am ready');
          const review = await until({ task: 'pick', phase: 'review', ready: true });
          await pick(wetAnswers[review.route]);
          const transfer = await until({ task: 'pick', phase: 'transfer', ready: true });
          await pick(wetAnswers[transfer.route]);
        }
      }
    }
    async function speakReason(s, why, words) {
      await until({ task: 'basis', subject: s.subject, ready: true });
      await move(why, words);
    }
    // A token in a denial is not a new submission. A one-clue
    // explanation earns a hint, which must survive a later re-choice.
    async function incomplete(words, cue) {
      const was = await state();
      const count = (await readLog()).length;
      assert.equal(was.task, 'basis');
      await text(words);
      const held = await until({ task: 'basis', turn: was.turn, lesson: was.lesson });
      assert.deepEqual(held.cards, was.cards);
      assert.equal((await readLog()).length, count);
      const answer = messages.filter((m) => m.name === '/api/ask').at(-1)?.result?.packet;
      assert.notEqual(answer?.op, 'proof', words);
      if (cue) {
        assert.equal(answer.action, 'hint');
        assert.equal(held.caption, cue);
      } else {
        assert.equal(answer?.op, 'repair', words);
        const note = await page.textContent('#line');
        if (was.subject === 0) assert.match(note, /I counted ___ nights/);
        if (was.subject === 3) {
          assert.equal(held.caption, 'island_wind_again');
          assert.match(note, /We have no record of ___/);
          assert.doesNotMatch(note, /calm|gusty|ice wind/i);
          await mark('13-blank-reason');
        }
      }
    }
    async function start(v) {
      await page.selectOption('#course', v);
      await page.click(audio ? '#join' : '#silent');
      await until({ task: 'puzzle', room: true, scope: 'island', active: true, ready: true });
    }
    async function toPort(length) {
      const dock = await until({ task: 'dock', lesson: 'summary' });
      await mark('09-summary-' + length);
      const list = await readLog();
      assert.equal(list.length, length);
      assert.deepEqual(list.at(-1).seats, dock.findings.seats);
      assert.deepEqual(
        Object.keys(list.at(-1)).sort(),
        [
          'v',
          'unit',
          'previous',
          'sequence',
          'review',
          'seats',
          'at',
          'prior',
          ...(length > 1 ? ['started'] : []),
          ...(length === 2 ? [] : ['wordHelp']),
        ].sort(),
      );
      await move('port', 'Return to port');
      await until({ page: 'title', room: false, ready: true });
      assert.equal((await status()).open, 0);
      return list.at(-1);
    }
    try {
      assert.equal(await page.inputValue('#course'), 'unit0');
      assert.ok(await page.locator('#recall').evaluate((option) => option.disabled));
      await mark('00-lobby');
      await page.click('#showLog');
      await mark('00-map');
      const progress = () => page.locator('.routeMap small').allTextContents();
      assert.deepEqual(await progress(), Array(4).fill('No record'));
      await page.click('#record button[value=close]');
      await start('unit0');
      await mark('01-warm');
      const warm = await state();
      assert.equal(warm.lesson, 'warm');
      await move('how_play', 'How do I play?');
      const help = await until({ task: 'puzzle', lesson: 'warm', caption: 'guide_speak', turn: warm.turn });
      assert.deepEqual(help.cards, warm.cards);
      if (!audio) {
        await text('我选第二个');
        await until({ task: 'puzzle', caption: 'guide_english', turn: warm.turn });
        assert.match(await page.textContent('#line'), /English/);
      }
      await move('trivia', 'Tell me a dinosaur joke');
      assert.equal((await state()).caption, 'island_back');
      if (!audio) {
        await text('My cat is dark');
        assert.equal((await state()).caption, 'back_again');
        assert.equal((await state()).task, 'puzzle');
      }
      await move('pause', 'Let me think');
      await until({ task: 'resume' });
      await move('resume', 'Keep going');
      await until({ task: 'puzzle' });
      await move('unsure', 'I am not sure');
      await until({ lesson: 'launch', task: 'reflect' });
      await mark('02-model');
      await experiment(0);
      await move('continue', 'I am ready');
      await voyage(0);
      const exit = await until({ task: 'puzzle', lesson: 'test', subject: 0 });
      await mark('06-exit');
      {
        for (const [key, caption, phrase] of [
          ['meaning', 'word_evidence', 'What does evidence mean?'],
          ['another', 'example_evidence', 'Can you give me an example?'],
        ]) {
          await move(key, phrase);
          const held = await until({ task: 'puzzle', lesson: 'test', turn: exit.turn, caption });
          assert.deepEqual(held.cards, exit.cards);
          assert.equal(held.prompt, exit.prompt);
          assert.equal((await readLog()).length, 0);
          await mark('06-' + caption);
          const ratio = cardDifference('06-exit', '06-' + caption);
          console.log('Word help · change in visible task', caption, ratio);
          assert.ok(ratio < 0.002, 'Word help exposed the evidence or changed the question');
        }
      }
      if (!audio) {
        await pick(exit.cards.indexOf(11));
        await until({ task: 'basis' });
        await incomplete('I counted for matching nights.');
        await until({ task: 'basis', turn: exit.turn, lesson: 'test', caption: 'island_count_again' });
        await incomplete('I did not find four matching nights');
        await text('I stayed four nights at a hotel');
        await until({ task: 'basis', turn: exit.turn, lesson: 'test', caption: 'island_back' });
        await incomplete('Four nights match the sky only', 'island_wind_hint');
        await mark('07-filter-hint');
        assert.ok(cardDifference('06-exit', '07-filter-hint') > 0.04, 'Missing requested clue');
        await text('Choose again');
        await until({ task: 'puzzle', lesson: 'test' });
      }
      await pick(exit.cards.indexOf(12));
      await mark('07-why');
      // Correct choice, but counted the entire log. A common distractor.
      await speakReason(exit, 'eight_nights', 'Eight nights matched');
      await until({ task: 'reflect', lesson: 'coach' });
      await mark('08-model');
      await move('continue', 'I am ready');
      const extra = await until({ task: 'puzzle', lesson: 'practice' });
      await pick(extra.cards.indexOf(11));
      await speakReason(extra, 'four_nights', 'Four nights matched');
      const first = await toPort(1);
      assert.deepEqual(first.seats[0], [2, -1, 0, 1, 0, 1, 1, 1, 0, -1, -1, 0]);
      assert.deepEqual(first.wordHelp, [[0, audio ? 1 : 2, 0, 0]]);
      await page.click('#showLog');
      await mark('10-report');
      assert.equal((await progress())[0], 'Latest new case · Unaided 0 / 1');
      assert.match(await page.textContent('#findings'), /Both matched after practice · 1/);
      const [d] = await Promise.all([page.waitForEvent('download'), page.click('#saveCsv')]);
      const csv = readFileSync(await d.path(), 'utf8');
      assert.equal(csv.trim().split('\n')[1].split(',')[9], audio ? 'Word' : 'Both');
      assert.ok(csv.includes('New reason') && csv.includes('Wind Gap') && !csv.includes('dinosaur'));
      await page.click('#record button[value=close]');
      if (!audio) {
        await page.reload();
        await until({ launch: true });
        await page.selectOption('#group', 'A');
        assert.ok(!(await page.locator('#recall').evaluate((option) => option.disabled)));
        await page.selectOption('#people', '5');
        assert.ok(await page.locator('#recall').evaluate((option) => option.disabled));
        await page.selectOption('#people', '1');
        await page.selectOption('#course', 'recall');
        assert.match(await page.textContent('#line'), /Practice|Voice is unavailable/);
        // Advance wall time only. Audio, animation and turn timers are untouched.
        await page.evaluate(() => {
          const original = Date.now.bind(Date);
          Date.now = () => original() + 86500000;
        });
        await page.click('#showLog');
        assert.match((await progress())[0], /Due/);
        assert.equal(await page.locator('.routeMap .due').count(), 1);
        await page.click('#record button[value=close]');
        await start('unit1');
        const back = await until({ lesson: 'recall', task: 'puzzle', subject: 0 });
        await mark('11-recall');
        await pick(back.cards.indexOf(10));
        await speakReason(back, 'four_nights', 'Four nights matched');
        await until({ task: 'reflect', lesson: 'remember' });
        await text('I am ready');
        const estimate = await until({ task: 'puzzle', lesson: 'warm', subject: 1 });
        const saved = await readLog();
        // Use a number on this exact card. Talking about pencils cannot cast a vote.
        assert.ok(estimate.cards.includes(27));
        await text('I have seven pencils');
        const again = await until({
          task: 'puzzle',
          lesson: 'warm',
          subject: 1,
          turn: estimate.turn,
          caption: 'island_back',
        });
        assert.deepEqual(again.cards, estimate.cards);
        assert.deepEqual(await readLog(), saved);
        await text('About seven in ten will glow');
        await until({ task: 'reflect', lesson: 'launch' });
        await experiment(1);
        await text('I am ready');
        await voyage(1);
        await until({ task: 'puzzle', lesson: 'test', subject: 1 });
        await text('About three in ten');
        await until({ task: 'basis' });
        await incomplete('I do not think it could go either way.');
        await text('My mother might be busy');
        await until({ task: 'basis', lesson: 'test', caption: 'island_back' });
        await text('It could go either way. It is not a guarantee.');
        const second = await toPort(2);
        assert.deepEqual(second.seats[0], [1, -1, 0, 1, 1, 0, -1, -1, 0, 1, 1, 0]);
        assert.equal(second.previous, 0);
        assert.ok(second.started - second.prior >= 86400000 && second.started <= second.at);
        await page.click('#showLog');
        await mark('12-records');
        assert.deepEqual(await progress(), [
          'Latest review · Unaided 1 / 1',
          'Latest new case · Unaided 1 / 1',
          'No record',
          'No record',
        ]);
        assert.match(await page.textContent('#reviewStatus'), /Delayed review/);
        await page.click('#record button[value=close]');
        // Starting a minute early is practice, even after the clock ticks over.
        const setClock = (at) =>
          page.evaluate((v) => {
            Date.now = () => v;
          }, at);
        await setClock(second.at + 86400000 - 60000);
        await start('recall');
        const short = await until({ lesson: 'recall', subject: 1 });
        for (const [q, caption] of [
          ['What does likely mean?', 'word_likely'],
          ['Could you give me an example?', 'example_likely'],
          ['Repeat that', 'example_likely'],
          ['Repeat the question', short.prompt],
        ]) {
          await text(q);
          const held = await until({ task: 'puzzle', lesson: 'recall', turn: short.turn, caption });
          assert.deepEqual(held.cards, short.cards);
          assert.equal((await readLog()).length, 2);
          if (caption.startsWith('word_') || caption.startsWith('example_')) await mark('12-' + caption);
        }
        await setClock(second.at + 86400000 + 60000);
        await pick(short.cards.indexOf(22));
        await text('It might not glow.');
        await until({ lesson: 'coach' });
        await text('I am ready');
        await until({ lesson: 'practice' });
        await text('I am not sure');
        const third = await toPort(3);
        assert.ok(third.review);
        assert.equal(third.started - third.prior, 86400000 - 60000);
        assert.equal(third.at - third.prior, 86400000 + 60000);
        assert.deepEqual(third.wordHelp, [[0, 0, 0, 1]]);
        await page.click('#showLog');
        assert.match(await page.locator('#results').innerText(), /Word help/);
        assert.match(await page.textContent('#reviewStatus'), /Practice only\. Under 24 hours/);
        const [early] = await Promise.all([page.waitForEvent('download'), page.click('#saveCsv')]);
        assert.equal(
          readFileSync(await early.path(), 'utf8')
            .trim()
            .split('\n')[1]
            .split(',')[14],
          '23',
        );
        await mark('12-word-report');
        await page.click('#record button[value=close]');
        assert.deepEqual(third.seats[0].slice(9), [1, 1, 1]);
        await page.selectOption('#group', 'temp');
        for (const unit of [2, 3]) {
          await start('unit' + unit);
          await text('I am not sure');
          await until({ task: 'reflect' });
          await experiment(unit);
          await text('I am ready');
          await voyage(unit);
          const at = await until({ task: 'puzzle', lesson: 'test', subject: unit });
          await mark('13-test-' + unit);
          if (unit === 2) await text('Log B');
          else {
            await text('I need more time to think');
            await until({ task: 'resume', turn: at.turn });
            await text('Keep going');
            const held = await until({ task: 'puzzle', turn: at.turn });
            assert.deepEqual(held.cards, at.cards);
            await text('Collect more matching records');
          }
          await until({ task: 'basis' });
          await incomplete(unit === 2 ? 'It could not be luck' : 'Ice wind is not missing');
          await text(unit === 2 ? 'The sample is too small' : 'Gusty wind');
          if ((await state()).lesson === 'coach') {
            await text('I am ready');
            await text('I am not sure');
          }
          await until({ task: 'dock' });
          await text('Return to port');
          await until({ page: 'title', room: false, ready: true });
        }
        assert.equal((await readLog()).length, 3);
        await page.selectOption('#group', 'A');
        await page.click('#showLog');
        await page.click('#erase');
        await page.click('#eraseCancel');
        assert.equal((await readLog()).length, 3);
        await page.click('#erase');
        await page.click('#eraseYes');
        assert.equal((await readLog()).length, 0);
        assert.equal(await page.evaluate(() => window.captureTest.calls), 0);
      }
      assert.deepEqual(errors, []);
      console.log(
        'PASS: island classroom',
        lang,
        audio ? 'spoken' : 'text',
        messages.length,
        'local responses',
      );
    } finally {
      writeFileSync(
        out + '/result.json',
        JSON.stringify(
          { timeline, errors, messages: messages.map((m) => [m.name, m.status, m.result?.packet]) },
          null,
          2,
        ) + '\n',
      );
    }
  },
  { dir: out, args: audio ? ['--light'] : ['--light', '--text'] },
);
