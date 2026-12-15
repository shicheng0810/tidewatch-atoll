// Exercise spoken help on the same real task, then verify what came out of the speakers.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { studio } from './studio.mjs';
import { captureGame } from './game_audio.mjs';

const rate = Number(process.env.QA_MIX_RATE || 0);
assert.ok([0, 44100, 48000, 96000].includes(rate));
const out =
  'build/qa/listening-pace' + (process.env.CLASSROOM_APP ? '-release' : '') + (rate ? '-' + rate : '');
const cuts = [];
let time;
async function capture(page, context) {
  if (rate) {
    // Exercise a different Web Audio mix rate in this page only. Explicit
    // rates (including the 16 kHz test input) still take precedence.
    await page.addInitScript((hz) => {
      window.AudioContext = class extends AudioContext {
        constructor(options = {}) {
          super({ sampleRate: hz, ...options });
        }
      };
    }, rate);
  }
  return captureGame(
    page,
    context,
    out,
    cuts,
    (clock) => {
      time = clock;
    },
    { fromTitle: true },
  );
}
const story = [
  ['again', 'repeat', 'claim'],
  ['slow_repeat', 'slow_repeat', 'claim'],
  ['again', 'repeat', 'claim'],
  ['meaning', 'word_evidence', 'word_evidence'],
  ['slow_word', 'slow_repeat', 'word_evidence'],
  ['another', 'example_evidence', 'example_evidence'],
];
await studio(
  async ({ page, until, status, say, wait, shot, messages }) => {
    await page.selectOption('#course', 'begin');
    await page.waitForFunction(() => !document.querySelector('#join').disabled);
    await page.evaluate(() => window.movie.record());
    await page.click('#join');
    const initial = await until({
      room: true,
      active: true,
      task: 'pick',
      phase: 'claim',
      ready: true,
      speaking: false,
    });
    for (const [input, action, caption] of story) {
      const start = messages.length;
      const a = await say(input);
      const started = await time();
      const inputStarted = await page.evaluate(() => window.movie.lastInput);
      const packet = messages.slice(start).find((m) => m.name === '/api/ask')?.result?.packet;
      assert.equal(packet?.action, action, input);
      assert.equal(a.caption, caption);
      assert.equal(a.turn, initial.turn);
      assert.equal(a.phase, 'claim');
      assert.equal(a.task, 'pick');
      assert.equal(a.speaking, true);
      assert.notEqual((await status()).gate, 1);
      if (input === 'slow_repeat') await shot('slow-repeat');
      await until({ speaking: false, ready: true });
      const ended = await time();
      await page.waitForFunction(() => window.TidewatchRadio.light === 1);
      const opened = await time();
      const second = caption !== 'claim' ? ['claim'] : [];
      cuts.push({
        input,
        inputStarted,
        started,
        ended,
        opened,
        take: action === 'slow_repeat' ? 'slow' : 'radio',
        lines: [caption, ...second],
      });
      await wait(240);
    }
    assert.equal((await status()).open, 1);
    await page.click('#stop');
    await wait(250);
    assert.equal((await status()).open, 0);
  },
  { dir: out, args: process.env.CLASSROOM_APP ? [] : ['--light'], capture },
);

