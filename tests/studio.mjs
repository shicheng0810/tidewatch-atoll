import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { createInterface } from 'node:readline';
import { mkdirSync, readFileSync } from 'node:fs';
import { openBrowser } from './local_browser.mjs';
import assert from 'node:assert/strict';

export async function studio(use, opts = {}) {
  const env = Object.fromEntries(
    ['HOME', 'PATH', 'LANG', 'TMPDIR', 'LC_CTYPE'].map((k) => [k, process.env[k]]),
  );
  const exe = opts.executable ?? (opts.entry ? null : process.env.CLASSROOM_APP);
  const prefix = exe ? [] : ['-B', '-s', '-E', opts.entry ?? 'radio/server.py'];
  const child = spawn(
    exe ?? opts.python ?? '/usr/bin/python3',
    [...prefix, '--no-open', '--port', '0', ...(opts.args ?? [])],
    { env, stdio: ['ignore', 'pipe', 'inherit'] },
  );
  let browser;
  const out = opts.dir || 'build/studio';
  mkdirSync(out, { recursive: true });
  try {
    const reader = createInterface({ input: child.stdout });
    const [url] = await Promise.race([
      once(reader, 'line'),
      once(child, 'exit').then(() => {
        throw Error('Server exited');
      }),
    ]);
    reader.close();
    const origin = new URL(url).origin;
    browser = await openBrowser({
      headless: true,
      args: [
        '--enable-gpu',
        '--use-angle=metal',
        '--use-fake-device-for-media-stream',
        '--use-fake-ui-for-media-stream',
        '--autoplay-policy=no-user-gesture-required',
      ],
    });
    const size = opts.size || { width: 1366, height: 850 };
    const context = await browser.newContext({
      viewport: size,
      ...(opts.capture ? { recordVideo: { dir: out, size } } : {}),
    });
    await context.route('**/*', (route) =>
      route
        .request()
        .url()
        .startsWith(origin + '/')
        ? route.continue()
        : route.abort(),
    );
    const page = await context.newPage();
    if (opts.observe) await page.addInitScript(opts.observe);
    // Optional game-only capture. This harness replaces getUserMedia with a
    // synthetic track on an isolated origin. There is no desktop audio capture.
    const cut = opts.capture ? await opts.capture(page, context) : null;
    const errors = [],
      messages = [],
      timeline = [];
    page.setDefaultTimeout(25000);
    page.on('pageerror', (e) => {
      errors.push(e.message);
      console.log('page error', e.message.slice(0, 160));
    });
    page.on('console', (m) => {
      const line = m.text();
      if (m.type() === 'error' || /SCRIPT ERROR|SHADER ERROR|^ERROR/.test(line)) {
        errors.push(line);
        console.log(m.type(), line.slice(0, 200));
      }
    });
    page.on('response', (p) => {
      if (!p.url().startsWith(origin + '/api/')) return;
      const name = new URL(p.url()).pathname;
      if (name != '/api/status') {
        const item = { time: Date.now(), status: p.status(), name };
        messages.push(item);
        if (name != '/api/speak' && name != '/api/rehearse')
          p.json()
            .then((x) => {
              delete x.ticket;
              item.result = x;
            })
            .catch(() => {});
      }
    });
    // A macOS-synthesized input track, only in our isolated test browser.
    await page.addInitScript(() => {
      window.captureTest = { calls: 0, voices: [], states: [], origin: performance.now() };
      const synthetic = Object.freeze({
        getUserMedia: async () => {
          const mock = window.captureTest;
          if (mock.deny) throw new DOMException('Simulated choice', 'NotAllowedError');
          if (mock.hold)
            await new Promise((r) => {
              mock.grant = r;
            });
          const ctx = new AudioContext({ sampleRate: 16000 });
          const target = ctx.createMediaStreamDestination();
          // A live mic keeps sending samples between words. In Firefox an
          // empty test graph can instead stop its clock with the last syllable.
          const silence = ctx.createConstantSource();
          silence.offset.value = 0;
          silence.connect(target);
          silence.start();
          await ctx.resume();
          window.captureTest.calls++;
          window.captureTest.voices.push({ ctx, target });
          return target.stream;
        },
      });
      // Keep one stable mock even on engines that discard the original
      // MediaDevices JS wrapper during startup. Never fall back to hardware.
      Object.defineProperty(navigator, 'mediaDevices', { value: synthetic });
      Object.defineProperty(window.captureTest, 'replaced', {
        get: () => navigator.mediaDevices === synthetic,
      });
      let bridge;
      Object.defineProperty(window, 'TidewatchRadio', {
        configurable: true,
        set(x) {
          const publish = x.publish;
          x.publish = (json) => {
            const s = JSON.parse(json);
            window.captureTest.states.push({ ...s, at: Math.round(performance.now()) });
            if (window.captureTest.states.length > 240) window.captureTest.states.shift();
            return publish(json);
          };
          bridge = x;
        },
        get() {
          return bridge;
        },
      });
    });
    async function shot(id) {
      await page.screenshot({ path: out + '/' + id + '.png' });
    }
    async function state() {
      return page.evaluate(() => window.captureTest.states.at(-1));
    }
    async function status() {
      return page.evaluate(() => ({
        bar: document.querySelector('#state').textContent,
        note: document.querySelector('#line').textContent,
        gate: window.TidewatchRadio.light,
        open: window.captureTest.voices.filter((x) =>
          x.target.stream.getTracks().some((t) => t.readyState === 'live'),
        ).length,
      }));
    }
    async function until(data = {}, timeout = 35000) {
      await page.waitForFunction(
        (expected) => {
          const b = window.captureTest.states.at(-1);
          return b && Object.entries(expected).every(([k, v]) => b[k] === v);
        },
        data,
        { timeout },
      );
      return state();
    }
    async function wait(ms = 550) {
      await page.waitForTimeout(ms);
    }
    async function text(value) {
      const old = await state();
      await page.fill('#question', value);
      await page.click('#send');
      await changed(old);
    }
    async function changed(old, timeout = 18000) {
      await page.waitForFunction(
        ([n, page]) => {
          const s = window.captureTest.states.at(-1);
          return s && (s.revision > n || s.page !== page) && s.ready;
        },
        [old.revision, old.page],
        { timeout },
      );
      return state();
    }
    async function say(key, { advance = true, language = 'en', timeout = 32000 } = {}) {
      await page.waitForFunction(() => window.TidewatchRadio.light === 1, null, { timeout });
      const packet = readFileSync(
        (opts.lines || 'build/qa/speech') + '/' + language + '-' + key + '.wav',
      ).toString('base64');
      const old = await state();
      const start = Date.now(),
        i = messages.length;
      const length = await page.evaluate(async (b) => {
        const { ctx, target } = window.captureTest.voices.at(-1);
        const data = Uint8Array.from(atob(b), (x) => x.charCodeAt(0));
        const source = ctx.createBufferSource();
        source.buffer = await ctx.decodeAudioData(data.buffer);
        source.connect(target);
        if (window.movie) window.movie.markInput();
        source.start();
        await new Promise((done) => (source.onended = done));
        source.disconnect();
        return source.buffer.duration;
      }, packet);
      let now;
      try {
        if (advance === 'decision') {
          // An audio gate can reject an utterance. Preserve this in the timeline
          // without counting an unrelated later reminder as a response.
          const end = Date.now() + timeout;
          while (Date.now() < end) {
            const candidate = await state();
            if (candidate.revision > old.revision || candidate.page !== old.page) {
              now = await changed(old, timeout);
              break;
            }
            const posts = messages.slice(i);
            if (posts.some((p) => p.result?.silence) && (await status()).gate === 1) {
              now = candidate;
              break;
            }
            await wait(50);
          }
          if (!now) throw Error('No response or silence report for ' + key);
        } else if (advance) now = await changed(old, timeout);
        else {
          await wait(1450);
          now = await state();
        }
      } finally {
        const row = {
          key,
          from: old.phase,
          to: now?.phase ?? now?.page,
          ms: Math.round(Date.now() - start - length * 1000),
          calls: messages.slice(i).map((m) => [m.name, m.status, m.result?.text ?? m.result?.packet]),
        };
        timeline.push(row);
        if (!opts.quiet) console.log(JSON.stringify(row));
      }
      return now;
    }
    try {
      await page.goto(url);
      assert.equal(await page.evaluate(() => window.captureTest?.replaced), true, 'Expected synthetic input');
      assert.equal(await page.locator('html').getAttribute('lang'), 'en');
      assert.equal(await page.locator('#language').count(), 0);
      const classroomText = () =>
        page.evaluate(() =>
          [...document.querySelectorAll('#studio, dialog')].map((element) => element.textContent).join(' '),
        );
      assert.doesNotMatch(await classroomText(), /\p{Script=Han}/u);
      await page.waitForFunction(() => window.captureTest.states.length > 0, null, {
        timeout: opts.bootTimeout ?? 25000,
      });
      await wait();
      await use({
        page,
        shot,
        wait,
        state,
        status,
        until,
        text,
        say,
        messages,
        errors,
        timeline,
        origin,
        url,
      });
      assert.doesNotMatch(await classroomText(), /\p{Script=Han}/u);
      assert.deepEqual(errors, []);
    } catch (e) {
      console.log('Last game state', await state().catch(() => null), await status().catch(() => null));
      await shot('failure').catch(() => {});
      throw e;
    } finally {
      if (cut) await cut();
    }
  } finally {
    await browser?.close();
    if (child.exitCode === null && child.signalCode === null) {
      const ended = once(child, 'exit');
      child.kill('SIGTERM');
      await ended;
    }
  }
}
