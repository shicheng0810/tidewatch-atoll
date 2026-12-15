/* Full island term, one isolated profile. Invented students and dates.
 * Run after tests/speech_fixtures.py. The script listens for the actual
 * speaking gate and injects only simulated microphone audio after each join.
 * Date.now changes only in the fresh test page, never in macOS or game files.
 */
import assert from 'node:assert/strict';
import { existsSync, mkdirSync, writeFileSync, unlinkSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { studio } from './studio.mjs';
const out = 'build/qa/simulated-term' + (process.env.TERM_ID || '');
mkdirSync(out, { recursive: true });
const audio = process.env.ACOUSTIC !== '0';
const size = 5;
const standard = { wind: 2, twins: 1, thin: 2, ice: 0 };
const lessonNames = ['Wind Gap', 'Twin Beacons', 'Sun Shoal', 'Ice Reach'];
const experiments = [
  ['onlysky', 'both_lab'],
  ['ten_again', 'hundred'],
  ['dark_lab', 'glow_lab'],
  ['old_lab', 'new_lab'],
];
const prompts = ['wind_changed', 'changed', 'four_nights', 'two_days'];
const reasons = ['pair', 'because', 'small', 'absence'];
const locations = ['left', 'middle', 'right'];
const retryAs = {
  three_matches: 'three_days',
  five_matches: 'answer_five',
  no_calm: 'restated_calm',
  no_gusty: 'restated_gusty',
  no_ice: 'restated_ice',
  absence: 'ice_record',
};
const trialLines = {
  answer_five: 'I counted five nights.',
  ice_record: 'There are no records for ice.',
  three_matches: 'Three nights match.',
  five_matches: 'Five nights matched.',
  no_gusty: 'Gusty wind is missing.',
  no_ice: 'We need ice wind records.',
};
if (audio) {
  for (const [key, line] of Object.entries(trialLines)) {
    const file = 'build/qa/speech/en-' + key;
    if (existsSync(file + '.wav')) continue;
    execFileSync('/usr/bin/say', ['-v', 'Samantha', '-r', '155', '-o', file + '.aiff', line]);
    execFileSync('ffmpeg', [
      '-loglevel',
      'error',
      '-y',
      '-i',
      file + '.aiff',
      '-ac',
      '1',
      '-ar',
      '16000',
      '-c:a',
      'pcm_s16le',
      file + '.wav',
    ]);
    unlinkSync(file + '.aiff');
  }
}
const scripts = JSON.parse(
  execFileSync('python3', [
    '-B',
    '-c',
    'import sys,json;sys.path.insert(0,"tests");from speech_fixtures import LINES,ISLAND_LINES,RESTATEMENTS;print(json.dumps({k:LINES[k]|ISLAND_LINES[k]|RESTATEMENTS for k in LINES}))',
  ]),
);
Object.assign(scripts.en, trialLines);
// An independent fixture follows the order of the three displayed logbooks.
// The production network protocol never includes solution positions.
function logLetter(cycle, seat, part) {
  let word = 0x811c9dc5;
  for (const c of Buffer.from('class:' + seat + ':2:' + part)) word = Math.imul(word ^ c, 0x1000193);
  word ^= Math.imul(cycle + 1, 0x9e3779b1);
  const books = [0, 1, 2];
  for (let i = 2; i > 0; i--) {
    word = (word + 0x6d2b79f5) >>> 0;
    let t = Math.imul(word ^ (word >>> 15), word | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    const j = Math.floor((((t ^ (t >>> 14)) >>> 0) / 4294967296) * (i + 1));
    [books[i], books[j]] = [books[j], books[i]];
  }
  return books.indexOf(2);
}
function decision(state, cycle) {
  const { turn: i, subject: u, lesson: l, cards } = state;
  const part = { recall: 0, warm: 1, test: 2, practice: 3 }[l];
  const serial = cycle * 7 + i * 3 + part;
  const mode = (cycle + i + part) % 3;
  const want = [
    [11, 10, 12][mode],
    20 + [7, 3, 8, 4, 9, 6, 2, 1][serial % 8],
    40 + logLetter(cycle, i, part),
    50,
  ][u];
  if (state.task === 'puzzle') {
    assert.ok(cards.includes(want), JSON.stringify({ cards, want, cycle, u, l, i }));
    return 'choice' + (1 + cards.indexOf(want));
  }
  const wind = (cycle + i + part + u) % 3;
  const nights = mode === 2 ? 4 : [3, 4, 5, 4, 3, 5][serial % 6];
  return [
    { 3: 'three_matches', 4: 'four_nights', 5: 'five_matches' }[nights],
    'chance',
    'few',
    ['no_calm', 'no_gusty', 'no_ice'][wind],
  ][u];
}
const began = Date.now();
const report = { sessions: [], checks: [], audio, rows: [], restatements: [], problems: [] };
function record() {
  report.seconds = Math.round((Date.now() - began) / 1000);
  writeFileSync(out + '/result.json', JSON.stringify(report, null, 2) + '\n');
}
await studio(
  async ({ page, shot, state, say, text, until, status, messages, errors, timeline, wait }) => {
    const timebase = Date.now() - 6 * 86400000;
    const prior = new Map();
    const group = 'D';
    const schedule = ['unit0', 'unit1', 'unit2', 'unit3', 'recall', 'recall', 'recall', 'recall'];
    const ledger = () =>
      page.evaluate(() => JSON.parse(localStorage.getItem('tidewatch.islands.1.D-5') || '[]'));
    let cycle = 0;
    const lang = 'en';
    async function speak(k, expected = null) {
      for (let attempt = 0; attempt < 4; attempt++) {
        const before = await state();
        const s0 = messages.length;
        const spoken = attempt > 0 && Object.hasOwn(retryAs, k) ? retryAs[k] : k;
        if (audio) await say(spoken, { language: lang, advance: 'decision', timeout: 45000 });
        else await text(scripts[lang][spoken]);
        const after = await state();
        const packet = messages.slice(s0).find((m) => m.name === '/api/ask')?.result?.packet;
        const retry =
          before.revision === after.revision ||
          ['retry', 'repair'].includes(packet?.op) ||
          after.caption === 'voice_retry' ||
          (['basis', 'observe', 'explain'].includes(before.task) &&
            before.task === after.task &&
            before.turn === after.turn &&
            before.lesson === after.lesson);
        report.rows.push([
          cycle,
          lang,
          before.lesson,
          before.task,
          before.turn,
          spoken,
          packet?.op || packet?.action,
          packet?.value,
          after.task,
          after.caption,
        ]);
        record();
        if (report.rows.length % 8 === 1 || retry)
          console.log('turn', report.rows.length, report.seconds, report.rows.at(-1).join(' '));
        if (retry) {
          assert.equal(after.turn, before.turn);
          assert.equal(after.task, before.task);
          if (before.task === 'basis' && before.subject === 3 && packet?.op === 'repair') {
            assert.equal(after.lesson, before.lesson);
            assert.equal(after.subject, before.subject);
            assert.equal(after.position, before.position);
            assert.equal(after.size, before.size);
            if (packet.value === 1) assert.equal(after.caption, 'island_wind_again');
            await page.waitForFunction(() => window.TidewatchRadio.light === 1);
            const note = await page.textContent('#line');
            assert.match(note, /We have no record of ___/);
            assert.doesNotMatch(note, /calm|gusty|ice wind/i);
            if (!report.restatements.length) await shot('ask-again');
            report.restatements.push({ cycle, turn: before.turn, spoken, note });
          }
          continue;
        }
        if (spoken.startsWith('restated_')) {
          assert.equal(packet?.op, 'proof');
          assert.equal(packet.value, { restated_calm: 13, restated_gusty: 14, restated_ice: 15 }[spoken]);
        }
        if (after.task === 'verify') {
          assert.equal(before.turn, after.turn);
          assert.notEqual(k, 'yes');
          if (expected !== null) assert.equal(packet?.value, expected, JSON.stringify(report.rows.at(-1)));
          return speak('yes');
        }
        if (expected !== null && packet?.op)
          assert.equal(packet.value, expected, JSON.stringify(report.rows.at(-1)));
        return after;
      }
      throw Error('No response to ' + k);
    }
    try {
      for (cycle = 0; cycle < schedule.length; cycle++) {
        if (cycle) await page.reload();
        await until({ launch: true }, 45000);
        const offset = Date.now() - timebase - Math.min(4, cycle) * 25 * 3600000;
        await page.evaluate((shift) => {
          const now = Date.now.bind(Date);
          Date.now = () => now() - shift;
        }, offset);
        const now = Date.now() - offset;
        const due = [...prior].filter(([_, at]) => now - at >= 86400000).sort((a, b) => a[1] - b[1]);
        const old = due[0]?.[0] ?? -1;
        const island = cycle < 4 ? cycle : old;
        assert.ok(island >= 0);
        await page.selectOption('#people', String(size));
        await page.selectOption('#group', group);
        await page.selectOption('#course', schedule[cycle]);
        assert.equal((await ledger()).length, cycle);
        await page.click(audio ? '#join' : '#silent');
        await until(
          {
            room: true,
            scope: 'island',
            ready: true,
            task: 'puzzle',
            subject: old >= 0 ? old : island,
            lesson: old >= 0 ? 'recall' : 'warm',
          },
          60000,
        );
        const witnesses = [];
        const votes = Array(size).fill(0);
        const first = report.rows.length;
        const table = [];
        let changed = false;
        let hints = 0;
        let done = false;
        for (let step = 0; step < 110; step++) {
          await page.waitForFunction(
            () => {
              const b = window.captureTest.states.at(-1);
              return b.room && b.ready && b.task !== 'moving';
            },
            null,
            { timeout: 45000 },
          );
          const b = await state();
          if (!step) await shot('start-' + cycle);
          if (b.task === 'puzzle' || b.task === 'basis') {
            if (b.lesson === 'recall') assert.equal(b.subject, old);
            if (b.lesson === 'warm' || b.lesson === 'test') assert.equal(b.subject, island);
            const k = decision(b, cycle);
            const result = await speak(k, k.startsWith('choice') ? Number(k.slice(-1)) - 1 : null);
            if (result.caption === 'island_back' || result.caption === 'island_repeat') hints++;
            continue;
          }
          if (b.task === 'reflect') {
            if (b.lesson === 'launch' && !changed) {
              for (const [index, k] of experiments[island].entries()) {
                await speak(k, index);
                await until({ task: 'reflect', experiment: index, turn: b.turn }, 7000);
              }
              await shot('lab-' + cycle);
              changed = true;
            }
            await speak('ready');
            continue;
          }
          if (b.task === 'dock') {
            await wait(400);
            await shot('dock-' + cycle);
            const logs = await ledger(),
              r = logs.at(-1);
            assert.equal(logs.length, cycle + 1);
            assert.equal(r.sequence, cycle);
            assert.equal(r.previous, old);
            assert.equal(r.unit, island);
            assert.equal(r.review, cycle >= 4);
            assert.deepEqual(r.seats, b.findings.seats);
            if (old >= 0) assert.ok(r.started - r.prior >= 86400000 && r.started <= r.at);
            for (let i = 0; i < size; i++) {
              const line = r.seats[i];
              if (cycle < 4) {
                assert.deepEqual(
                  line.slice(0, 6),
                  [1, -1, 0, 1, 1, 0],
                  'session ' + cycle + ' seat ' + i + ' first ' + line,
                );
              }
              if (old >= 0)
                assert.deepEqual(
                  line.slice(9),
                  [1, 1, 0],
                  'session ' + cycle + ' seat ' + i + ' review ' + line,
                );
              table.push(line);
            }
            if (cycle < 4) {
              assert.deepEqual(votes, [8, 8, 8, 8, 8]);
              assert.equal(new Set(witnesses).size, 2);
              assert.ok(changed);
            }
            prior.set(island, r.at);
            if (old >= 0) prior.set(old, r.at);
            await speak('port');
            await until({ room: false, page: 'title' });
            await page.waitForFunction(() =>
              window.captureTest.voices.every((v) =>
                v.target.stream.getTracks().every((t) => t.readyState !== 'live'),
              ),
            );
            assert.equal((await status()).open, 0);
            assert.equal(await page.evaluate(() => window.captureTest.calls), audio ? 1 : 0);
            await page.click('#showLog');
            await page.waitForSelector('#saveCsv:enabled');
            const [receipt] = await Promise.all([page.waitForEvent('download'), page.click('#saveCsv')]);
            await receipt.saveAs(out + '/session-' + cycle + '.csv');
            await shot('log-' + cycle);
            await page.click('#record button[value=close]');
            const line = {
              cycle,
              lang,
              course: lessonNames[island],
              review: old >= 0 ? lessonNames[old] : null,
              turns: report.rows.length - first,
              witnesses,
              votes,
              hints,
              table,
            };
            report.sessions.push(line);
            console.log(
              'Finished',
              cycle,
              lang,
              line.course,
              line.review,
              line.turns,
              'turns after',
              report.seconds,
            );
            done = true;
            break;
          }
          if (b.task === 'pick' || b.task === 'flag') {
            votes[b.turn]++;
            if (b.task === 'flag') {
              const pos = b.flags.findIndex(([w, k]) => b.wind === w && b.sky === k);
              assert.ok(pos >= 0);
              await speak(locations[pos], pos);
            } else if (b.phase === 'load') {
              await speak((b.turn + b.leg) % 2 === 0 ? 'box' : 'deck', (b.turn + b.leg) % 2);
            } else {
              assert.ok(['review', 'transfer'].includes(b.phase));
              await speak('choice' + (standard[b.route] + 1), standard[b.route]);
            }
          } else if (b.task === 'observe' || b.task === 'explain') {
            witnesses.push(b.turn);
            await speak((b.task === 'observe' ? prompts : reasons)[island]);
          } else if (b.task === 'continue' || b.task === 'revisit') await speak('continue');
          else throw Error(JSON.stringify(b));
        }
        assert.ok(done, 'did not finish ' + cycle);
        record();
      }
      assert.equal(new Set(report.sessions.slice(4).map((v) => v.review)).size, 4);
      assert.equal(errors.length, 0);
      assert.ok(messages.every((m) => m.status === 200));
      assert.equal(timeline.length, audio ? report.rows.length : 0);
      report.result = 'PASS';
      console.log(
        'PASS: four islands and four independent reviews, five seats, 160 votes,',
        report.rows.length,
        'turns;',
        audio ? 'synthetic voice' : 'text',
      );
    } catch (e) {
      await shot('error-' + cycle);
      report.problems.push(e.message);
      console.error('session', cycle, JSON.stringify(report.rows.slice(-4)));
      throw e;
    } finally {
      record();
    }
  },
  { dir: out, args: audio ? ['--light'] : ['--text', '--light'], quiet: true, bootTimeout: 90000 },
);