// Use the decoded Ogg masters, not the captions or the presumed playback rate.
// A normalized waveform match also checks the queued question after a word.
const hz = 3000;
function mono(file) {
  const buf = execFileSync(
    'ffmpeg',
    ['-v', 'error', '-i', file, '-vn', '-ac', '1', '-ar', String(hz), '-f', 'f32le', '-'],
    { maxBuffer: 8000000 },
  );
  return new Float32Array(buf.buffer, buf.byteOffset, buf.byteLength / 4);
}
const recording = mono(out + '/sound-0.webm');
const { buses } = JSON.parse(readFileSync(out + '/timing.json'));
function locate(sample, at) {
  let best = 0,
    offset = -1;
  const mid = Math.round(at * hz);
  const range = hz;
  // Search cheaply, then evaluate the entire take at the best match.
  function similarity(start, stride) {
    let xy = 0,
      xx = 0,
      yy = 0;
    for (let j = 0; j < sample.length; j += stride) {
      const x = recording[start + j],
        y = sample[j];
      xy += x * y;
      xx += x * x;
      yy += y * y;
    }
    return xy / Math.sqrt(xx * yy || 1);
  }
  for (let i = Math.max(0, mid - range); i <= Math.min(recording.length - sample.length, mid + range); i++) {
    const c = similarity(i, 9);
    if (c > best) {
      offset = i;
      best = c;
    }
  }
  assert.ok(offset >= 0);
  return { position: offset / hz, match: similarity(offset, 1) };
}
// A state change is not necessarily audible. Estimate the speech gap using
// the synthetic track's scheduled start and matching the teacher recording
// against Godot's actual mix. Ignore quiet padding on both audio files.
// No system or classroom microphone is involved. Use the same page clock
// throughout and report drift, since Opus and Web Audio buffer in blocks.
function activeSpan(samples) {
  const block = hz / 100;
  let first = -1,
    last = -1;
  for (let i = 0; i < samples.length; i += block) {
    let power = 0;
    for (let j = i; j < Math.min(samples.length, i + block); j++) power += samples[j] ** 2;
    if (power / block < 1e-4) continue; // Ten ms at -40 dBFS.
    if (first < 0) first = i;
    last = i + block;
  }
  assert.ok(first >= 0 && last > first, 'Expected a voiced segment');
  return [first / hz, last / hz];
}
const bus = buses[0];
if (rate) assert.equal(bus.rate, rate);
console.log('Web Audio mix rate in Hz', bus.rate);
const driftMs = Math.round(bus.end - bus.start - bus.seconds * 1000);
const audioLengthDeltaMs = Math.round((recording.length / hz - bus.seconds) * 1000);
assert.ok(
  Math.abs(driftMs) <= 150 && Math.abs(audioLengthDeltaMs) <= 150,
  JSON.stringify({ driftMs, audioLengthDeltaMs }),
);
assert.equal(bus.inputDriftMs.length, story.length);
assert.ok(
  bus.inputDriftMs.every((delta) => Math.abs(delta) <= 150),
  JSON.stringify(bus.inputDriftMs),
);
const gaps = [];
const lengths = [];
for (const cut of cuts) {
  let at = (cut.started - buses[0].start) / 1000;
  let total = 0;
  const student = mono('build/qa/speech/en-' + cut.input + '.wav');
  const studentEnd = cut.inputStarted + activeSpan(student)[1] * 1000;
  let voiceStart, voiceEnd;
  const waveformMatches = [];
  for (const name of cut.lines) {
    const path = 'game/audio/' + cut.take + '/' + name + '.ogg';
    const sample = mono(path);
    const { match, position } = locate(sample, at);
    console.log(cut.input, name, cut.take, position.toFixed(2), match.toFixed(3));
    assert.ok(match > 0.68, 'Missing or altered audio: ' + path);
    const [first, last] = activeSpan(sample);
    waveformMatches.push(Number(match.toFixed(3)));
    voiceStart ??= bus.start + (position + first) * 1000;
    voiceEnd = bus.start + (position + last) * 1000;
    at = position + sample.length / hz;
    total += sample.length / hz;
  }
  const elapsed = (cut.ended - cut.started) / 1000;
  assert.ok(Math.abs(total - elapsed) < 0.65, JSON.stringify({ elapsed, total, cut }));
  const gapMs = Math.round(voiceStart - studentEnd);
  const afterVoiceMs = Math.round(cut.opened - voiceEnd);
  assert.ok(gapMs > 0 && afterVoiceMs >= -150, JSON.stringify({ cut, gapMs, afterVoiceMs }));
  gaps.push({ input: cut.input, gapMs, afterVoiceMs, waveformMatches });
  lengths.push(elapsed);
}
for (const i of [1, 4]) assert.ok(lengths[i] > lengths[i - 1] * 1.13);
assert.ok(Math.abs(lengths[2] - lengths[0]) < 0.34);
const stats = {
  mixRate: bus.rate,
  loadDriftMs: bus.loadDriftMs,
  inputDriftMs: bus.inputDriftMs,
  driftMs,
  audioLengthDeltaMs,
  gaps,
};
writeFileSync(out + '/speech-gaps.json', JSON.stringify(stats, null, 2) + '\n');
console.log(
  'Time to audible reply in ms',
  gaps.map((g) => g.gapMs),
  'drift',
  driftMs,
);
console.log('PASS: same English turn, separate slow voice, follow-up and normal-speed recovery', lengths);
