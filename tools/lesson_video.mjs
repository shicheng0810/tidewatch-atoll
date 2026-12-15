/* Compose subtitles alongside, never on top of, the original playable frame.
 * Source: tests/lesson_demo.mjs. Only scripted fixture names become captions.
 * Use the game bus and the very same synthetic player clips sent to its virtual mic.
 */
import { createHash } from 'node:crypto';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { chromium } from 'playwright';

const version = JSON.parse(readFileSync('package.json')).version;
const out = resolve('build/classroom/' + version);
const base = resolve('build/lesson-camera');
const folder = base + '/cards';
mkdirSync(out, { recursive: true });
mkdirSync(folder, { recursive: true });
const { cuts, buses } = JSON.parse(readFileSync(base + '/timing.json'));
assert.equal(buses.length, 1);
const map = new Map(cuts.map((s) => [s.id, s]));
const point = (id) => {
  assert.ok(map.has(id), id);
  return map.get(id).at / 1000;
};
const heard = (key) => map.get('see-' + key)?.input;
const finalCue = (key) => map.get('see-yes-' + key) || map.get('see-' + key);
const a = finalCue('ten_again').trial;
const b = finalCue('hundred').trial;
assert.equal(a[1], 10);
assert.equal(b[1], 100);
assert.equal(b[4], a[1]);
assert.equal(b[3], a[0]);
assert.equal(finalCue('ice').cue, 'queued_ice');
const takes = JSON.parse(readFileSync(base + '/learner/takes.json'));
const samples = (key) => base + '/learner/en-' + key + '.wav';
const quotes = {};
for (const [key, item] of Object.entries(takes)) {
  assert.match(key, /^[a-z0-9_]+$/);
  assert.equal(
    createHash('sha256')
      .update(readFileSync(samples(key)))
      .digest('hex'),
    item.sha256,
  );
  quotes[key] = item.words;
}
const spoken = cuts.filter((s) => s.id.startsWith('say-'));
for (const [i, s] of spoken.entries()) {
  assert.ok(s.input in quotes && heard(s.id.slice(4)) === s.input, s.id);
  assert.ok(s.at + takes[s.input].seconds * 1000 < (spoken[i + 1] || map.get('end')).at);
}
const chapters = [
  ['Welcome', 'Read the forecast'],
  ['Prediction', 'Will it always glow?'],
  ['Lab', 'Ten nights or a hundred?'],
  ['Sailing', 'Choose a new route'],
  ['Compare', 'Same clues, different weather'],
  ['Ice route', 'Where is the evidence?'],
  ['New puzzle', 'Does the reason fit?'],
  ['Review', 'Ask again tomorrow'],
];
const cards = [];
function section(id, chapter, copy, voice = '') {
  const next = { id, start: point(id), chapter, copy, voice };
  if (cards.length) assert.ok(next.start > cards.at(-1).start, id);
  cards.push(next);
}
function student(id, chapter, copy) {
  const key = heard(id);
  assert.ok(quotes[key], id + ' / ' + key);
  section('say-' + id, chapter, copy, quotes[key]);
}
function done(id, chapter, copy) {
  section(finalCue(id).id, chapter, copy);
}
section('front', 0, 'An adult sets up the crew and microphone. After that, the player can sail by voice.');
section('arrival', 0, 'The beacon has a 30% chance of glowing. How often might it light up in ten nights?');
student('trivia', 1, 'Pixel brings the player back to the beacon. The same player keeps the turn.');
student('first', 1, 'The first guess is ten out of ten. Pixel saves that guess before the experiment.');
student('ten_again', 2, 'The player gets another ten nights under the same forecast.');
done(
  'ten_again',
  2,
  'The beacon lit up on ' + a[0] + ' of 10 nights. Would we get the same share in a longer trial?',
);
student('hundred', 2, 'Watch what happens when the player changes the number of nights by voice.');
done(
  'hundred',
  2,
  'This time it lit up on ' + b[0] + ' of 100 nights. Compare the two shares. What about the next night?',
);
student('launch', 3, 'Time to load the boat. How much cargo should the player risk in a storm?');
student('ice', 3, 'Pixel saves the ice route for trip three so the first two trips stay comparable.');
student('load-0', 3, 'One lantern travels safely inside a box, even in a storm.');
student('sail-0', 3, 'The player reads the wind and sky, then steers by naming a buoy.');
section(
  'receipt-0',
  4,
  'A storm on the first trip. What will happen if the wind and sky look the same again?',
);
student('load-1', 4, 'More will fit on deck, but a storm could wash some away.');
student('sail-1', 4, 'The buoys have moved. The player must read both clues again.');
section('receipt-1', 4, 'Compare the weather and cargo at both landings. What changed?');
student('changed', 4, 'A storm was more likely. How could the second trip still have clear skies?');
student('because', 4, 'The player cites the log. In a crew, a second player explains the observation.');
student('next', 5, 'Take the idea from those two trips into unfamiliar weather.');
student('review', 5, 'The log shows more storms than clear days. Which weather is more likely?');
student('transfer', 5, 'There are no icy winds in the old log. A new record would help.');
student('load-2', 5, 'The player protects the cargo while collecting a new example.');
student('sail-2', 5, 'The ice route the player asked for is now live.');
section('receipt-2', 5, 'Is just one trip enough to predict the next one?');
section('see-continue-2', 6, 'A fresh puzzle tests the same idea. The player must choose and explain.');
student('answer', 6, 'The number is right. Pixel asks what could happen on the next night.');
student('always', 6, 'Listen for “definitely.” Does a high chance mean the result is certain?');
section(
  'see-always',
  6,
  'Pixel asks the player to look again. The log keeps the original choice and reason.',
);
student('practice', 6, 'A new creature and a different chance give the player another try.');
student('tryagain', 6, 'Now explain the choice. Could the creature stay dark?');
student('chance', 7, 'This time the player allows for both outcomes. The retry has its own record.');
student('port', 7, 'Returning to port turns off the microphone. The teacher can check each seat.');
section(
  'records',
  7,
  'The first choice was right. The reason needed help. Tomorrow, try a new example without the screen.',
);
const first = cards[0].start;
const end = point('end');
const length = end - first;
assert.ok(length > 100 && length < 700);
const shortFile = out + '/Tidewatch-lesson-preview.mp4',
  fullFile = out + '/Tidewatch-lesson.mp4';

