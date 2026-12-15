/* Five pupils, one adaptive island. No named student or actual input device.
 * The weather is public in this fixture. The lesson code does not receive keys.
 */
import { studio } from './studio.mjs';
import { writeFileSync, readFileSync } from 'node:fs';
import assert from 'node:assert/strict';

const audio = process.env.ACOUSTIC === '1';
const lang = 'en';
const out = 'build/lesson-five-' + (audio ? lang : 'text');
const words = {
  choice1: 'I choose number one',
  choice2: 'I choose number two',
  choice3: 'I choose number three',
  hint: 'Give me a hint',
  trivia: 'Tell me a joke about dinosaurs',
  ready: 'I am ready',
  box: 'Box one',
  deck: 'Deck three',
  left: 'Left',
  middle: 'Middle',
  right: 'Right',
  continue: 'Keep going',
  because: 'There were three clear days in our log',
  changed: 'The weather was different',
  chance: 'It might stay dark.',
  always: 'It is guaranteed.',
  unsure: 'I am not sure',
  port: 'Return to port',
  ten_again: 'Try ten nights',
  hundred: 'Try a hundred nights',
  yes: 'Yes',
};
const correct = { wind: 2, twins: 1, ice: 0, thin: 2 };
const rates = [7, 3, 8, 4, 9, 6, 2, 1];
const choice = (i) => ['choice1', 'choice2', 'choice3'][i];

