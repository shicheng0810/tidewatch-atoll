// Release specification for the shared-microphone story. Check each seat
// against every expected decision ID, not an estimate of the number of turns.
// Matches game/content/route.gd voyage() (the audit and story beats are shared).
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const jobs = new Set();
const choices = ['boast', 'read', 'miss', 'bet100', 'sample', 'refit', 'lock1', 'lock2', 'lock3', 'transfer'];
for (const step of choices) jobs.add('choice/' + step);
for (const step of ['match', 'storms']) jobs.add('tally/' + step);
for (const [season, days] of Object.entries({ s3: 6, s5: 2, g4: 12 })) {
  for (let day = 0; day < days; day++) jobs.add('freight/' + season + '_' + day);
}
for (const [step, total] of Object.entries({ rescue: 7, signal: 8, frost_net: 8, breakers: 7 })) {
  for (let n = 0; n < total; n++) jobs.add('collect/' + step + '/' + n);
}
export const perSeat = jobs.size;
export function verifyAgenda(rows, seats) {
  const remaining = Array.from({ length: seats }, () => new Set(jobs));
  for (const turn of rows) {
    if (['next', 'revisit', 'explain', 'home'].includes(turn.task)) continue;
    const key = turn.task + '/' + turn.step + (turn.task === 'collect' ? '/' + turn.row : '');
    assert.ok(remaining[turn.turn]?.delete(key), 'Unscheduled or repeated decision ' + turn.turn + ' ' + key);
  }
  remaining.forEach((r, i) => assert.deepEqual([...r], [], 'Missing decisions for seat ' + (i + 1)));
  const events = (task) => rows.filter((r) => r.task === task).map((r) => r.step);
  assert.deepEqual(events('explain'), ['miss', 'sample', 'transfer']);
  assert.deepEqual(events('revisit'), events('explain'));
  assert.deepEqual(events('home'), ['finish']);
  // In main.gd the 100-day audit can finish by itself. Speaking before the
  // animation ends first reveals the count. The following turn leaves it.
  const audit = rows.filter((r) => r.step === 'audit' && r.task === 'next');
  assert.ok(audit.length === 1 || audit.length === 2);
  assert.equal(audit.at(-1).next, 'choice');
  if (audit.length === 2) assert.equal(audit[0].next, 'next');
  const shared = [
    'boast',
    'mission',
    'rescue',
    'rescue',
    'marrow',
    'match',
    'storms',
    'read',
    'signal',
    'signal',
    'oil',
    's3_0',
    's3_1',
    's3_2',
    'miss',
    's3_3',
    's3_4',
    's3_5',
    ...audit.map(() => 'audit'),
    'sample',
    'frost',
    's5_0',
    's5_1',
    'frost_net',
    'frost_net',
    'refit',
    'front',
    'g4_0',
    'g4_1',
    'g4_2',
    'g4_3',
    'g4_4',
    'g4_5',
    'breakers',
    'breakers',
    'g4_6',
    'g4_7',
    'g4_8',
    'g4_9',
    'g4_10',
    'g4_11',
    'home',
    'lock1',
    'lock2',
    'lock3',
    'transfer',
  ];
  assert.deepEqual(events('next'), shared);
  assert.deepEqual(
    [...new Set(rows.map((r) => r.index))],
    Array.from({ length: 44 }, (_, i) => i),
  );
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const data = JSON.parse(readFileSync(process.argv[2]));
  verifyAgenda(data.rows, data.bySeat.length);
  const votes = data.rows.filter((r) => ['choice', 'tally', 'freight', 'collect'].includes(r.task));
  const other = data.rows.filter((r) => !votes.includes(r));
  assert.equal(votes.length, perSeat * data.bySeat.length);
  assert.equal(other.length, 52 + other.filter((r) => r.step === 'audit').length);
  for (const step of ['audit', 'lock1'])
    assert.throws(() =>
      verifyAgenda(
        data.rows.filter((r) => r.step !== step || r.task !== 'next'),
        data.bySeat.length,
      ),
    );
  assert.throws(() => verifyAgenda(data.rows.slice(1), data.bySeat.length));
  assert.throws(() => verifyAgenda([data.rows[0], ...data.rows], data.bySeat.length));
  const swapped = data.rows.map((x, i) => (i === 0 ? { ...x, turn: 1 } : x));
  assert.throws(() => verifyAgenda(swapped, data.bySeat.length));
  console.log(
    'PASS: decision ledger only.',
    perSeat,
    'unique decisions per seat,',
    votes.length,
    'votes,',
    other.length,
    'shared turns. Original trial status',
    data.result,
  );
}