const css = `
html,body{margin:0;background:#061d31;color:#fffcf1;font-family:system-ui,sans-serif}
body{width:1920px;height:1080px;position:relative;overflow:hidden;background:radial-gradient(ellipse 590px 1020px at 94% 35%,#123c51,#081f36 82%);}
header,footer{position:absolute;left:26px;width:1532px;display:flex;align-items:center;justify-content:space-between;height:60px;letter-spacing:1px}
footer{bottom:0;color:#b8d5df;font-size:23px}header{top:0;font-size:24px;font-weight:600}
header strong{font:700 25px 'Avenir Next',sans-serif;letter-spacing:5px;color:#69e9d6}
header em{font-style:normal;color:#ffd26e;font-size:22px}
aside{position:absolute;left:1598px;top:68px;right:38px;height:932px;display:flex;flex-direction:column}
#coast{width:268px;height:144px;margin-bottom:18px}#name{letter-spacing:6px;font:700 19px 'Avenir Next',sans-serif;color:#7ce8d9}
h1{font-size:40px;line-height:1.15;font-weight:800;margin:7px 0 0}
.season{margin:10px 0 30px;font-size:22px;color:#c0dee2}
#rule{display:flex;gap:8px;margin:0 0 32px}
#rule i{width:29px;height:7px;border-radius:9px;flex:1;background:#385c6b}
#rule i.before{background:#68e6ce}#rule i.on{background:#ffda72}
#tag{font-size:22px;color:#7ce8d9;font-weight:600;letter-spacing:3px}
h2{font-weight:700;font-size:32px;line-height:1.17;letter-spacing:-.4px;margin:12px 0 22px;text-wrap:balance}
p{font-size:23px;color:#dbecef;line-height:1.44;margin:0}
#student{margin-top:auto;background:#fdf2d0;color:#122f45;padding:21px 19px 22px;border-radius:24px;line-height:1.47;position:relative;font-size:23px;font-weight:680}
#student:after{content:"";position:absolute;width:0;height:0;border-top:21px solid #fdf2d0;border-left:22px solid transparent;left:26px;bottom:-16px}
#student b{display:block;font-size:20px;font-weight:600;color:#12636c;margin-bottom:5px;letter-spacing:2px}
#quiet{margin-top:auto;display:flex;gap:14px;align-items:center;font-size:21px;line-height:1.6;color:#a1d6dc}
#quiet span{background:#77e7cb;height:12px;width:12px;border-radius:50%;box-shadow:0 0 0 6px #225159;margin-left:7px}
*[hidden]{display:none!important}
`;
const lighthouse = `<svg id="coast" viewBox="0 0 286 152" xmlns="http://www.w3.org/2000/svg">
<defs><linearGradient id="beam"><stop stop-color="#ffd971" stop-opacity=".015"/><stop offset="1" stop-color="#ffd971" stop-opacity=".6"/></linearGradient></defs>
<path d="M0 31L203 56V68L0 96Z" fill="url(#beam)"/>
<g fill="#ffcf64"><path d="M44 4l4 12 11 3-11 4-4 13-4-13-11-4 11-3zM131 20l3 7 7 3-7 3-3 9-2-9-8-3 8-3z"/><circle cx="94" cy="9" r="2.4"/><circle cx="78" cy="35" r="3"/></g>
<circle cx="217" cy="61" r="42" fill="#fcd073" opacity=".08"/><circle cx="217" cy="61" r="27" fill="#fcd073" opacity=".18"/>
<path d="M190 118L202 69H232L244 118Z" fill="#fff6db"/>
<path d="M199 81L236 93 239 106 196 92Z" fill="#f97662"/>
<path d="M197 71H237M217 24V38M194 51H240" stroke="#071e34" stroke-width="7" stroke-linecap="round"/>
<path d="M197 51L217 33 237 51Z" fill="#f67760"/><path d="M203 55H231V68H203Z" fill="#ffd768"/>
<path d="M13 126q44-26 87-7t83 0 85-2l6 10q-39-15-83 5t-93 1-83 3Z" fill="#63dfce"/>
<path d="M60 146q36-16 77-2t95-2" fill="none" stroke="#39749a" stroke-width="5" stroke-linecap="round"/>
</svg>`;
const browser = await chromium.launch({ headless: true });
try {
  const tab = await browser.newPage({ viewport: { width: 1920, height: 1080 }, deviceScaleFactor: 1 });
  await tab.setContent(
    '<!doctype html><html lang="en"><meta charset="UTF-8"><meta http-equiv="Content-Security-Policy" content="default-src \'none\';style-src \'unsafe-inline\'"><style>' +
      css +
      '</style><body><header><strong>TIDEWATCH ATOLL</strong>Episode 3  /  Learning from examples<em>One player  ·  Voice control</em></header><footer><span>Recorded gameplay   ·   Both voices are synthetic   ·   No student recordings</span><span>Offline   ' +
      version +
      '</span></footer><aside>' +
      lighthouse +
      '<div id="name">ISLAND 02</div><h1>Twin Beacons</h1><div class="season">Can a forecast miss?</div><div id="rule">' +
      chapters.map(() => '<i></i>').join('') +
      '</div><div id="tag"></div><h2></h2><p></p><div id="student"><b>PLAYER</b><span></span></div><div id="quiet"><span></span>Listen to Pixel</div></aside></body></html>',
  );
  const script = ['ffconcat version 1.0'];
  let name = '',
    prior = 0;
  for (const [i, entry] of cards.entries()) {
    const gap = await tab.evaluate(
      ({ chapter, copy, voice, tag, title }) => {
        const el = (s) => document.querySelector(s);
        el('#tag').textContent = String(chapter + 1).padStart(2, '0') + '  ·  ' + tag;
        el('h2').textContent = title;
        document
          .querySelectorAll('#rule i')
          .forEach((e, j) => (e.className = j < chapter ? 'before' : j === chapter ? 'on' : ''));
        el('p').textContent = copy;
        el('#student').hidden = !voice;
        el('#quiet').hidden = !!voice;
        el('#student span').textContent = voice;
        const box = el(voice ? '#student' : '#quiet');
        return Math.min(
          box.getBoundingClientRect().y - el('p').getBoundingClientRect().bottom,
          1015 - box.getBoundingClientRect().bottom,
        );
      },
      { ...entry, tag: chapters[entry.chapter][0], title: chapters[entry.chapter][1] },
    );
    assert.ok(gap >= 8, entry.id + ' spacing ' + gap);
    name = 'c' + String(i).padStart(3, '0') + '.png';
    const finish = Math.round(((cards[i + 1]?.start || end) - first) * 25);
    script.push("file '" + name + "'", 'duration ' + ((finish - prior) / 25).toFixed(2));
    prior = finish;
    await tab.screenshot({ path: folder + '/' + name });
  }
  script.push("file '" + name + "'");
  writeFileSync(folder + '/frames.txt', script.join('\n') + '\n');
} finally {
  await browser.close();
}
if (process.argv.includes('--cards-only')) process.exit(0);
const ffmpeg = (...args) =>
  execFileSync('ffmpeg', ['-hide_banner', '-loglevel', 'error', '-nostdin', '-y', ...args.map(String)], {
    stdio: 'inherit',
  });
