// Only the QA driver knows the intended move. The game receives spoken PCM.
// A failed hearing can be restated. Never try a different choice to get past it.
import assert from 'node:assert/strict';

const alternatives = {
  choose_two: ['load_two', 'twocrates'],
  twocrates: ['choose_two', 'load_two'],
  hold: ['choose_none', 'hold_none'],
  skip: ['let_go'],
  continue_story: ['continue'],
  finish: ['port'],
};

function intent(s, key) {
  if (s.task === 'explain') return ['evidence', { because: 0, small: 3, transfer_why: 4 }[key]];
  if (s.task === 'verify') return ['verify', 1];
  if (['next', 'revisit', 'home', 'lock'].includes(s.task)) return ['advance', 0];
  if (s.task === 'choice') return ['choose', key === 'cover' ? 1 : Number(key.slice(-1)) - 1];
  if (s.task === 'tally')
    return ['choose', { zero_days: 0, one_day: 1, two_days: 2, three_days: 3, ten: 10, seven: 7 }[key]];
  if (s.task === 'collect') return ['choose', { take: 1, skip: 0 }[key]];
  if (s.task === 'freight') return ['choose', s.loads.indexOf({ twocrates: 2, choose_two: 2, hold: 0 }[key])];
  if (s.task === 'lane') return ['choose', ['top', 'middle', 'bottom'].indexOf(key)];
  if (s.task === 'leap') return ['choose', 1];
  assert.fail('Unknown voyage task ' + s.task);
}

export function sameQuestion(before, after) {
  assert.ok(after.room && after.ready, 'Retry without an active room');
  for (const k of [
    'scope',
    'phase',
    'index',
    'step',
    'task',
    'turn',
    'row',
    'feedback',
    'loads',
    'stage',
    'proposal',
    'resumed',
  ])
    assert.deepEqual(after[k], before[k], 'Cannot repeat after a change of ' + k);
}

export async function voyageTurn(s, key, { say, messages, onAttempt, onRetry }) {
  let retries = 0;
  async function speak(question, original) {
    const [op, value] = intent(question, original);
    assert.ok(Number.isInteger(value) && value >= 0, 'Unknown intended choice ' + original);
    for (let i = 0; i <= 2; i++) {
      const clip = i ? (alternatives[original]?.[i - 1] ?? original) : original;
      const n = messages.length;
      const now = await say(clip, { language: 'en', timeout: 45000, advance: 'decision' });
      const calls = messages.slice(n);
      const posts = calls.filter((m) => m.name === '/api/ask');
      const audio = calls.filter((m) => m.name === '/api/asr/en');
      const action = posts[0]?.result?.packet;
      onAttempt?.(question, clip, now, i, action);
      assert.equal(audio.length, 1, 'Expected a single audio submission');
      assert.ok(posts.length <= 1, 'More than one interpretation of a single utterance');
      assert.ok(
        calls.every((x) => x.status === 200),
        'Speech service failure',
      );
      if (action?.op === op || (op === 'choose' && action?.op === 'propose')) {
        assert.equal(action.turn, question.turn, 'Wrong seat');
        assert.equal(action.value, value, 'Wrong spoken move ' + JSON.stringify({ original, clip, action }));
        assert.equal(now.task === 'verify', action.op === 'propose', 'Missing or unexpected read-back');
        // The game can reveal the animated hundred-day audit before leaving it.
        if (!(question.step === 'audit' && question.task === 'next'))
          assert.ok(
            !now.room || ['index', 'task', 'row', 'turn', 'feedback'].some((k) => now[k] !== question[k]),
            'Accepted move did not advance',
          );
        return now;
      }
      const unheard = audio[0].result?.silence || audio[0].result?.text === '';
      const repair = action?.op === 'repair' || action?.action === 'refocus';
      assert.ok(
        (unheard && !posts.length) || repair,
        'Unexpected response to ' + clip + ': ' + JSON.stringify(calls),
      );
      sameQuestion(question, now);
      if (
        question.task === 'freight' &&
        now.revision !== question.revision &&
        (!action || (action.op === 'repair' && action.value === 1))
      )
        assert.equal(now.caption, 'voice_crates_again');
      if (i === 2) assert.fail('Unresolved spoken move ' + original);
      retries++;
      onRetry?.(original, now.caption);
      question = now;
    }
  }
  let now = await speak(s, key);
  const checked = now.task === 'verify';
  if (checked) {
    assert.equal(now.turn, s.turn);
    assert.equal(now.index, s.index);
    now = await speak(now, 'yes');
  }
  return { now, checked, retries };
}
