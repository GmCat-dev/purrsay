// Sends raw microphone samples to the page in small batches.
class Rec extends AudioWorkletProcessor {
  constructor() {
    super(); this.buf = []; this.n = 0;
    this.port.onmessage = () => { this.flush(); this.port.postMessage('done'); };
  }
  flush() {
    if (!this.n) return;
    const out = new Float32Array(this.n); let o = 0;
    for (const b of this.buf) { out.set(b, o); o += b.length; }
    this.port.postMessage(out, [out.buffer]);
    this.buf = []; this.n = 0;
  }
  process(inputs) {
    const ch = inputs[0] && inputs[0][0];
    if (ch) {
      this.buf.push(new Float32Array(ch));
      this.n += ch.length;
      if (this.n >= 4096) {
        const out = new Float32Array(this.n); let o = 0;
        for (const b of this.buf) { out.set(b, o); o += b.length; }
        this.port.postMessage(out, [out.buffer]);
        this.buf = []; this.n = 0;
      }
    }
    return true;
  }
}
registerProcessor('rec', Rec);