const video = [
  '-c:v',
  'libx264',
  '-threads',
  '4',
  '-preset',
  'veryfast',
  '-crf',
  '17',
  '-g',
  50,
  '-pix_fmt',
  'yuv420p',
  '-c:a',
  'aac',
  '-b:a',
  '176k',
  '-ar',
  48000,
  '-movflags',
  '+faststart',
];
const fade = (duration) => 'afade=t=in:d=0.06,afade=t=out:st=' + (duration - 0.1).toFixed(3) + ':d=0.09';
const seconds = (t) => t.toFixed(3);
function verify(filename, target) {
  const output = JSON.parse(
    execFileSync('ffprobe', [
      '-loglevel',
      'error',
      '-show_entries',
      'stream=codec_name,width,height,channels,duration',
      '-of',
      'json',
      filename,
    ]),
  );
  assert.ok([2, 3].includes(output.streams.length));
  for (const extra of output.streams.slice(2)) assert.equal(extra.codec_name, 'mov_text');
  const [v, a] = output.streams;
  assert.deepEqual(
    [v.codec_name, v.width, v.height, a.codec_name, a.channels],
    ['h264', 1920, 1080, 'aac', 2],
  );
  for (const stream of [v, a])
    assert.ok(
      Math.abs(+stream.duration - target) < 0.25,
      filename + ' expected ' + target + ' saw ' + stream.duration,
    );
  console.log('Checked', filename, v.duration, a.duration);
}
if (!process.argv.includes('--preview-only')) {
  // Chromium video recording starts with the first compositor frame. The bus
  // may be suspended at startup. Align the end of the running audio clock
  // with the final wallclock timestamp so Pixel stays in sync with the UI.
  const videoOffset = Number(process.env.VIDEO_START_SECONDS || 0.15);
  const busOffset = buses[0].end / 1000 - buses[0].seconds;
  assert.ok(Math.abs(busOffset - buses[0].start / 1000) < 1 && busOffset < first);
  assert.ok(buses[0].end / 1000 >= end - 0.1);
  ffmpeg(
    '-threads',
    2,
    '-ss',
    seconds(first - videoOffset),
    '-t',
    seconds(length),
    '-i',
    base + '/source.webm',
    '-ss',
    seconds(first - busOffset),
    '-t',
    seconds(length),
    '-i',
    base + '/sound-0.webm',
    '-f',
    'concat',
    '-safe',
    0,
    '-i',
    folder + '/frames.txt',
    ...spoken.flatMap(({ input }) => ['-i', samples(input)]),
    '-filter_complex',
    [
      '[2:v]fps=25,format=yuv420p[mat];[mat][0:v]overlay=24:60:shortest=1,format=yuv420p[v]',
      '[1:a]aformat=sample_rates=48000:channel_layouts=stereo,apad=pad_dur=0.12[game]',
      ...spoken.map(
        ({ at }, i) =>
          '[' +
          (i + 3) +
          ':a]aresample=48000,pan=stereo|c0=c0|c1=c0,adelay=' +
          (at - map.get('front').at) +
          ':all=1[voice' +
          i +
          ']',
      ),
      '[game]' +
        spoken.map((_, i) => '[voice' + i + ']').join('') +
        'amix=inputs=' +
        (spoken.length + 1) +
        ':normalize=0:duration=first,alimiter=limit=0.92:level=0:latency=1,' +
        fade(length) +
        '[a]',
    ].join(';'),
    '-map',
    '[v]',
    '-map',
    '[a]',
    ...video,
    '-t',
    seconds(length),
    fullFile,
  );
}
verify(fullFile, length);
const excerpts = [
  ['front', 'say-first', 'An unexpected question'],
  ['say-ten_again', 'say-launch', 'Ten nights, then a hundred'],
  ['say-ice', 'say-load-0', 'Ask for ice'],
  ['say-sail-0', 'say-continue-0', 'Steer by voice'],
  ['say-changed', 'say-next', 'Compare two trips'],
  ['say-sail-2', 'say-continue-2', 'Reach the ice'],
  ['say-answer', 'say-practice', 'A correct choice needs a reason'],
  ['say-chance', 'say-port', 'Explain the retry'],
  ['records', 'end', 'Read the report', -0.35],
];
const navigation = {
  full: {
    duration: length,
    chapters: chapters.map(([_, label], i) => [
      +(cards.find((c) => c.chapter === i).start - first).toFixed(3),
      label,
    ]),
    spans: [[0, length]],
  },
  preview: { chapters: [], spans: [] },
};
const inputs = [],
  filters = [],
  labels = [];
