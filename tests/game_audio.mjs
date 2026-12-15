// Capture only the local Web Audio output fed by Godot. No desktop or mic recordings.
import assert from 'node:assert/strict';
import { writeFileSync, renameSync } from 'node:fs';

export async function captureGame(page, context, out, cuts, setClock, { fromTitle = false } = {}) {
  const start = await page.evaluate(() => performance.timeOrigin);
  const time = () =>
    page.evaluate((zero) => Math.round(performance.timeOrigin + performance.now() - zero), start);
  setClock(time);
  await page.addInitScript(
    ({ zero, fromTitle }) => {
      const nativeConnect = AudioNode.prototype.connect;
      const sinks = [];
      let enabled = !fromTitle;
      const now = () => Math.round(performance.timeOrigin + performance.now() - zero);
      window.movie = {
        sinks,
        now,
        record() {
          enabled = true;
          for (const s of sinks) s.beginRecording();
        },
        markInput() {
          this.lastInput = now();
          for (const s of sinks) {
            if (s.begin === undefined) continue;
            s.inputDriftMs.push(
              Math.round(this.lastInput - s.begin - 1000 * (s.source.context.currentTime - s.clock)),
            );
          }
        },
      };
      AudioNode.prototype.connect = function (dest, ...rest) {
        const answer = nativeConnect.call(this, dest, ...rest);
        const ctx = this.context;
        if (dest === ctx.destination && ctx.sampleRate > 24000) {
          // Godot routes polyphonic samples and streamed sounds separately.
          const found = sinks.find((s) => s.source.context === ctx);
          if (found) {
            nativeConnect.call(this, found.audio);
            found.nodes.add(this.constructor.name);
            return answer;
          }
          const audio = ctx.createMediaStreamDestination();
          nativeConnect.call(this, audio);
          const recorder = new MediaRecorder(audio.stream, {
            mimeType: 'audio/webm;codecs=opus',
            audioBitsPerSecond: 160000,
          });
          const chunks = [];
          const bus = {
            audio,
            source: this,
            nodes: new Set([this.constructor.name]),
            recorder,
            chunks,
            inputDriftMs: [],
            rate: ctx.sampleRate,
          };
          recorder.ondataavailable = (e) => chunks.push(e.data);
          const begin = () => {
            if (ctx.state !== 'running' || recorder.state !== 'inactive' || bus.begin !== undefined) return;
            // The pace check starts on the ready title before Join. Keep any
            // load-time clock discrepancy separate from the dialogue clock.
            const wall = now();
            const audioTime = ctx.currentTime;
            bus.firstWall ??= wall;
            bus.firstAudio ??= audioTime;
            if (!enabled) return;
            bus.loadDriftMs = Math.round(wall - bus.firstWall - 1000 * (audioTime - bus.firstAudio));
            bus.begin = wall;
            bus.clock = audioTime;
            recorder.start(2000);
          };
          bus.beginRecording = begin;
          sinks.push(bus);
          ctx.addEventListener('statechange', begin);
          begin();
        }
        return answer;
      };
    },
    { zero: start, fromTitle },
  );
  return async () => {
    const stop = await time();
    const buses = await page.evaluate(async () => {
      const records = [];
      for (const s of window.movie.sinks) {
        if (s.recorder.state === 'inactive') continue;
        const end = window.movie.now();
        const seconds = s.source.context.currentTime - s.clock;
        await new Promise((resolve) => {
          s.recorder.onstop = resolve;
          s.recorder.stop();
        });
        const sample = new Blob(s.chunks, { type: s.recorder.mimeType });
        const b64 = await new Promise((resolve) => {
          const f = new FileReader();
          f.onload = () => resolve(f.result.split(',')[1]);
          f.readAsDataURL(sample);
        });
        records.push({
          start: s.begin,
          end,
          rate: s.rate,
          nodes: [...s.nodes],
          seconds,
          loadDriftMs: s.loadDriftMs,
          inputDriftMs: s.inputDriftMs,
          b64,
        });
      }
      return records;
    });
    for (const [i, b] of buses.entries()) {
      writeFileSync(out + '/sound-' + i + '.webm', Buffer.from(b.b64, 'base64'));
      delete b.b64;
    }
    console.log('Game buses', buses);
    const video = page.video();
    await context.close();
    renameSync(await video.path(), out + '/source.webm');
    writeFileSync(out + '/timing.json', JSON.stringify({ stop, buses, cuts }, null, 2));
    assert.equal(buses.length, 1, 'Expected one local game output from Godot');
  };
}
