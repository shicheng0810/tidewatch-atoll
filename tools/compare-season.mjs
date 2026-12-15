// Extract only public episode content and a verification fixture. Never opens a classroom save.
import { readFileSync, writeFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';
import { strict as assert } from 'node:assert';
const from = pathToFileURL(resolve(process.argv[2] || '../lean-lab/game-ep03.nosync') + '/');
const fromFile = (path) => new URL(path, from);
const load = (path) => JSON.parse(readFileSync(fromFile('content/ep03/' + path + '.json')));
const { createEngine } = await import(fromFile('src/ep03/engine/season.js'));
const { createRng } = await import(fromFile('src/core/rng.js'));
const { payFor } = await import(fromFile('src/ep03/contract.js'));
const { drawBy, wiseStake } = await import(fromFile('src/ep03/arcade/api.js'));
const season = load('season'),
  arcade = load('arcade'),
  model = createEngine({ season });
assert.deepEqual(season, JSON.parse(readFileSync('game/content/season.json')));
const extra = { draws: { g3log: arcade.draws.g3log, g4: arcade.draws.g4 }, truth: arcade.truth };
const truth = { ...season.truth, ...extra.truth };
const vector = (d) => {
  const f = model.forecast(d);
  return [d.wind, d.sky, d.outcome, f.call, f.n, f.of, f.storms, Number(f.thin), Number(f.fog), wiseStake(f)];
};
const streams = {};
for (const s in season.draws) {
  streams[s] = model.run(s, s === 's4' ? 100 : season.draws[s].length).map(vector);
}
for (const [s, days] of Object.entries(extra.draws)) {
  streams[s] = days.map((pair, i) => vector(drawBy(createRng(season.seed), truth, pair, s, i)));
}
const payments = [false, true].map((fog) =>
  [false, true].map((hit) => [0, 1, 2, 3].map((s) => payFor(s, hit, fog))),
);
const outputs = { 'game/content/front.json': extra, 'tests/weather.json': { streams, payments } };
for (const [path, val] of Object.entries(outputs)) {
  if (process.argv.includes('--write')) writeFileSync(path, JSON.stringify(val, null, 0) + '\n');
  else assert.deepEqual(val, JSON.parse(readFileSync(path)));
}
console.log(
  'Verified against the Episode 3 source data and engine:',
  Object.keys(streams),
  'plus 16 payouts.',
);
