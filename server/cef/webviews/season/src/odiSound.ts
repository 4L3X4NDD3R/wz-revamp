// Synthesized retro computer sounds for the ODI terminal (Web Audio, no asset files).

let ctx: AudioContext | null = null;
let master: GainNode | null = null;
let noiseBuffer: AudioBuffer | null = null;
let muted = readMuted();
let lastTick = 0;
let lastKey = 0;

const listeners = new Set<() => void>();

function readMuted(): boolean {
  try {
    return window.localStorage.getItem("odi:muted") === "1";
  } catch {
    return false;
  }
}

function audio(): AudioContext | null {
  if (muted) return null;
  try {
    if (!ctx) {
      ctx = new AudioContext();
      master = ctx.createGain();
      master.gain.value = 0.32;
      master.connect(ctx.destination);
      console.info(`[odiSound] AudioContext created, state=${ctx.state}`);
      ctx.onstatechange = () => console.info(`[odiSound] AudioContext state=${ctx?.state}`);
      noiseBuffer = ctx.createBuffer(1, ctx.sampleRate * 0.5, ctx.sampleRate);
      const data = noiseBuffer.getChannelData(0);
      for (let i = 0; i < data.length; i++) data[i] = Math.random() * 2 - 1;
    }
    if (ctx.state === "suspended") void ctx.resume();
    return ctx;
  } catch {
    return null;
  }
}

function envelope(gain: GainNode, t: number, peak: number, attack: number, release: number) {
  gain.gain.setValueAtTime(0.0001, t);
  gain.gain.exponentialRampToValueAtTime(peak, t + attack);
  gain.gain.exponentialRampToValueAtTime(0.0001, t + attack + release);
}

function tone(freq: number, dur: number, opts: { type?: OscillatorType; peak?: number; delay?: number; to?: number } = {}) {
  const ac = audio();
  if (!ac || !master) return;
  const t = ac.currentTime + (opts.delay ?? 0);
  const osc = ac.createOscillator();
  const gain = ac.createGain();
  osc.type = opts.type ?? "square";
  osc.frequency.setValueAtTime(freq, t);
  if (opts.to) osc.frequency.exponentialRampToValueAtTime(opts.to, t + dur);
  envelope(gain, t, opts.peak ?? 0.12, 0.004, dur);
  osc.connect(gain).connect(master);
  osc.start(t);
  osc.stop(t + dur + 0.05);
}

function noise(dur: number, opts: { freq?: number; q?: number; peak?: number; delay?: number } = {}) {
  const ac = audio();
  if (!ac || !master || !noiseBuffer) return;
  const t = ac.currentTime + (opts.delay ?? 0);
  const src = ac.createBufferSource();
  src.buffer = noiseBuffer;
  src.playbackRate.value = 0.8 + Math.random() * 0.4;
  const filter = ac.createBiquadFilter();
  filter.type = "bandpass";
  filter.frequency.value = opts.freq ?? 3000;
  filter.Q.value = opts.q ?? 1.2;
  const gain = ac.createGain();
  envelope(gain, t, opts.peak ?? 0.3, 0.002, dur);
  src.connect(filter).connect(gain).connect(master);
  src.start(t, Math.random() * 0.4);
  src.stop(t + dur + 0.05);
}

export const odiSound = {
  /** Mechanical key press (console typing). */
  key() {
    const now = performance.now();
    if (now - lastKey < 18) return;
    lastKey = now;
    noise(0.03, { freq: 2600 + Math.random() * 1600, q: 2, peak: 0.35 });
    noise(0.02, { freq: 700, q: 1, peak: 0.12, delay: 0.012 });
  },

  /** Heavier key for Enter. */
  enter() {
    noise(0.05, { freq: 1400, q: 1.5, peak: 0.45 });
    noise(0.04, { freq: 400, q: 1, peak: 0.2, delay: 0.02 });
  },

  /** Text being printed on screen; throttled so long documents stay pleasant. */
  typeTick() {
    const now = performance.now();
    if (now - lastTick < 34) return;
    lastTick = now;
    noise(0.018, { freq: 3200 + Math.random() * 2400, q: 3, peak: 0.16 });
  },

  select() {
    tone(1250, 0.025, { peak: 0.05 });
  },

  windowOpen() {
    tone(620, 0.04, { peak: 0.07 });
    tone(930, 0.05, { peak: 0.07, delay: 0.045 });
  },

  windowClose() {
    tone(880, 0.04, { peak: 0.06 });
    tone(470, 0.06, { peak: 0.06, delay: 0.04 });
  },

  /** Hard drive seek while a document is being fetched. */
  seek() {
    for (let i = 0; i < 5; i++) {
      noise(0.012, { freq: 1800 + Math.random() * 2500, q: 4, peak: 0.12, delay: i * (0.04 + Math.random() * 0.05) });
    }
  },

  granted() {
    [523, 659, 784, 1046].forEach((f, i) => tone(f, 0.09, { peak: 0.08, delay: i * 0.075 }));
  },

  denied() {
    tone(140, 0.32, { type: "sawtooth", peak: 0.1 });
    tone(110, 0.32, { type: "sawtooth", peak: 0.08, delay: 0.02 });
  },

  /** BIOS POST beep. */
  post() {
    tone(1000, 0.14, { peak: 0.08 });
  },

  bootLine() {
    noise(0.015, { freq: 2200 + Math.random() * 2000, q: 3, peak: 0.12 });
  },

  powerOn() {
    tone(60, 0.5, { type: "sine", peak: 0.18, to: 120 });
    noise(0.25, { freq: 6000, q: 0.6, peak: 0.08 });
  },

  powerOff() {
    tone(900, 0.24, { type: "sine", peak: 0.12, to: 40 });
    noise(0.12, { freq: 5000, q: 0.5, peak: 0.08 });
  },

  isMuted() {
    return muted;
  },

  setMuted(value: boolean) {
    muted = value;
    try {
      window.localStorage.setItem("odi:muted", value ? "1" : "0");
    } catch {
      /* storage unavailable */
    }
    listeners.forEach((l) => l());
  },

  subscribe(listener: () => void) {
    listeners.add(listener);
    return () => {
      listeners.delete(listener);
    };
  },
};

/** CEF may start the context suspended until the first input. */
export function unlockOdiAudio() {
  if (ctx && ctx.state === "suspended") void ctx.resume();
}
