// Exercise microphone lifecycle races without loading the game or an ASR model.
// Playwright serves the page and API. An isolated loopback serves the audio thread. Oscillator bursts stand in for captured speech.
import { createServer } from 'node:http';
import { chromium } from 'playwright';
import { strict as assert } from 'node:assert';
import { readFileSync, mkdirSync } from 'node:fs';
const read = (name) => readFileSync('radio/' + name, 'utf8');
const out = 'build/qa/mic-state';
mkdirSync(out, { recursive: true });
const html =
  '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><style>body { margin:0 }' +
  read('studio.css') +
  '</style></head><body><canvas tabindex="0" width="1600" height="900" id="canvas"></canvas>' +
  read('studio.html') +
  ['logbook.js', 'mic_check.js', 'studio.js'].map((f) => '<script>' + read(f) + '</script>').join('') +
  '</body></html>';
// Chromium's worklet module loader can fetch outside page-level routes.
const audioHost = createServer((request, response) => {
  if (request.url !== '/ear.js') {
    response.writeHead(404);
    response.end();
    return;
  }
  response.writeHead(200, { 'Content-Type': 'application/javascript' });
  response.end(read('ear.js'));
});
await new Promise((done) => audioHost.listen(0, '127.0.0.1', done));
const base = 'http://127.0.0.1:' + audioHost.address().port + '/';
const local = {
  voice: 'off',
  meaning: 'off',
  asr: { en: 'ready' },
  cloud: false,
  realtime: null,
};
let settings = local,
  release,
  delayed = false,
  lamp = 'different';
const unexpected = [],
  calls = [];
