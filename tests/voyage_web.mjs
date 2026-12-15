import { studio } from './studio.mjs';
import assert from 'node:assert/strict';
import { writeFileSync } from 'node:fs';

const dir = 'build/studio-story' + (process.env.RUN_ID || '');
const options = {
  boast: 'Cover it',
  read: 'Storm',
  miss: 'It can miss',
  bet100: 'About seven in ten',
  sample: 'Too few days',
  refit: 'Still unsure',
  lock1: 'A pattern I saw',
  lock2: 'Test new days',
  lock3: 'Admit uncertainty',
  transfer: 'About eight in ten',
};
const wave = [1, 0, 2, 1, 2, 0, 1, 2, 1, 0];
const seen = new Set();
await studio(
  async ({ page, state, wait, shot, until, status, text, messages }) => {
    const rows = [];
    const say = async (words) => {
      const b = await state();
      const ms = Date.now();
      await text(words);
      const now = await state();
      rows.push([b.index, b.step, b.task, words, now.task, Date.now() - ms]);
      if (!process.env.QUIET) console.log(rows.at(-1).join(' '), now.caption);
      return now;
    };
    const start = async () => {
      await page.selectOption('#course', 'story');
      await page.click('#silent');
      return until({ room: true, scope: 'voyage', active: true, ready: true });
    };
    try {
      const b = await start();
      assert.equal(b.step, 'boast');
      await shot('01-opening');
      await say('Cover it');
      await until({ feedback: true });
      await say('Keep going');
      await until({ step: 'mission', ready: true });
      await wait(1100);
      await page.reload();
      await until({ page: 'title', ready: true });
      const restored = await start();
      assert.equal(restored.step, 'mission');
      assert.equal(restored.resumed, 2);
      for (let i = 0; i < 190; i++) {
        await page.waitForFunction(
          () => {
            const s = window.captureTest.states.at(-1);
            return s?.active && s?.ready && s.task !== 'moving';
          },
          null,
          { timeout: 11000 },
        );
        const s = await state();
        const id = s.index + '-' + s.task + '-' + s.step + (s.row !== undefined ? '-' + s.row : '');
        if (!seen.has(id) && (s.row === undefined || s.row === 0 || s.task === 'leap')) await shot(id);
        seen.add(id);
        if (s.task === 'home') {
          await say('Return to port');
          await until({ page: 'title', room: false });
          break;
        }
        if (s.task === 'explain')
          await say(
            {
              twins: 'Three days were clear',
              thin: 'Only two days. The sample is too small.',
              transfer: 'About eight out of ten days had storms',
            }[s.theme],
          );
        else if (s.task === 'revisit') await say('I am ready');
        else if (s.task === 'choice') await say(options[s.step]);
        else if (s.task === 'next') await say('I am ready');
        else if (s.task === 'tally') await say(s.step === 'match' ? 'I counted ten days' : 'Seven days');
        else if (s.task === 'freight') {
          if (s.step === 's3_0') {
            const again = await say('Nine crates');
            assert.equal(again.caption, 'voice_crates_again');
            for (const field of ['index', 'step', 'turn', 'task', 'feedback', 'loads'])
              assert.deepEqual(again[field], s[field]);
            assert.match(await page.textContent('#line'), /I choose ___ crates/);
            assert.ok((await page.textContent('#line')).includes(s.loads.join(', ')));
            await shot('repeat-freight');
          }
          await say(s.loads.includes(2) ? 'I choose two crates' : 'Zero crates');
        } else if (s.task === 'lane') await say(['top', 'middle', 'bottom'][wave[s.row]]);
        else if (s.task === 'leap') await say('jump');
        else if (s.task === 'collect') await say(s.row % 2 === 0 ? 'take it' : 'pass');
        else assert.fail('Unexpected task ' + s.task);
        if (
          rows.length > 3 &&
          rows.slice(-3).every((r) => r.slice(0, 4).join() === rows.at(-1).slice(0, 4).join()) &&
          s.task !== 'collect'
        )
          assert.fail('Repeated question ' + s.step);
      }
      assert.ok(seen.has('42-home-finish') || rows.some((r) => r[1] === 'finish'));
      assert.equal((await state()).page, 'title');
      assert.equal((await status()).open, 0);
      assert.ok(messages.every((m) => m.status === 200));
      console.log(
        'PASS',
        rows.length,
        'spoken-format text decisions and saved resume, including all four crossings.',
      );
    } finally {
      writeFileSync(
        dir + '/result.json',
        JSON.stringify(
          { rows, states: await page.evaluate(() => window.captureTest.states), messages },
          null,
          2,
        ) + '\n',
      );
    }
  },
  { args: ['--light', '--text'], dir },
);
