// Low-latency ring-buffered PCM audio processor for RG35XX Pro Simulator.
class RGPcmProcessor extends AudioWorkletProcessor {
  constructor() {
    super();
    this.capacity = 16384;
    this.ring = new Float32Array(this.capacity);
    this.readIdx = 0;
    this.writeIdx = 0;
    this.buffered = 0;
    this.lastSample = 0;

    this.port.onmessage = (event) => {
      const msg = event.data;
      if (msg && msg.type === 'clear') {
        this.readIdx = 0;
        this.writeIdx = 0;
        this.buffered = 0;
        this.lastSample = 0;
        return;
      }
      if (!(msg instanceof Float32Array)) return;
      for (let i = 0; i < msg.length; i++) {
        if (this.buffered >= this.capacity - 1) {
          // Drop oldest sample to prevent latency drift.
          this.readIdx = (this.readIdx + 1) % this.capacity;
          this.buffered--;
        }
        this.ring[this.writeIdx] = msg[i];
        this.writeIdx = (this.writeIdx + 1) % this.capacity;
        this.buffered++;
      }
    };
  }

  process(_inputs, outputs) {
    const out = outputs[0];
    if (!out || out.length === 0) return true;
    const ch0 = out[0];
    const ch1 = out.length > 1 ? out[1] : null;

    for (let i = 0; i < ch0.length; i++) {
      let s;
      if (this.buffered > 0) {
        s = this.ring[this.readIdx];
        this.readIdx = (this.readIdx + 1) % this.capacity;
        this.buffered--;
        this.lastSample = s;
      } else {
        // Gentle exponential decay on underrun to avoid clicks/pops.
        this.lastSample *= 0.92;
        s = this.lastSample;
      }
      ch0[i] = s;
      if (ch1) ch1[i] = s;
    }
    return true;
  }
}

registerProcessor('rg-pcm-processor', RGPcmProcessor);