let total = 0;
for (const [i, [start, stop, title, extra = 0]] of excerpts.entries()) {
  const from = Math.round((point(start) - first) * 25) / 25;
  const until = Math.round((point(stop) - first + extra) * 25) / 25;
  const count = until - from;
  assert.ok(count > 2 && from >= 0 && until < length);
  inputs.push('-threads', 1, '-ss', seconds(from), '-t', seconds(count), '-i', fullFile);
  filters.push(
    '[' + i + ':v]setpts=PTS-STARTPTS[v' + i + ']',
    '[' + i + ':a]asetpts=PTS-STARTPTS,' + fade(count) + '[a' + i + ']',
  );
  labels.push('[v' + i + '][a' + i + ']');
  navigation.preview.chapters.push([+total.toFixed(3), title]);
  navigation.preview.spans.push([from, until]);
  total += count;
}
filters.push(labels.join('') + 'concat=n=' + excerpts.length + ':v=1:a=1[v][a]');
ffmpeg(
  ...inputs,
  '-filter_complex_threads',
  2,
  '-filter_complex',
  filters.join(';'),
  '-map',
  '[v]',
  '-map',
  '[a]',
  ...video,
  shortFile,
);
verify(shortFile, total);
navigation.preview.duration = +total.toFixed(3);
writeFileSync(base + '/chapters.json', JSON.stringify(navigation, null, 2) + '\n');