await studio(
  async ({ page, state, status, wait, until, say, text, shot, timeline, messages }) => {
    await page.selectOption('#people', '5');
    await page.selectOption('#group', 'B');
    await page.selectOption('#course', 'unit1');
    await page.click(audio ? '#join' : '#silent');
    await until({ room: true, task: 'puzzle', subject: 1, lesson: 'warm', ready: true });
    const rows = [],
      before = Date.now();
    // A new island turn promptly replaces the acknowledgement with a
    // hint. Check even a transient announcement on the shared projection.
    await page.evaluate(() => {
      const history = (window.captureTest.projection = []);
      new MutationObserver((changes) => {
        for (const entry of changes) for (const node of entry.addedNodes) history.push(node.textContent);
      }).observe(document.getElementById('line'), { childList: true });
    });
    const voteCount = Array(5).fill(0);
    const pilot = new Set();
    let refocus = false,
      hinted = false,
      witness,
      explainer;
    async function speak(k) {
      assert.ok(Object.hasOwn(words, k), k);
      const prev = await state();
      const offset = messages.length;
      await page.evaluate(() => {
        window.captureTest.projection.length = 0;
      });
      if (audio) await say(k, { language: lang, timeout: 42000 });
      else await text(words[k]);
      const now = await state();
      const packet = messages.slice(offset).find((m) => m.name === '/api/ask')?.result?.packet;
      if (packet?.op === 'choose') {
        const labels = await page.evaluate(() => window.captureTest.projection);
        const expected = 'Seat ' + (prev.turn + 1) + ' · Choice received.';
        assert.ok(
          labels.includes(expected) || (await status()).note === expected,
          JSON.stringify({ labels, expected }),
        );
        assert.doesNotMatch(labels.join(' '), /I heard “|Days counted ·|Crates on board ·/);
      }
      rows.push([prev.turn, prev.task, prev.lesson, prev.phase, k, now.task, now.caption]);
      console.log(rows.length, Math.round((Date.now() - before) / 1000), rows.at(-1).join(' '));
      assert.equal(now.revision !== prev.revision || now.page !== prev.page, true);
      if (now.task === 'verify') {
        assert.equal(now.turn, prev.turn);
        await speak('yes');
      }
    }
    try {
      for (let attempts = 0; attempts < 105; attempts++) {
        let s = await state();
        if (!s.room) break;
        if (s.task === 'moving' || !s.ready) {
          await page.waitForFunction(() => {
            const b = window.captureTest.states.at(-1);
            return b.ready && b.task !== 'moving';
          });
          s = await state();
        }
        const i = s.turn;
        let key;
        if (s.task === 'puzzle') {
          if (s.lesson === 'warm' && i === 1 && !refocus) {
            await speak('trivia');
            assert.equal((await state()).turn, i);
            assert.equal((await state()).caption, 'island_back');
            await shot('02-refocus');
            refocus = true;
            continue;
          }
          if (s.lesson === 'test' && i === 2 && !hinted) {
            await speak('hint');
            assert.equal((await state()).turn, i);
            hinted = true;
            continue;
          }
          if (s.lesson === 'warm' && i === 0) await shot('01-quiet');
          if (s.lesson === 'test' && i === 1) await shot('06-exit');
          if (s.lesson === 'practice' && i === 2) await shot('08-retry');
          const part = { warm: 1, test: 2, practice: 3 }[s.lesson];
          const rate = rates[(i * 3 + part) % 8];
          const wrong = (s.lesson === 'warm' && i !== 0) || (s.lesson === 'test' && i === 4);
          key = s.lesson !== 'warm' && i === 3 ? 'unsure' : choice(s.cards.indexOf(wrong ? 30 : 20 + rate));
        } else if (s.task === 'basis') {
          key = i === 1 && s.lesson === 'test' ? 'always' : 'chance';
        } else if (s.task === 'reflect') {
          if (s.lesson === 'coach') await shot('07-coach');
          if (s.lesson === 'launch') {
            await speak('ten_again');
            assert.equal((await state()).trial[1], 10);
            await speak('hundred');
            const after = await state();
            assert.equal(after.trial[1], 100);
            assert.equal(after.trial[4], 10);
            assert.equal(after.turn, s.turn);
            await wait(1300);
            await shot('02-test');
          }
          key = 'ready';
        } else if (s.task === 'dock') {
          const table = s.findings.seats;
          assert.deepEqual(
            table.map((r) => r.slice(3, 6)),
            [
              [1, 1, 0],
              [1, 0, 0],
              [1, 1, 1],
              [2, 2, 0],
              [0, 1, 0],
            ],
          );
          assert.deepEqual(
            table.map((r) => r.slice(6, 9)),
            [
              [-1, -1, 0],
              [1, 1, 0],
              [1, 1, 0],
              [2, 2, 0],
              [1, 1, 0],
            ],
          );
          assert.deepEqual(voteCount, [8, 8, 8, 8, 8]);
          assert.equal(pilot.size, 3);
          assert.notEqual(witness, explainer);
          assert.ok(refocus && hinted);
          await wait();
          await shot('09-journey');
          await speak('port');
          await until({ room: false, page: 'title' });
          assert.equal((await status()).open, 0);
          assert.equal(await page.evaluate(() => window.captureTest.calls), audio ? 1 : 0);
          await page.click('#showLog');
          await wait();
          await shot('10-report');
          assert.match(
            await page.textContent('#findings'),
            /Independent choice and reason on the first try · 1\. Both matched after practice · 3\. Still to check · 1\./,
          );
          assert.equal(await page.locator('#results tr').count(), 5);
          const [receipt] = await Promise.all([page.waitForEvent('download'), page.click('#saveCsv')]);
          assert.match(receipt.suggestedFilename(), /^Tidewatch-B-5-\d+\.csv$/);
          await receipt.saveAs(out + '/report.csv');
          if (!audio)
            assert.equal(
              readFileSync(out + '/report.csv', 'utf8')
                .replaceAll('\r', '')
                .replace(/\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z/g, '2025-05-01T16:00:00.000Z'),
              readFileSync('tests/fixtures/five-seats.csv', 'utf8'),
            );
          assert.ok(messages.every((m) => m.status === 200));
          console.log(
            'PASS: 5 seats, 3 deliveries, 40 votes, distinct observation and explanation, 1 independent, 3 supported, 1 revisit',
          );
          return;
        } else if (s.task === 'observe') {
          witness = i;
          key = 'changed';
          await shot('04-watch');
        } else if (s.task === 'explain') {
          explainer = i;
          key = 'because';
          await shot('05-teach');
        } else if (s.task === 'revisit' || s.task === 'continue' || s.task === 'lock') {
          key = 'continue';
        } else if (s.task === 'pick') {
          voteCount[i]++;
          key = s.phase === 'load' ? (i % 2 ? 'deck' : 'box') : choice(correct[s.route]);
        } else if (s.task === 'flag') {
          if (!pilot.has(s.leg)) await shot('03-sail-' + s.leg);
          pilot.add(s.leg);
          voteCount[i]++;
          key = ['left', 'middle', 'right'][s.flags.findIndex(([w, k]) => w === s.wind && k === s.sky)];
        } else throw Error(JSON.stringify(s));
        await speak(key);
      }
      throw Error('Lesson did not finish');
    } finally {
      writeFileSync(
        out + '/result.json',
        JSON.stringify(
          {
            rows,
            timeline,
            witness,
            explainer,
            voteCount,
            seconds: Math.round((Date.now() - before) / 1000),
          },
          null,
          2,
        ) + '\n',
      );
    }
  },
  { args: audio ? ['--light'] : ['--light', '--text'], dir: out, quiet: true },
);
