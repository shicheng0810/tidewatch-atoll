// Local workaround for emscripten-core/emscripten#22425. Apply to the exported
// browser glue only. Reject unfamiliar template versions instead of guessing.
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export const officialGlue = '33c94cb3175f3333b82e2a3be5e8e86f77986f0aa2042b1631f6367a4e5bb6ba';
export const stamp = '/* Tidewatch WebGL object lifetime v1 */';

// This function is embedded at export time. It has no external dependencies.
// A number returns only to its own WebGL object type, only after deletion
// and after 512 further releases. All simultaneously live IDs stay distinct.
export function makeHandleQueues() {
  const queues = new WeakMap();
  const delay = 512;
  return {
    drop(table, id) {
      if (!Number.isInteger(id) || id <= 0 || table[id] == null) return;
      table[id] = null;
      let pool = queues.get(table);
      if (!pool) {
        pool = { ids: [], first: 0 };
        queues.set(table, pool);
      }
      pool.ids.push(id);
    },
    take(table) {
      const pool = queues.get(table);
      if (!pool) return 0;
      while (pool.ids.length - pool.first > delay) {
        const id = pool.ids[pool.first++];
        // Compact away consumed slots in batches, including after peak loads.
        if (pool.first >= 1024 && pool.first * 2 >= pool.ids.length) {
          pool.ids = pool.ids.slice(pool.first);
          pool.first = 0;
        }
        if (table[id] === null) return id;
      }
      return 0;
    },
  };
}

const digest = (x) => createHash('sha256').update(x).digest('hex');
export function port(source) {
  if (digest(source) !== officialGlue)
    throw Error(
      'Unrecognised Web export. Check the 4.7.2 one-thread release template before updating the patch.',
    );
  function replaceOnce(before, after) {
    const pieces = source.split(before);
    if (pieces.length !== 2) throw Error('Unexpected WebGL interface at ' + before);
    source = pieces.join(after);
  }
  // The original getNewId() path and its dense-table invariants still apply
  // to every fresh handle. Leave shader, program and context IDs untouched.
  replaceOnce(
    'var GL={counter:1,',
    stamp + 'var twHandleQueues=(' + makeHandleQueues.toString() + ')();var GL={counter:1,',
  );
  replaceOnce(
    'getNewId:table=>{var ret=GL.counter++;',
    'getNewId:table=>{var previous=twHandleQueues.take(table);if(previous)return previous;var ret=GL.counter++;',
  );
  for (const type of ['buffers', 'vaos', 'syncs']) {
    replaceOnce('GL.' + type + '[id]=null', 'twHandleQueues.drop(GL.' + type + ',id)');
  }
  return source;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const file = process.argv[2];
  if (!file || !file.endsWith('/index.js')) throw Error('Expected exported path ending in /index.js');
  const output = port(readFileSync(file, 'utf8'));
  writeFileSync(file, output);
  console.log('WebGL object recycling installed. SHA256', digest(output));
}
