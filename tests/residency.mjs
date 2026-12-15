// Diagnose memory in an isolated release tab. Never attach to an existing browser.
// Track resource counts, not references to the objects, to avoid making the test leak.
import assert from 'node:assert/strict';
import { mkdirSync, writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { session } from './browser.mjs';

const length = Math.max(30, +(process.env.DURATION || 600));
const name = process.env.RUN_ID || 'residency';
assert.match(name, /^[a-z0-9-]+$/i);
const path = 'build/' + name;
mkdirSync(path, { recursive: true });
const measurements = [];

async function prepare(page) {
  await page.addInitScript(() => {
    let memory;
    const live = {};
    function track(instance) {
      const candidate = Object.values(instance?.exports || {}).find((v) => v instanceof WebAssembly.Memory);
      if (candidate) memory = new WeakRef(candidate);
    }
    for (const key of ['instantiate', 'instantiateStreaming']) {
      const method = WebAssembly[key];
      if (!method) continue;
      WebAssembly[key] = async function (...args) {
        const result = await method.apply(this, args);
        track(result.instance || result);
        return result;
      };
    }
    const gl = WebGL2RenderingContext.prototype;
    for (const type of [
      'Buffer',
      'Framebuffer',
      'Program',
      'Renderbuffer',
      'Sampler',
      'Shader',
      'Texture',
      'VertexArray',
      'Query',
    ]) {
      const make = gl['create' + type],
        drop = gl['delete' + type];
      if (!make || !drop) continue;
      live[type] = 0;
      const known = new WeakSet();
      gl['create' + type] = function (...args) {
        const value = make.apply(this, args);
        if (value) {
          known.add(value);
          live[type]++;
        }
        return value;
      };
      gl['delete' + type] = function (value) {
        if (known.delete(value)) live[type]--;
        return drop.call(this, value);
      };
    }
    let frames = 0;
    function tick() {
      frames++;
      requestAnimationFrame(tick);
    }
    requestAnimationFrame(tick);
    window.resources = () => ({ live, frames, wasm: memory?.deref()?.buffer.byteLength || 0 });
  });
}
const mib = (v) => +(v / 1048576).toFixed(2);

await session(async ({ page, browser, click, wait, errors }) => {
  const system = await browser.newBrowserCDPSession();
  const dev = await page.context().newCDPSession(page);
  const start = performance.now();
  async function sample(phase) {
    const info = await system.send('SystemInfo.getProcessInfo');
    const heap = await dev.send('Runtime.getHeapUsage');
    const data = await page.evaluate(() => window.resources());
    const renderer = info.processInfo.find((p) => p.type === 'renderer');
    const rss =
      Number(
        execFileSync('/bin/ps', ['-p', String(renderer.id), '-o', 'rss='], { encoding: 'utf-8' }).trim(),
      ) / 1024;
    const t = Math.round((performance.now() - start) / 1000);
    const record = {
      phase,
      t,
      rss,
      wasm: mib(data.wasm),
      v8: mib(heap.usedSize),
      backing: mib(heap.backingStorageSize),
      frames: data.frames,
      graphics: data.live,
    };
    measurements.push(record);
    console.log(
      phase,
      t,
      Math.round(rss),
      record.wasm,
      record.v8,
      record.backing,
      record.frames,
      record.graphics.Texture,
    );
    writeFileSync(path + '/measurements.json', JSON.stringify(measurements, null, 2) + '\n');
  }
  await sample('title');
  await click(362, 490);
  await sample('read');
  for (let n = 1; n <= Math.ceil(length / 15); n++) {
    if (n === Math.ceil(length / 30)) {
      await click(569, 545);
      await click(407, 652);
    }
    const until = start + Math.min(n * 15, length) * 1000;
    await wait(Math.max(1, until - performance.now()));
    await sample(n >= Math.ceil(length / 30) ? 'storm' : 'read');
  }
  await dev.send('HeapProfiler.collectGarbage');
  await wait(800);
  await sample('after-browser-gc');
  await page.screenshot({ path: path + '/end.png' });
  assert.deepEqual(errors, []);
  assert.ok(measurements.at(-1).frames > 100);
}, prepare);
