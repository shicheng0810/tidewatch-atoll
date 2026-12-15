// The browser export recycles only names explicitly retired by the engine.
// Exercise a much longer sequence of allocations than a single lesson.
import assert from 'node:assert/strict';
import { makeHandleQueues, port, stamp } from '../tools/web-handles.mjs';
import { readFileSync } from 'node:fs';
import { Script } from 'node:vm';

const pool = makeHandleQueues();
let next = 1;
const tables = [[], [], []];
const kept = new Map();
const live = new Set();
const firstType = new Map();
let attempts = 0;
function allocate(table) {
  const id = pool.take(table) || next++;
  assert(id > 0 && !table[id] && !live.has(id));
  assert(!firstType.has(id) || firstType.get(id) === table);
  firstType.set(id, table);
  live.add(id);
  table[id] = { handle: id };
  attempts++;
  return id;
}
function drop(table, id) {
  pool.drop(table, id);
  live.delete(id);
  assert.equal(table[id], null);
}
for (const table of tables) {
  pool.drop(table, 0);
  pool.drop(table, undefined);
  pool.drop(table, -1);
  pool.drop(table, 1e9);
  assert.equal(table.length, 0);
  const held = Array.from({ length: 37 }, () => allocate(table));
  kept.set(table, held);
  const ids = Array.from({ length: 513 }, () => allocate(table));
  for (const id of ids.slice(0, 512)) {
    drop(table, id);
    pool.drop(table, id);
    assert.equal(pool.take(table), 0);
  }
  drop(table, ids.at(-1));
  assert.equal(allocate(table), ids[0]);
}
const peak = next;
for (let frame = 0; frame < 20000; frame++) {
  for (const table of tables) {
    const ids = Array.from({ length: 30 + (frame % 31) }, () => allocate(table));
    for (const id of ids.reverse()) {
      drop(table, id);
      pool.drop(table, id);
    }
    assert.equal(pool.take([]), 0);
  }
}
assert.equal(live.size, 3 * 38);
assert.ok(next <= peak + 3 * 60);
for (const [table, ids] of kept) for (const id of ids) assert.equal(table[id].handle, id);
assert.throws(() => port('x'), /Unrecognised/);
const file = process.argv[2];
if (file) {
  const patched = readFileSync(file, 'utf8');
  assert.equal(patched.split(stamp).length, 2);
  new Script(patched);
  assert.throws(() => port(patched), /Unrecognised/);
}
console.log(
  'PASS: ' +
    attempts +
    ' GL allocations, ' +
    (next - 1) +
    ' unique names; no simultaneous aliases or cross-type reuse.',
);
