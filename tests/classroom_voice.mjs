// An entire crew course. Input arrives as PCM on a mocked shared track.
// Only the test sees this answer fixture. The recognizer and page never receive an answer key.
import { studio } from './studio.mjs';
import { voyageTurn } from './voyage_turn.mjs';
import { perSeat, verifyAgenda } from './crew_manifest.mjs';
import { readFileSync, writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import assert from 'node:assert/strict';
const seats = Number(process.env.SPEAKERS || 5);
const lang = 'en';
const duration = Math.max(0, Number(process.env.DURATION || 0));
const name = process.env.RUN_ID || 'voice-class-' + seats + '-' + lang;
assert.ok([5, 10].includes(seats) && lang === 'en' && /^[\w-]+$/.test(name));
const out = 'build/' + name;
const weather = JSON.parse(readFileSync('tests/weather.json')).streams;
const log = JSON.parse(readFileSync('game/content/season.json')).log;
const moves = {
  boast: 'cover',
  read: 'choice1',
  miss: 'choice2',
  bet100: 'choice2',
  sample: 'choice2',
  refit: 'choice3',
  lock1: 'choice2',
  lock2: 'choice1',
  lock3: 'choice3',
  transfer: 'choice3',
};
const signal = [0, 1, 2, 4, 3, 6, 5, 0].map((i) => weather.s4[i][6] * 2 > weather.s4[i][5]);
const ice = [1, 0, 1, 0, 0, 1, 1, 0];
const votes = new Set(['choice', 'tally', 'freight', 'collect']);
function select(s) {
  if (s.task === 'choice') return moves[s.step];
  if (s.task === 'tally') {
    const n = log
      .slice(Math.floor((30 * s.turn) / seats), Math.floor((30 * (s.turn + 1)) / seats))
      .filter(
        ([wind, sky, truth]) =>
          wind === 'gusty' && sky === 'dark' && (s.step === 'match' || truth === 'storm'),
      ).length;
    return ['zero_days', 'one_day', 'two_days', 'three_days'][n];
  }
  if (s.task === 'collect')
    return (s.style === 'signal' ? signal[s.row] : s.style === 'ice' ? ice[s.row] : true) ? 'take' : 'skip';
  if (s.task === 'explain') return { twins: 'because', thin: 'small', transfer: 'transfer_why' }[s.theme];
  if (s.task === 'freight') return s.loads.includes(2) ? 'twocrates' : 'hold';
  if (s.task === 'home') return 'finish';
  if (['next', 'revisit', 'lock'].includes(s.task)) return 'continue_story';
}
await studio(
  async ({ page, until, status, state, wait, shot, messages, say, errors, timeline }) => {
    const start = Date.now(),
      seconds = () => +((Date.now() - start) / 1000).toFixed(3);
    const cdp = await page.context().browser().newBrowserCDPSession();
    const tab = await page.context().newCDPSession(page);
    const rows = [],
      profile = [],
      seen = new Set(),
      bySeat = Array(seats).fill(0),
      legs = new Set();
    const write = (result) =>
      writeFileSync(
        out + '/result.json',
        JSON.stringify(
          {
            result,
            seconds: seconds(),
            steps: seen.size,
            buoys: legs.size,
            bySeat,
            rows,
            profile,
            errors,
            timeline,
            responses: messages.length,
            badResponses: messages.filter((x) => x.status !== 200),
          },
          null,
          2,
        ) + '\n',
      );
    async function sample() {
      const info = await cdp.send('SystemInfo.getProcessInfo');
      const rssKiB = info.processInfo
        .filter((p) => p.type === 'renderer')
        .map((p) => {
          try {
            return (
              Number(
                execFileSync('/bin/ps', ['-p', String(p.id), '-o', 'rss='], { encoding: 'utf-8' }).trim(),
              ) || 0
            );
          } catch {
            return 0;
          }
        });
      const { usedSize: jsBytes, backingStorageSize: backingBytes } = await tab.send('Runtime.getHeapUsage');
      profile.push({ seconds: seconds(), rssKiB, jsBytes, backingBytes, open: (await status()).open });
      write('RUNNING');
    }
    const staged = new Set();
    let repeats = 0;
    const cap = seats * perSeat + 54;
    try {
      await page.selectOption('#course', 'story');
      await page.selectOption('#people', String(seats));
      await shot('lobby');
      await page.click('#join');
      await until({ room: true, people: seats, scope: 'voyage', active: true, ready: true });
      await sample();
      let nudge = false;
      for (let i = 0; i < cap + 18; i++) {
        await page.waitForFunction(() => window.TidewatchRadio.light === 1, null, { timeout: 45000 });
        const s = await state();
        assert.ok(s.active && s.ready && s.room && s.scope === 'voyage');
        const key = select(s);
        assert.ok(key, 'Unexpected task ' + s.task);
        seen.add(s.index);
        const tag = s.step + '-' + s.task;
        if (!staged.has(tag) && (!s.step.includes('_') || s.task === 'collect' || s.step.endsWith('_0'))) {
          await shot(String(s.index).padStart(2, '0') + '-' + tag);
          staged.add(tag);
        }
        // Allow a real reminder to occur after a pupil is silent, then answer.
        if (!nudge && duration && s.index === 4 && s.task === 'tally') {
          const before = s.revision;
          await page.waitForFunction((n) => window.captureTest.states.at(-1).revision > n, before, {
            timeout: 32000,
          });
          const reminded = await state();
          assert.equal(reminded.turn, s.turn);
          assert.equal(reminded.task, 'tally');
          assert.ok(['lesson_map', 'lesson_hold'].includes(reminded.caption), reminded.caption);
          await shot('prompt');
          nudge = true;
        }
        if (!nudge && s.index > 4 && duration) throw Error('Missing nudge');
        if (s.index === 9 && s.task === 'freight' && s.turn === 1 && !staged.has('refocus')) {
          const focused = await say('trivia', { language: lang });
          assert.equal(focused.caption, 'lesson_shore');
          assert.equal(focused.turn, s.turn);
          assert.equal(focused.task, s.task);
          staged.add('refocus');
          await shot('refocus');
        }
        // Spread the crew decisions over the class, keeping a green mic between turns.
        const target = duration * (s.task === 'home' ? 1 : Math.min(0.998, (i + 1) / cap));
        let rest = target - seconds();
        while (rest > 0.05) {
          await wait(1000 * Math.min(rest, 10));
          rest = target - seconds();
          assert.ok((await status()).open === 1);
        }
        const { now, checked, retries } = await voyageTurn(s, key, {
          say,
          messages,
          onRetry(phrase, caption) {
            repeats++;
            assert.ok(repeats <= Math.ceil(cap * 0.04), 'More than 4% repeated attempts');
            console.log('Retry', i + 1, phrase, caption);
          },
        });
        if (votes.has(s.task)) {
          if (now.task === s.task && now.index === s.index && now.row === s.row) {
            assert.equal(now.turn, (s.turn + 1) % seats, JSON.stringify({ s, now, key }));
          }
          bySeat[s.turn]++;
        }
        if (s.task === 'collect') legs.add(s.index + '-' + s.row);
        rows.push({
          at: seconds(),
          index: s.index,
          step: s.step,
          task: s.task,
          row: s.row,
          turn: s.turn,
          key,
          checked,
          retries,
          next: now.task,
          reply: now.caption,
        });
        if (i % 8 === 0 || !now.room) {
          await sample();
          console.log(
            seconds(),
            i + 1,
            s.step,
            s.task,
            'step',
            seen.size,
            'buoys',
            legs.size,
            'errors',
            errors.length,
          );
        }
        if (!now.room) break;
      }
      await until({ page: 'title', room: false });
      await wait();
      assert.equal(await page.evaluate(() => window.captureTest.calls), 1);
      assert.equal((await status()).open, 0);
      assert.equal(seen.size, 44);
      assert.equal(legs.size, 30);
      assert.ok(staged.has('refocus'));
      verifyAgenda(rows, seats);
      assert.ok(
        bySeat.every((n) => n === perSeat),
        JSON.stringify(bySeat),
      );
      assert.equal(rows.filter((r) => r.task === 'explain').length, 3);
      assert.ok(messages.every((m) => m.status === 200));
      assert.ok(!errors.length);
      assert.ok(seconds() >= duration);
      write('PASS');
      console.log('PASS: shared mic,', seats, 'seats', timeline.length, 'utterances', seconds(), 'seconds');
    } catch (error) {
      write('FAIL');
      throw error;
    }
  },
  { dir: out, quiet: true },
);
