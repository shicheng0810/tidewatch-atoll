// Diagnose the isolated classroom renderer on a fixed question. No device,
// student, transcription log, or heap contents are needed for this comparison.
import { studio } from './studio.mjs';
import assert from 'node:assert/strict';
import { writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';

const name = process.env.RUN_ID || 'classroom-memory';
const rounds = Number(process.env.ROUNDS || 24);
assert.match(name, /^[\w-]+$/);
assert.ok(Number.isInteger(rounds) && rounds >= 4 && rounds <= 120);
const out = 'build/qa/' + name;

function observe() {
  let memory;
  for (const method of ['instantiate', 'instantiateStreaming']) {
    const load = WebAssembly[method];
    if (!load) continue;
    WebAssembly[method] = async function (...args) {
      const result = await load.apply(this, args);
      const exports = (result.instance || result).exports;
      const heap = Object.values(exports).find((v) => v instanceof WebAssembly.Memory);
      if (heap) memory = new WeakRef(heap);
      return result;
    };
  }
  const known = {};
  const mixRates = new Set();
  for (const key of ['createBuffer', 'createBufferSource', 'createGain', 'decodeAudioData']) {
    const method = BaseAudioContext.prototype[key];
    const row = (known[key] = { instances: [], count: 0, bytes: 0 });
    function track(item) {
      row.instances.push(new WeakRef(item));
      row.count++;
      if (item instanceof AudioBuffer) {
        row.bytes += item.length * item.numberOfChannels * 4;
        if (key === 'createBuffer') mixRates.add(item.sampleRate);
      }
    }
    BaseAudioContext.prototype[key] = function (...args) {
      const result = method.apply(this, args);
      if (key === 'decodeAudioData') result.then(track, () => {});
      else track(result);
      return result;
    };
  }
  window.footprint = () => {
    const audio = {};
    for (const [type, row] of Object.entries(known)) {
      let playingBytes = 0;
      row.instances = row.instances.filter((ref) => {
        const obj = ref.deref();
        if (obj instanceof AudioBuffer) playingBytes += obj.length * obj.numberOfChannels * 4;
        return !!obj;
      });
      audio[type] = {
        made: row.count,
        totalBytes: row.bytes,
        live: row.instances.length,
        liveBytes: playingBytes,
      };
    }
    return {
      audio,
      mixRates: Array.from(mixRates),
      wasm: memory?.deref()?.buffer.byteLength,
      resources: performance.getEntriesByType('resource').length,
    };
  };
}

const mib = (n) => Math.round(n / 1048576);
const records = [];
await studio(
  async ({ page, state, status, until, text, wait, say, messages }) => {
    const system = await page.context().browser().newBrowserCDPSession();
    const dev = await page.context().newCDPSession(page);
    const start = performance.now();
    async function sample(phase, afterGC = false) {
      if (afterGC) {
        await dev.send('HeapProfiler.collectGarbage');
        await wait(400);
      }
      const heap = await dev.send('Runtime.getHeapUsage');
      const dom = await dev.send('Memory.getDOMCounters');
      const data = await page.evaluate(() => window.footprint());
      const { processInfo } = await system.send('SystemInfo.getProcessInfo');
      const rss = processInfo
        .filter((p) => p.type === 'renderer')
        .map(
          (p) =>
            Number(execFileSync('/bin/ps', ['-p', String(p.id), '-o', 'rss='], { encoding: 'utf8' })) * 1024,
        );
      const seconds = Math.round((performance.now() - start) / 1000);
      const open = (await status()).open;
      const item = { phase, seconds, afterGC, open, rss, heap, dom, ...data };
      records.push(item);
      writeFileSync(out + '/measurements.json', JSON.stringify(records, null, 2) + '\n');
      const buf = data.audio.createBuffer;
      console.log(
        phase,
        seconds,
        open,
        afterGC ? 'gc' : '  ',
        'rss',
        mib(rss.reduce((a, b) => a + b, 0)),
        'wasm',
        mib(data.wasm),
        'heap',
        mib(heap.usedSize),
        'backing',
        mib(heap.backingStorageSize),
        'pcm',
        buf.live,
        mib(buf.liveBytes),
        '/',
        buf.made,
        mib(buf.totalBytes),
        'nodes',
        dom.nodes,
      );
    }
    async function check(label) {
      await sample(label);
      await sample(label, true);
    }
    const fixed = { room: true, active: true, phase: 'claim', task: 'pick', ready: true, turn: 0 };
    async function series(label, n, speak, skip) {
      for (let k = 1; k <= n; k++) {
        const slow = k % 2 === 0;
        if (speak) await say(slow ? 'slow_repeat' : 'again');
        else await text(slow ? 'Could you repeat the question more slowly?' : 'Please say that again.');
        const s = await state();
        assert.equal(s.caption, 'claim');
        assert.ok(s.speaking);
        if (skip) await page.click('#skip');
        await until({ ...fixed, speaking: false });
        if (k % Math.ceil(n / 4) === 0 && k !== n) await sample(label + '-' + k);
      }
      await wait(500);
      await check(label);
    }
    await page.selectOption('#course', 'begin');
    await page.click('#silent');
    await until({ ...fixed, speaking: false });
    await check('start');
    await series('interrupt', rounds * 2, false, true);
    await series('type', rounds, false, false);
    await page.click('#mic');
    await page.waitForFunction(() => window.TidewatchRadio.light === 1);
    await wait(55000);
    assert.equal((await status()).open, 1);
    await check('listen');
    await series('speak', rounds, true, false);
    await page.click('#stop');
    assert.equal((await status()).open, 0);
    await wait(10000);
    await check('off');
    await series('interrupt-again', rounds * 2, false, true);
    await page.click('#keys');
    await until({ room: false });
    await wait(3000);
    await check('leave');
    assert.equal(messages.filter((m) => m.name === '/api/asr/en').length, rounds);
    assert.ok(messages.every((m) => m.status === 200));
    // At rest only the 19 fixed sounds and up to four playing loop
    // copies are needed. Count live buffers separately from total churn.
    // Process RSS is allocator-dependent and intentionally diagnostic.
    for (const item of records.filter((r) => r.afterGC)) {
      const held = item.audio.createBuffer.live;
      assert.ok(held > 0 && held <= 19 + 4, item.phase + ' retained ' + held + ' audio buffers');
    }
    assert.equal(records.at(-1).audio.decodeAudioData.live, 0);
    console.log('PASS: fixed question, bounded Web Audio buffers after', rounds * 6, 'requests');
  },
  { dir: out, quiet: true, args: ['--light'], observe },
);
