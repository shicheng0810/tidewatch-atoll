// Allocation sites in our disposable, loopback-only Chromium test page.
// Summarise types and counts. Never export raw heap snapshots or object values.
import { session } from './browser.mjs';
import { mkdirSync, writeFileSync } from 'node:fs';
import assert from 'node:assert';

const name = process.env.PROBE || 'rain';
const waitSeconds = Math.max(15, +(process.env.DURATION || 120));
assert.match(name, /^[a-z0-9-]+$/i);
mkdirSync('build/memory', { recursive: true });

await session(async ({ page, wait, click, errors }) => {
  const dev = await page.context().newCDPSession(page);
  await dev.send('HeapProfiler.enable');
  const info = { samples: [], duration: waitSeconds };
  const publish = () => writeFileSync('build/memory/' + name + '.json', JSON.stringify(info, null, 2) + '\n');
  async function collect() {
    await dev.send('HeapProfiler.collectGarbage');
    const s = await dev.send('Runtime.getHeapUsage');
    const metrics = {
      ...s,
      dom: await dev.send('Memory.getDOMCounters'),
      timings: await page.evaluate(() => performance.getEntries().length),
    };
    info.samples.push(metrics);
    publish();
    console.log(
      'sample',
      info.samples.length,
      metrics.usedSize,
      metrics.embedderHeapUsedSize,
      metrics.backingStorageSize,
      metrics.dom.nodes,
      metrics.timings,
    );
  }
  await click(362, 490);
  await click(569, 545);
  await click(407, 652);
  await wait(1000);
  await collect();
  await dev.send('HeapProfiler.startSampling', { samplingInterval: 65536 });
  for (let time = 0; time < waitSeconds; time += 30) {
    await wait(Math.min(waitSeconds - time, 30) * 1000);
    await collect();
  }
  const { profile } = await dev.send('HeapProfiler.stopSampling');
  const sites = [];
  function walk(node, parents = []) {
    const ident = (node.callFrame.functionName || 'global') + '#' + node.callFrame.lineNumber;
    const path = parents.concat(ident);
    if (node.selfSize > 0) sites.push({ bytes: node.selfSize, stack: path.slice(-7) });
    for (const c of node.children || []) walk(c, path);
  }
  walk(profile.head);
  info.sites = sites.sort((a, b) => b.bytes - a.bytes).slice(0, 25);
  publish();
  let text = '';
  dev.on('HeapProfiler.addHeapSnapshotChunk', ({ chunk }) => {
    text += chunk;
  });
  await dev.send('HeapProfiler.takeHeapSnapshot', { reportProgress: false });
  const snap = JSON.parse(text);
  const layout = snap.snapshot.meta.node_fields;
  const slots = snap.nodes;
  const group = new Map();
  for (let i = 0; i < slots.length; i += layout.length) {
    const kind = snap.snapshot.meta.node_types[0][slots[i]];
    let key = kind;
    if (['object', 'native', 'array'].includes(kind)) key += ' ' + snap.strings[slots[i + 1]].slice(0, 72);
    const row = group.get(key) || { key, count: 0, bytes: 0 };
    row.bytes += slots[i + layout.indexOf('self_size')];
    row.count++;
    group.set(key, row);
  }
  info.types = [...group.values()].sort((a, b) => b.bytes - a.bytes).slice(0, 20);
  publish();
  console.log('TOP', JSON.stringify(info.types.slice(0, 5)));
  console.log('SITES', JSON.stringify(info.sites.slice(0, 3)));
  assert.deepStrictEqual(errors, []);
});