const browser = await chromium.launch({
  headless: true,
  args: ['--disable-gpu', '--autoplay-policy=no-user-gesture-required'],
});
try {
  const page = await browser.newPage({ viewport: { width: 1366, height: 768 } });
  const at = (id) => page.locator('#' + id);
  const mode = async (phase) => {
    try {
      await page.waitForSelector('#micWatch[data-phase="' + phase + '"]', { timeout: 5000 });
    } catch (e) {
      console.log('Mic state', await page.textContent('#micWatch'), await live(), unexpected);
      throw e;
    }
  };
  await page.route('**/*', async (route) => {
    const r = route.request();
    if (r.url() === base) return route.fulfill({ body: html, contentType: 'text/html;charset=utf-8' });
    if (r.url() === base + 'ear.js')
      return route.fulfill({ body: read('ear.js'), contentType: 'application/javascript' });
    if (r.url() === base + 'api/status') return route.fulfill({ json: settings });
    if (r.url() === base + 'api/check/en') {
      const pcm = r.postDataBuffer();
      assert.ok(pcm?.length > 15000 && pcm.length < 75000);
      calls.push(pcm.length);
      if (delayed)
        await new Promise((r) => {
          release = r;
        });
      return route.fulfill({ json: { lamp } }).catch(() => {});
    }
    unexpected.push(r.url());
    return route.abort();
  });
  page.on('console', (m) => {
    if (m.type() === 'error') console.log(m.text());
  });
  page.on('pageerror', (e) => unexpected.push(e.message));
  await page.addInitScript(() => {
    window.inputs = [];
    Object.defineProperty(navigator.mediaDevices, 'getUserMedia', {
      value: async () => {
        const ctx = new AudioContext({ sampleRate: 16000 });
        const input = ctx.createMediaStreamDestination();
        await ctx.resume();
        window.inputs.push({ ctx, input });
        return input.stream;
      },
    });
  });
  async function enter() {
    await page.goto(base);
    await page.evaluate(() => {
      window.titleScreen = {
        page: 'title',
        room: false,
        ready: true,
        active: false,
        revision: 1,
        launch: true,
      };
      window.TidewatchRadio.publish(JSON.stringify(window.titleScreen));
    });
    await at('silent').waitFor({ state: 'visible' });
    await page.waitForFunction(() => !document.querySelector('#silent').disabled);
  }
  const live = () =>
    page.evaluate(
      () =>
        window.inputs.filter((s) => s.input.stream.getAudioTracks().some((t) => t.readyState === 'live'))
          .length,
    );
  async function tone() {
    await mode('open');
    const n = calls.length;
    await page.evaluate(async () => {
      const { input, ctx } = window.inputs.at(-1);
      const beep = ctx.createOscillator();
      beep.connect(input);
      beep.start(ctx.currentTime + 0.06);
      beep.stop(ctx.currentTime + 0.46);
      await new Promise((r) => (beep.onended = r));
    });
    for (let i = 0; i < 80 && calls.length === n; i++) await page.waitForTimeout(50);
    assert.equal(calls.length, n + 1);
  }
  async function idle() {
    assert.equal(await live(), 0);
    assert.equal(await page.evaluate(() => window.TidewatchRadio.take()), '');
    assert.equal(await page.evaluate(() => localStorage.length), 0);
  }
  await enter();
  let issues = [];
  for (const [width, height] of [
    [1440, 900],
    [1111, 720],
    [1024, 768],
    [945, 540],
    [940, 620],
    [800, 450],
    [768, 542],
    [655, 480],
    [600, 650],
    [480, 820],
    [390, 700],
    [320, 740],
  ]) {
    await page.setViewportSize({ width, height });
    const problem = await page.evaluate(() => {
      const box = document.getElementById('testAudio').getBoundingClientRect();
      return (
        box.height < 36 ||
        box.width < 44 ||
        box.right > innerWidth ||
        box.bottom > innerHeight ||
        document.documentElement.scrollWidth > innerWidth + 1
      );
    });
    if (problem) issues.push(width);
    await page.click('#testAudio');
    await mode('idle');
    const modal = await at('soundCheck').evaluate((el) => [el.clientWidth, el.scrollWidth]);
    if (modal[0] + 1 < modal[1]) issues.push([width, modal]);
    if ([1440, 390, 800].includes(width)) await page.screenshot({ path: out + '/idle-' + width + '.png' });
    await page.click('#closeCheck');
  }
  assert.deepEqual(issues, []);
  await page.setViewportSize({ width: 1280, height: 720 });
  await page.click('#testAudio');
  await idle();
  // Abort during a response. A late success must not reach a new session.
  delayed = true;
  lamp = 'second';
  await page.click('#runCheck');
  await tone();
  await mode('waiting');
  await page.click('#runCheck');
  await idle();
  await page.click('#runCheck');
  await mode('open');
  delayed = false;
  release();
  await page.waitForTimeout(200);
  assert.equal(await page.locator('#testSentences .pass').count(), 0);
  await tone();
  await mode('open');
  assert.equal(await page.locator('#testSentences .pass').count(), 1);
  await page.screenshot({ path: out + '/second.png' });
  lamp = 'pause';
  await tone();
  await mode('done');
  await idle();
  // Never hold a silent input forever after repeated misunderstandings.
  lamp = 'unclear';
  await page.click('#runCheck');
  for (let i = 0; i < 3; i++) await tone();
  await mode('issue');
  await idle();
  await page.click('#runCheck');
  await mode('open');
  await page.evaluate(() =>
    window.TidewatchRadio.publish(JSON.stringify({ ...window.titleScreen, revision: 2 })),
  );
  await mode('issue');
  await idle();
  assert.equal(calls.length, 6);
  for (const state of [
    { cloud: true },
    { realtime: { available: true, model: 'mock', responses: 0, limit: 1, estimate: 0 } },
    { asr: { en: 'off' } },
  ]) {
    settings = { ...local, ...state };
    await enter();
    assert.ok(await at('testAudio').isHidden());
    await idle();
  }
  assert.deepEqual(unexpected, []);
  console.log(
    'PASS: local mic panel, 12 sizes, delayed response, retry, bounded errors, revision change, no game commands, no remote mode.',
  );
} finally {
  audioHost.close();
  await browser.close();
}
