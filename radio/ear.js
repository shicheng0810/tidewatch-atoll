/* Keep the capture gate on the audio thread. Only active turns can leave it.
 * Use a weighted box average, since some devices ignore the requested rate. */
class Ear extends AudioWorkletProcessor {
  constructor(options) {
    super();
    this.generation = 0;
    const hz = options.processorOptions?.hz === 24000 ? 24000 : 16000;
    this.ratio = sampleRate / hz;
    this.length = hz / 50;
    this.clear();
    this.port.onmessage = ({ data }) => {
      this.generation = data;
      this.clear();
    };
  }
  clear() {
    this.pcm = new Int16Array(this.length);
    this.n = 0;
    this.sum = 0;
    this.count = 0;
  }
  process(inputs) {
    const channel = inputs[0]?.[0];
    if (this.generation && channel) {
      for (const x of channel) {
        let weight = 1;
        while (weight > 1e-7) {
          const step = Math.min(weight, this.ratio - this.count);
          this.sum += x * step;
          this.count += step;
          weight -= step;
          if (this.count > this.ratio - 1e-7) {
            this.pcm[this.n++] = Math.round(32767 * Math.max(-1, Math.min(1, this.sum / this.ratio)));
            this.count = this.sum = 0;
            if (this.n === this.pcm.length) {
              this.port.postMessage({ generation: this.generation, pcm: this.pcm }, [this.pcm.buffer]);
              this.pcm = new Int16Array(this.length);
              this.n = 0;
            }
          }
        }
      }
    }
    // No monitoring. The speaker never plays samples from the microphone.
    return true;
  }
}
registerProcessor('tidewatch-ear', Ear);
