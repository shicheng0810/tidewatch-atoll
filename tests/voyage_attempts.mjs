// Deliberately bad replies must fail the QA driver before any "Yes" or
// second vote can turn an incorrect move into a passing run.
import assert from 'node:assert/strict';
import { voyageTurn } from './voyage_turn.mjs';

const start = {
  room: true,
  ready: true,
  index: 11,
  step: 's3_2',
  scope: 'voyage',
  phase: 'load',
  task: 'freight',
  turn: 1,
  loads: [1, 2, 3],
  revision: 10,
};
const again = { ...start, revision: 11, caption: 'voice_crates_again' };
const check = { ...start, revision: 11, task: 'verify' };
const next = { ...start, revision: 12, task: 'next', feedback: true };
const packet = (op, value, turn = 1) => ({ op, value, turn });

async function run(responses, expectedClips) {
  const clips = [],
    messages = [];
  try {
    return await voyageTurn(start, 'twocrates', {
      messages,
      async say(clip) {
        const pair = responses[clips.length];
        clips.push(clip);
        assert.ok(pair, 'Unexpected repeated vote');
        const [reply, action] = pair;
        messages.push({ name: '/api/asr/en', status: 200, result: { text: action ? 'Two crates.' : '' } });
        if (action) messages.push({ name: '/api/ask', status: 200, result: { packet: action } });
        return reply;
      },
    });
  } finally {
    assert.deepEqual(clips, expectedClips);
  }
}

const original = ['twocrates'];
const withRetry = ['twocrates', 'choose_two'];
const accepted = [next, packet('choose', 1)];
const confirmed = [next, packet('verify', 1)];
assert.equal((await run([accepted], original)).retries, 0);
assert.equal((await run([[again], accepted], withRetry)).retries, 1);
assert.equal((await run([[check, packet('propose', 1)], confirmed], [...original, 'yes'])).checked, true);
await assert.rejects(run([[check, packet('propose', 2)]], original), /Wrong spoken move/);
await assert.rejects(run([[next, packet('choose', 2)]], original), /Wrong spoken move/);
await assert.rejects(run([[again], [next, packet('choose', 2)]], withRetry), /Wrong spoken move/);
await assert.rejects(run([[next, packet('choose', 1, 2)]], original), /Wrong seat/);
await assert.rejects(run([[again, packet('choose', 1)]], original), /did not advance/);
for (const change of [
  { turn: 2 },
  { loads: [0, 1] },
  { step: 's3_3' },
  { task: 'next' },
  { feedback: true },
  { row: 3 },
])
  await assert.rejects(run([[{ ...again, ...change }]], original), /Cannot repeat/);
console.log('PASS: same-seat restatement, verified quantity, rejected wrong and repeated moves.');
