import { studio } from './studio.mjs';
import { voyageTurn, sameQuestion } from './voyage_turn.mjs';
import { verifyAgenda } from './crew_manifest.mjs';
import { writeFileSync } from 'node:fs';
import assert from 'node:assert/strict';
const lang = 'en';
const dir = 'build/voyage-voice-' + lang + (process.env.RUN_ID || '');
const choices = {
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
const lanes = [1, 0, 2, 1, 2, 0, 1, 2, 1, 0];
const observed = [];
const select = (s) =>
  ({
    home: 'finish',
    next: 'continue_story',
    revisit: 'continue_story',
    explain: { twins: 'because', thin: 'small', transfer: 'transfer_why' }[s.theme],
    tally: s.step === 'match' ? 'ten' : 'seven',
    choice: choices[s.step],
    freight: s.loads?.includes(2) ? 'twocrates' : 'hold',
    lane: ['top', 'middle', 'bottom'][lanes[s.row]],
    leap: 'leap',
    collect: s.style === 'signal' && s.row % 2 === 1 ? 'skip' : 'take',
  })[s.task];
await studio(
  async ({ page, wait, until, state, status, shot, messages, timeline, say }) => {
    const started = Date.now();
    const snapshots = [],
      rows = [];
    let retries = 0;
    const startedScreens = new Set();
    const save = (result) =>
      writeFileSync(
        dir + '/result.json',
        JSON.stringify(
          {
            result,
            seconds: Math.round((Date.now() - started) / 1000),
            timeline,
            messages,
            observed,
            snapshots,
            rows,
            retries,
          },
          null,
          2,
        ) + '\n',
      );
    const observe = (old, key, s, attempt, action) => {
      observed.push({
        step: old.step,
        index: old.index,
        task: old.task,
        key,
        attempt,
        action,
        next: s.task,
        caption: s.caption,
      });
      console.log(
        observed.length,
        old.index,
        old.task,
        key,
        '->',
        s.step || s.page,
        s.task || '',
        s.caption || '',
        timeline.at(-1).ms,
      );
      save('ongoing');
    };
    try {
      await page.selectOption('#course', 'story');
      await page.click('#join');
      await until({ active: true, room: true, scope: 'voyage', ready: true });
      for (let i = 0; i < 185; i++) {
        await page.waitForFunction(() => window.TidewatchRadio.light === 1, null, { timeout: 44000 });
        let s = await state();
        snapshots.push(s);
        const id = s.step + '-' + s.task;
        if (
          !startedScreens.has(id) &&
          (!s.step.includes('_') || s.task === 'collect' || s.step.endsWith('_0'))
        ) {
          await shot(String(s.index).padStart(2, '0') + '-' + id);
          startedScreens.add(id);
        }
        let key = select(s);
        // Stage one unavailable quantity at the marker where an unclear
        // recording used to lead to four identical replies.
        if (s.task === 'freight' && s.step === 's3_2') {
          assert.deepEqual(s.loads, [1, 2, 3]);
          const start = messages.length;
          const again = await say('too_many', { language: lang, advance: 'decision', timeout: 45000 });
          const calls = messages.slice(start);
          const packet = calls.find((m) => m.name === '/api/ask')?.result?.packet;
          observe(s, 'too_many', again, 0, packet);
          assert.deepEqual(
            calls.map((m) => m.name),
            ['/api/asr/en', '/api/ask'],
          );
          assert.equal(packet?.op, 'repair');
          assert.equal(packet.value, 1);
          assert.equal(packet.turn, s.turn);
          sameQuestion(s, again);
          assert.equal(again.caption, 'voice_crates_again');
          await shot('ask-for-number');
          s = again;
          key = 'choose_two';
        }
        assert.ok(key, 'Missing expression for ' + s.task);
        const {
          now,
          checked,
          retries: repeated,
        } = await voyageTurn(s, key, {
          say,
          messages,
          onAttempt: observe,
          onRetry() {
            retries++;
            assert.ok(retries <= 4, 'More than four rejected utterances');
          },
        });
        rows.push({
          index: s.index,
          step: s.step,
          task: s.task,
          row: s.row,
          turn: s.turn,
          key,
          checked,
          retries: repeated,
          next: now.task,
        });
        if (!now.room) break;
      }
      await until({ room: false, page: 'title' }, 10000);
      await wait(400);
      assert.equal((await status()).open, 0);
      assert.equal(await page.evaluate(() => window.captureTest.calls), 1);
      assert.equal(rows.filter((x) => x.task === 'leap').length, 2);
      assert.equal(rows.filter((x) => x.task === 'lane').length, 14);
      assert.equal(rows.filter((x) => x.task === 'collect').length, 16);
      assert.equal(observed.filter((x) => x.key === 'too_many').length, 1);
      assert.equal(observed.length, rows.length + rows.filter((r) => r.checked).length + retries + 1);
      // Solo steers at the same 14 markers where a crew votes to collect.
      // The two jumps take place between markers and are checked above.
      verifyAgenda(
        rows.filter((r) => r.task !== 'leap').map((r) => (r.task === 'lane' ? { ...r, task: 'collect' } : r)),
        1,
      );
      assert.ok(messages.every((m) => m.status === 200));
      save('PASS');
      console.log(
        'PASS: Full synthetic spoken class',
        lang,
        observed.length,
        'turns, one microphone authorization and no other inputs.',
      );
    } catch (e) {
      save('FAIL');
      throw e;
    }
  },
  { dir, quiet: true },
);
