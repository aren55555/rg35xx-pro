/**
 * Web Audio API chiptune synthesizer matching internal/audio/synth.go on the RG35XX Pro:
 * built-in tracks, built-in + custom SFX cues, voice_* cues, and continuous dual-oscillator SynthLab.
 */

export interface SongDef {
  bpm: number;
  bass?: number[];
  lead?: number[];
  pad?: number[];
  arp?: number[];
  style?: string;
  hihat_step?: number;
}

export interface SFXStep {
  wave?: string;
  freq0?: number;
  freq1?: number;
  dur?: number;
  vol?: number;
  delay?: number;
  notes?: number[];
  gap?: number;
}

export interface SampleDef {
  path: string;
  start_ms?: number;
  end_ms?: number;
  gain?: number;
  exclusive?: boolean;
}

export interface SynthLabSpec {
  enabled: boolean;
  wave1?: string;
  freq1?: number;
  wave2?: string;
  freq2?: number;
  phase2?: number;
  op?: string;
  gain?: number;
}

export interface EngineSynthSpec {
  enabled: boolean;
  engine?: string;
  rpm?: number;
  throttle?: number;
  boost?: number;
  bov?: number;
  pop?: number;
  limiter?: boolean;
  cranking?: boolean;
  gain?: number;
}

export interface AudioBank {
  songs?: Record<string, SongDef>;
  sfx?: Record<string, SFXStep[]>;
  samples?: Record<string, SampleDef>;
  synth_lab?: SynthLabSpec;
  engine_synth?: EngineSynthSpec;
}

interface DecodedWAV {
  sampleRate: number;
  pcm: Float32Array;
}

interface RegisteredSample {
  path: string;
  startSec: number;
  durSec: number; // 0 = play to end
  gain: number;
  exclusive: boolean;
}

function decodeMuLaw(u: number): number {
  const inv = ~u & 0xff;
  const sign = inv & 0x80;
  const exponent = (inv >> 4) & 0x07;
  const mantissa = inv & 0x0f;
  const sample = (((mantissa << 3) + 0x84) << exponent) - 0x84;
  return (sign !== 0 ? -sample : sample) / 32768;
}

/**
 * Decodes RIFF/WAVE (16-bit PCM format=1 or 8-bit ITU G.711 mu-law format=7)
 * into mono float32 PCM — mirrors internal/audio/samples.go so mu-law speech
 * atlases work identically across Chrome, Safari, iOS, and Firefox.
 */
function decodeWAV(raw: Uint8Array): DecodedWAV | null {
  if (raw.byteLength < 12) return null;
  const view = new DataView(raw.buffer, raw.byteOffset, raw.byteLength);
  const tag = (off: number) =>
    String.fromCharCode(raw[off], raw[off + 1], raw[off + 2], raw[off + 3]);
  if (tag(0) !== "RIFF" || tag(8) !== "WAVE") return null;

  let hasFmt = false;
  let audioFormat = 0;
  let channels = 0;
  let sampleRate = 0;
  let bitsPerSample = 0;
  let dataStart = 0;
  let dataLen = 0;

  let off = 12;
  while (off + 8 <= raw.byteLength) {
    const id = tag(off);
    const size = view.getUint32(off + 4, true);
    off += 8;
    if (off + size > raw.byteLength) break;
    if (id === "fmt " && size >= 16) {
      audioFormat = view.getUint16(off, true);
      channels = view.getUint16(off + 2, true);
      sampleRate = view.getUint32(off + 4, true);
      bitsPerSample = view.getUint16(off + 14, true);
      hasFmt = true;
    } else if (id === "data") {
      dataStart = off;
      dataLen = size;
    }
    off += size + (size % 2);
  }

  if (!hasFmt || dataLen <= 0 || channels < 1 || channels > 2 || sampleRate <= 0) {
    return null;
  }

  if (audioFormat === 1 && bitsPerSample === 16) {
    const frameBytes = channels * 2;
    const frames = Math.floor(dataLen / frameBytes);
    const pcm = new Float32Array(frames);
    for (let i = 0; i < frames; i++) {
      const base = dataStart + i * frameBytes;
      const s0 = view.getInt16(base, true);
      if (channels === 1) {
        pcm[i] = s0 / 32768;
      } else {
        const s1 = view.getInt16(base + 2, true);
        pcm[i] = (s0 + s1) / 65536;
      }
    }
    return { sampleRate, pcm };
  }

  if (audioFormat === 7 && bitsPerSample === 8) {
    const frames = Math.floor(dataLen / channels);
    const pcm = new Float32Array(frames);
    for (let i = 0; i < frames; i++) {
      const base = dataStart + i * channels;
      const s0 = decodeMuLaw(raw[base]);
      if (channels === 1) {
        pcm[i] = s0;
      } else {
        const s1 = decodeMuLaw(raw[base + 1]);
        pcm[i] = (s0 + s1) * 0.5;
      }
    }
    return { sampleRate, pcm };
  }

  return null;
}

const DEFAULT_SONGS: Record<string, SongDef> = {
  title: {
    bpm: 120,
    bass: [48, 0, 55, 0, 48, 0, 55, 0, 45, 0, 52, 0, 45, 0, 52, 0, 41, 0, 48, 0, 41, 0, 48, 0, 43, 0, 50, 0, 43, 0, 47, 0],
    lead: [72, 0, 76, 0, 79, 0, 76, 0, 72, 0, 76, 0, 81, 0, 79, 0, 77, 0, 76, 0, 74, 0, 72, 0, 74, 0, 0, 0, 71, 0, 0, 0],
  },
  climb: {
    bpm: 140,
    bass: [45, 0, 45, 0, 52, 0, 45, 0, 43, 0, 43, 0, 50, 0, 43, 0, 41, 0, 41, 0, 48, 0, 41, 0, 40, 0, 40, 0, 47, 0, 44, 0],
    lead: [69, 0, 72, 0, 76, 0, 74, 72, 71, 0, 67, 0, 71, 74, 0, 0, 69, 0, 72, 0, 77, 0, 76, 74, 72, 0, 71, 0, 68, 0, 0, 0],
  },
  boss: {
    bpm: 170,
    bass: [38, 38, 50, 38, 38, 50, 38, 50, 36, 36, 48, 36, 36, 48, 36, 48, 34, 34, 46, 34, 34, 46, 34, 46, 33, 33, 45, 33, 40, 40, 45, 44],
    lead: [62, 0, 65, 0, 69, 0, 68, 69, 0, 0, 67, 65, 64, 0, 0, 0, 62, 0, 65, 0, 70, 0, 69, 67, 65, 0, 64, 0, 61, 0, 0, 0],
    hihat_step: 2,
  },
  win: {
    bpm: 132,
    bass: [48, 0, 55, 0, 48, 0, 55, 0, 53, 0, 60, 0, 53, 0, 60, 0, 55, 0, 62, 0, 55, 0, 62, 0, 48, 0, 55, 0, 48, 0, 0, 0],
    lead: [72, 76, 79, 84, 0, 79, 84, 0, 77, 81, 84, 89, 0, 84, 89, 0, 79, 83, 86, 91, 0, 86, 91, 0, 84, 0, 84, 0, 84, 0, 0, 0],
  },
  hub: {
    bpm: 122,
    bass: [48, 0, 55, 0, 48, 0, 55, 0, 53, 0, 60, 0, 55, 0, 62, 0, 48, 0, 55, 0, 48, 0, 55, 0, 50, 0, 57, 0, 55, 0, 0, 0],
    lead: [72, 76, 79, 0, 84, 0, 79, 0, 77, 81, 84, 0, 79, 0, 0, 0, 72, 76, 79, 0, 84, 0, 86, 0, 84, 0, 0, 0, 79, 0, 0, 0],
  },
};

const POPSTAR_TUNES = [
  [72, 74, 76, 79, 76],
  [79, 77, 76, 74, 72, 74],
  [67, 72, 74, 76, 74, 72],
  [76, 76, 79, 81, 79, 76],
  [72, 79, 77, 76, 72],
];

function midiHz(n: number): number {
  return 440 * Math.pow(2, (n - 69) / 12);
}

function toOscType(name?: string): OscillatorType {
  switch ((name || "").toLowerCase().trim()) {
    case "triangle":
      return "triangle";
    case "sawtooth":
    case "saw":
      return "sawtooth";
    case "sine":
      return "sine";
    default:
      return "square";
  }
}

export class WebChiptuneSynth {
  private ctx: AudioContext | null = null;
  private master: GainNode | null = null;
  private noiseBuf: AudioBuffer | null = null;
  private muted = false;
  private userMuted = false;
  private track = "none";
  private step = 0;
  private nextNoteTime = 0;
  private timerId: number | null = null;
  private lastPlay = new Map<string, number>();
  private customSongs = new Map<string, SongDef>();
  private customSFX = new Map<string, SFXStep[]>();
  private assetFiles = new Map<string, Uint8Array>();
  private decodedWavs = new Map<string, DecodedWAV>();
  private audioBuffers = new Map<string, AudioBuffer>();
  private customSamples = new Map<string, RegisteredSample>();
  private activeExclusiveSources = new Set<AudioBufferSourceNode>();
  private userUnlocked = false;

  // Continuous dual-oscillator SynthLab nodes (for Wave Lab)
  private labOsc1: OscillatorNode | null = null;
  private labOsc2: OscillatorNode | null = null;
  private labGain1: GainNode | null = null;
  private labGain2: GainNode | null = null;
  private labDelay2: DelayNode | null = null;
  private labMaster: GainNode | null = null;
  private labSpec: SynthLabSpec | null = null;

  // Continuous physically-modeled 4-engine synthesizer (for Engine Lab)
  private engNode: ScriptProcessorNode | null = null;
  private engSpec: EngineSynthSpec | null = null;
  private engDsp: EngineSynthDSP | null = null;

  private ensureContext(): AudioContext | null {
    if (typeof window === "undefined") return null;
    const AC = window.AudioContext || (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
    if (!AC) return null;
    if (!this.ctx) {
      this.ctx = new AC();
      this.master = this.ctx.createGain();
      this.master.gain.value = this.effectiveMuted() ? 0 : 0.75;
      this.master.connect(this.ctx.destination);

      // 8-bit stepped noise buffer
      const sr = this.ctx.sampleRate;
      const buf = this.ctx.createBuffer(1, sr, sr);
      const data = buf.getChannelData(0);
      let v = 0;
      for (let i = 0; i < sr; i++) {
        if (i % 4 === 0) v = Math.random() * 2 - 1;
        data[i] = v;
      }
      this.noiseBuf = buf;
    }
    return this.ctx;
  }

  unlock() {
    this.userUnlocked = true;
    const ctx = this.ensureContext();
    if (!ctx) return;
    if (ctx.state === "suspended") {
      void ctx.resume();
    }
    if (this.labSpec?.enabled) {
      this.applySynthLab(this.labSpec);
    }
    if (this.engSpec?.enabled) {
      this.applyEngineSynth(this.engSpec);
    }
  }

  isUnlocked(): boolean {
    return this.userUnlocked || (this.ctx !== null && this.ctx.state === "running");
  }

  /** Provides extracted cartridge files (e.g. assets/numbers.wav) for WAV sample playback. */
  setAssetFiles(files: Map<string, Uint8Array>) {
    this.assetFiles = files;
    this.decodedWavs.clear();
    this.audioBuffers.clear();
  }

  setGameMuted(m: boolean) {
    this.muted = m;
    this.syncMasterGain();
  }

  setUserMuted(m: boolean) {
    this.userMuted = m;
    this.syncMasterGain();
  }

  isUserMuted(): boolean {
    return this.userMuted;
  }

  private effectiveMuted(): boolean {
    return this.muted || this.userMuted;
  }

  private syncMasterGain() {
    if (!this.ctx || !this.master) return;
    this.master.gain.setTargetAtTime(this.effectiveMuted() ? 0 : 0.75, this.ctx.currentTime, 0.015);
  }

  reset() {
    this.customSongs.clear();
    this.customSFX.clear();
    this.customSamples.clear();
    this.lastPlay.clear();
    this.stopExclusiveSamples();
    this.setTrack("none");
    this.stopSynthLab();
    this.stopEngineSynth();
  }

  close() {
    this.reset();
    if (this.timerId !== null) {
      window.clearInterval(this.timerId);
      this.timerId = null;
    }
    if (this.ctx) {
      void this.ctx.close();
      this.ctx = null;
      this.master = null;
      this.noiseBuf = null;
      this.audioBuffers.clear();
    }
  }

  registerBank(bank: AudioBank | null | undefined) {
    if (!bank) return;
    if (bank.songs) {
      for (const [k, v] of Object.entries(bank.songs)) {
        if (k && k !== "none") this.customSongs.set(k, v);
      }
    }
    if (bank.sfx) {
      for (const [k, v] of Object.entries(bank.sfx)) {
        if (k && Array.isArray(v) && v.length > 0) this.customSFX.set(k, v);
      }
    }
    if (bank.samples) {
      for (const [k, def] of Object.entries(bank.samples)) {
        if (!k || !def?.path) continue;
        const rel = def.path.replace(/^\.\//, "").trim();
        const startSec = Math.max(0, (def.start_ms ?? 0) / 1000);
        const endSec = (def.end_ms ?? 0) / 1000;
        const durSec = endSec > startSec ? endSec - startSec : 0;
        const gain = Math.min(1.5, def.gain && def.gain > 0 ? def.gain : 0.95);
        this.customSamples.set(k, {
          path: rel,
          startSec,
          durSec,
          gain,
          exclusive: Boolean(def.exclusive),
        });
        // Eagerly decode & cache the WAV bytes so first cue triggers with zero latency
        this.ensureDecodedWav(rel);
      }
    }
    if (bank.synth_lab) {
      this.labSpec = bank.synth_lab;
      this.applySynthLab(bank.synth_lab);
    }
    if (bank.engine_synth) {
      this.engSpec = bank.engine_synth;
      this.applyEngineSynth(bank.engine_synth);
    }
  }

  setTrack(name: string) {
    const next = name || "none";
    if (next === this.track) return;
    this.track = next;
    this.step = 0;

    if (this.timerId !== null) {
      window.clearInterval(this.timerId);
      this.timerId = null;
    }
    if (next === "none") return;

    const ctx = this.ensureContext();
    if (ctx) {
      this.nextNoteTime = ctx.currentTime + 0.04;
    }
    this.timerId = window.setInterval(() => this.pumpMusic(), 45);
  }

  private pumpMusic() {
    if (!this.ctx || !this.master || this.ctx.state !== "running" || this.track === "none") return;
    const song = this.customSongs.get(this.track) ?? DEFAULT_SONGS[this.track];
    if (!song) return;
    const lead = song.lead ?? [];
    const bass = song.bass ?? [];
    const pad = song.pad ?? [];
    const arp = song.arp ?? [];
    if (lead.length === 0 && bass.length === 0 && pad.length === 0 && arp.length === 0) return;

    const bpm = song.bpm > 0 ? song.bpm : 120;
    const stepDur = 60 / bpm / 2;
    const isSpace = (song.style ?? "").toLowerCase().trim() === "space";
    const horizon = this.ctx.currentTime + 0.14;
    if (this.nextNoteTime < this.ctx.currentTime - stepDur) {
      this.nextNoteTime = this.ctx.currentTime + 0.02;
    }

    while (this.nextNoteTime < horizon) {
      const t = this.nextNoteTime;
      if (isSpace) {
        this.scheduleSpaceStep(lead, bass, pad, arp, song.hihat_step ?? 0, stepDur, t);
      } else {
        if (lead.length > 0) {
          const n = lead[this.step % lead.length];
          if (n > 0) this.scheduleNote(midiHz(n), stepDur * 0.88, "square", 0.05 * 0.5, t);
        }
        if (bass.length > 0) {
          const n = bass[this.step % bass.length];
          if (n > 0) this.scheduleNote(midiHz(n), stepDur * 0.92, "triangle", 0.12 * 0.5, t);
        }
        if (song.hihat_step && song.hihat_step > 0 && this.step % song.hihat_step === 0) {
          this.scheduleNoise(0.04, 0.05 * 0.5, 6000, 0, t);
        }
      }
      this.nextNoteTime += stepDur;
      this.step++;
    }
  }

  private scheduleSpaceVoice(
    freq: number,
    dur: number,
    type: OscillatorType,
    vol: number,
    startTime: number,
    filt0 = 0,
    filt1 = 0,
    softAttack = false
  ) {
    if (!this.ctx || !this.master) return;
    const osc = this.ctx.createOscillator();
    osc.type = type;
    osc.frequency.setValueAtTime(Math.max(20, freq), startTime);

    const g = this.ctx.createGain();
    if (softAttack) {
      g.gain.setValueAtTime(0.0001, startTime);
      g.gain.linearRampToValueAtTime(Math.max(0.0002, vol), startTime + Math.min(0.04, dur * 0.25));
      g.gain.setValueAtTime(Math.max(0.0002, vol), startTime + dur * 0.7);
      g.gain.linearRampToValueAtTime(0.0001, startTime + dur);
    } else {
      g.gain.setValueAtTime(Math.max(0.0002, vol), startTime);
      g.gain.exponentialRampToValueAtTime(0.0001, startTime + dur);
    }

    if (filt0 > 0) {
      const f = this.ctx.createBiquadFilter();
      f.type = "lowpass";
      f.frequency.setValueAtTime(Math.max(60, filt0), startTime);
      if (filt1 > 0) {
        f.frequency.exponentialRampToValueAtTime(Math.max(60, filt1), startTime + dur);
      }
      osc.connect(f);
      f.connect(g);
    } else {
      osc.connect(g);
    }
    g.connect(this.master);
    osc.start(startTime);
    osc.stop(startTime + dur + 0.015);
  }

  private scheduleSpaceStep(
    lead: number[],
    bass: number[],
    pad: number[],
    arp: number[],
    hihatStep: number,
    stepDur: number,
    t: number
  ) {
    const mg = 0.5;
    if (lead.length > 0) {
      const n = lead[this.step % lead.length];
      if (n > 0) {
        const f = midiHz(n);
        this.scheduleSpaceVoice(f, stepDur * 1.55, "triangle", 0.11 * mg, t, 3400, 0, true);
        this.scheduleSpaceVoice(f * 2, stepDur * 1.25, "sine", 0.032 * mg, t);
        // Dotted-eighth space tape-echo taps
        this.scheduleSpaceVoice(f, stepDur * 1.35, "sine", 0.048 * mg, t + stepDur * 1.5, 2200, 0, true);
        this.scheduleSpaceVoice(f, stepDur * 1.15, "sine", 0.022 * mg, t + stepDur * 3.0, 1400, 0, true);
      }
    }
    if (bass.length > 0) {
      const n = bass[this.step % bass.length];
      if (n > 0) {
        const f = midiHz(n);
        this.scheduleSpaceVoice(f, stepDur * 1.15, "sawtooth", 0.095 * mg, t, 680, 210, false);
        this.scheduleSpaceVoice(f, stepDur * 1.1, "sine", 0.11 * mg, t, 0, 0, true);
      }
    }
    if (pad.length > 0) {
      const n = pad[this.step % pad.length];
      if (n > 0) {
        const f = midiHz(n);
        this.scheduleSpaceVoice(f, stepDur * 4.2, "sine", 0.068 * mg, t, 0, 0, true);
        this.scheduleSpaceVoice(f * 1.0045, stepDur * 4.2, "triangle", 0.042 * mg, t, 1350, 0, true);
      }
    }
    if (arp.length > 0) {
      const n = arp[this.step % arp.length];
      if (n > 0) {
        const f = midiHz(n);
        this.scheduleSpaceVoice(f, stepDur * 1.15, "sine", 0.044 * mg, t);
        this.scheduleSpaceVoice(f, stepDur * 0.95, "sine", 0.018 * mg, t + stepDur * 1.5);
      }
    }
    if (hihatStep > 0 && this.step % hihatStep === 0) {
      this.scheduleNoise(0.032, 0.026 * mg, 7200, 2800, t);
    }
  }

  play(name: string) {
    if (!name || this.effectiveMuted()) return;
    const ctx = this.ensureContext();
    if (!ctx) return;
    if (ctx.state !== "running") {
      if (!this.userUnlocked) return;
      void ctx.resume();
    }

    const now = ctx.currentTime;
    const prev = this.lastPlay.get(name);
    if (prev !== undefined && now - prev < 0.045) return;
    this.lastPlay.set(name, now);

    const sample = this.customSamples.get(name);
    if (sample) {
      this.playSample(sample, now);
      return;
    }

    const custom = this.customSFX.get(name);
    if (custom) {
      this.playCustomSFX(custom, now);
      return;
    }

    if (name.startsWith("voice_")) {
      this.playVoice(name.slice(6), now);
      return;
    }

    switch (name) {
      case "jump":
        this.scheduleTone(300, 0.12, "square", 0.06, 620, now);
        break;
      case "djump":
        this.scheduleTone(480, 0.14, "square", 0.06, 980, now);
        break;
      case "punch":
        this.scheduleNoise(0.08, 0.3, 1400, 300, now);
        break;
      case "swish":
        this.scheduleNoise(0.12, 0.2, 3500, 700, now);
        break;
      case "sword":
        this.scheduleTone(900, 0.18, "square", 0.06, 1900, now);
        this.scheduleNoise(0.12, 0.12, 5000, 1500, now);
        break;
      case "gun":
        this.scheduleNoise(0.05, 0.2, 2600, 500, now);
        this.scheduleTone(170, 0.04, "square", 0.05, 80, now);
        break;
      case "rocket":
        this.scheduleNoise(0.35, 0.22, 500, 2200, now);
        break;
      case "boom":
        this.scheduleNoise(0.7, 0.5, 900, 60, now);
        this.scheduleTone(90, 0.45, "triangle", 0.35, 30, now);
        break;
      case "fart":
        this.scheduleTone(90 + Math.random() * 40, 0.8, "square", 0.1, 45 + Math.random() * 15, now);
        this.scheduleNoise(0.6, 0.05, 400, 150, now);
        break;
      case "laser":
        this.scheduleTone(1500, 0.2, "square", 0.05, 180, now);
        break;
      case "hurt":
        this.scheduleTone(240, 0.18, "square", 0.1, 110, now);
        break;
      case "coin":
        this.scheduleTone(988, 0.07, "square", 0.05, 0, now);
        this.scheduleTone(1319, 0.14, "square", 0.05, 0, now + 0.07);
        break;
      case "diamond":
        this.scheduleSeq([84, 88, 91, 96], 0.12, "square", 0.05, 0.05, now);
        break;
      case "heart":
        this.scheduleSeq([72, 76, 79, 84], 0.12, "triangle", 0.12, 0.06, now);
        break;
      case "pickup":
        this.scheduleSeq([67, 72, 76, 79], 0.1, "square", 0.07, 0.05, now);
        break;
      case "enemyDie":
        this.scheduleNoise(0.2, 0.2, 2000, 200, now);
        this.scheduleTone(500, 0.2, "square", 0.06, 120, now);
        break;
      case "ko":
        this.scheduleSeq([69, 66, 63, 57], 0.18, "square", 0.08, 0.12, now);
        break;
      case "roar":
        this.scheduleNoise(1.2, 0.4, 350, 90, now);
        this.scheduleTone(80, 1.1, "sawtooth", 0.12, 45, now);
        break;
      case "clear":
        this.scheduleSeq([72, 76, 79, 84, 79, 84], 0.22, "square", 0.07, 0.11, now);
        break;
      case "breath":
        this.scheduleNoise(1.6, 0.25, 1200, 300, now);
        break;
      case "freeze":
        this.scheduleTone(1800, 0.3, "triangle", 0.05, 2600, now);
        break;
      case "zap":
        this.scheduleTone(220, 1.4, "sawtooth", 0.05, 160, now);
        this.scheduleTone(330, 1.4, "square", 0.03, 240, now);
        break;
      case "stomp":
        this.scheduleTone(90, 0.3, "triangle", 0.35, 35, now);
        this.scheduleNoise(0.3, 0.3, 500, 80, now);
        break;
      case "select":
        this.scheduleTone(660, 0.08, "square", 0.07, 0, now);
        this.scheduleTone(990, 0.1, "square", 0.07, 0, now + 0.08);
        break;
      case "ui_launch":
        this.scheduleSeq([72, 76, 79, 84], 0.085, "triangle", 0.13, 0.055, now);
        this.scheduleTone(1046.5, 0.16, "square", 0.04, 0, now + 0.165);
        break;
      case "shoot":
        this.scheduleTone(600, 0.12, "square", 0.05, 300, now);
        break;
      case "crumble":
        this.scheduleNoise(0.4, 0.15, 800, 200, now);
        break;
      case "cash":
        this.scheduleTone(1568, 0.06, "square", 0.05, 0, now);
        this.scheduleTone(2093, 0.18, "square", 0.05, 0, now + 0.06);
        this.scheduleNoise(0.08, 0.1, 6000, 2000, now);
        break;
      case "jet":
        this.scheduleNoise(2.2, 0.18, 400, 2500, now);
        this.scheduleTone(220, 2.2, "sawtooth", 0.025, 110, now);
        break;
      case "win":
        this.scheduleSeq([72, 76, 79, 84, 88, 91, 96], 0.3, "square", 0.08, 0.13, now);
        break;
      case "click":
        this.scheduleTone(620, 0.04, "square", 0.09, 740, now);
        break;
    }
  }

  private playVoice(key: string, now: number) {
    switch (key) {
      case "goblin":
        [0, 0.1, 0.2].forEach((d, i) => this.scheduleTone(760 - i * 60, 0.07, "square", 0.07, 980 - i * 80, now + d));
        break;
      case "fairy":
        this.scheduleSeq([96, 100, 103, 108, 103, 108, 112], 0.08, "triangle", 0.07, 0.04, now);
        this.scheduleNoise(0.4, 0.03, 9000, 5000, now);
        break;
      case "popstar": {
        const tune = POPSTAR_TUNES[Math.floor(Math.random() * POPSTAR_TUNES.length)];
        tune.forEach((n, i) => this.scheduleTone(midiHz(n), 0.16, "triangle", 0.12, 0, now + i * 0.15));
        break;
      }
      case "dino":
        this.scheduleTone(300, 0.55, "sawtooth", 0.14, 110, now);
        this.scheduleNoise(0.5, 0.15, 900, 200, now);
        break;
      case "tree":
        this.scheduleTone(75, 0.7, "sawtooth", 0.16, 58, now);
        this.scheduleTone(60, 0.4, "sawtooth", 0.12, 50, now + 0.45);
        break;
      case "pie":
        this.scheduleNoise(0.3, 0.45, 2500, 200, now);
        this.scheduleTone(140, 0.15, "triangle", 0.3, 40, now);
        break;
      case "dog":
        [0, 0.24].forEach((d) => {
          this.scheduleTone(430, 0.14, "square", 0.09, 170, now + d);
          this.scheduleNoise(0.1, 0.15, 1500, 400, now + d);
        });
        break;
      case "block":
        [0, 0.16].forEach((d, i) => {
          this.scheduleTone(230 - i * 40, 0.12, "triangle", 0.35, 60, now + d);
          this.scheduleNoise(0.03, 0.25, 5000, 0, now + d);
        });
        break;
      case "poopy":
        this.play("fart");
        break;
      case "ghost":
        this.scheduleTone(280, 0.5, "sine", 0.12, 520, now);
        this.scheduleTone(520, 0.7, "sine", 0.12, 240, now + 0.45);
        break;
      case "beer":
        this.scheduleTone(110, 0.6, "sawtooth", 0.2, 80, now);
        this.scheduleNoise(0.5, 0.06, 600, 200, now);
        break;
      case "spider":
        [0, 0.14].forEach((d) => {
          this.scheduleNoise(0.1, 0.2, 9000, 1200, now + d);
          this.scheduleTone(1900, 0.08, "triangle", 0.06, 800, now + d);
        });
        break;
    }
  }

  private ensureDecodedWav(relPath: string): DecodedWAV | null {
    const cached = this.decodedWavs.get(relPath);
    if (cached) return cached;
    const raw = this.assetFiles.get(relPath);
    if (!raw) return null;
    const decoded = decodeWAV(raw);
    if (decoded) {
      this.decodedWavs.set(relPath, decoded);
    }
    return decoded;
  }

  private getAudioBufferForSample(relPath: string): AudioBuffer | null {
    if (!this.ctx) return null;
    const cached = this.audioBuffers.get(relPath);
    if (cached) return cached;
    const decoded = this.ensureDecodedWav(relPath);
    if (!decoded || decoded.pcm.length === 0) return null;
    const buf = this.ctx.createBuffer(1, decoded.pcm.length, decoded.sampleRate);
    buf.getChannelData(0).set(decoded.pcm);
    this.audioBuffers.set(relPath, buf);
    return buf;
  }

  private stopExclusiveSamples() {
    for (const src of this.activeExclusiveSources) {
      try {
        src.stop();
      } catch {
        // ignore already stopped
      }
      src.disconnect();
    }
    this.activeExclusiveSources.clear();
  }

  private playSample(sample: RegisteredSample, now: number) {
    if (!this.ctx || !this.master) return;
    const buf = this.getAudioBufferForSample(sample.path);
    if (!buf) return;
    if (sample.exclusive) {
      this.stopExclusiveSamples();
    }
    const offset = Math.max(0, Math.min(sample.startSec, buf.duration));
    const maxDur = Math.max(0, buf.duration - offset);
    const dur = sample.durSec > 0 ? Math.min(sample.durSec, maxDur) : maxDur;
    if (dur <= 0.001) return;

    const src = this.ctx.createBufferSource();
    src.buffer = buf;
    const g = this.ctx.createGain();
    g.gain.setValueAtTime(sample.gain, now);
    src.connect(g);
    g.connect(this.master);

    if (sample.exclusive) {
      this.activeExclusiveSources.add(src);
      src.onended = () => {
        this.activeExclusiveSources.delete(src);
        src.disconnect();
        g.disconnect();
      };
    } else {
      src.onended = () => {
        src.disconnect();
        g.disconnect();
      };
    }
    src.start(now, offset, dur);
  }

  private playCustomSFX(steps: SFXStep[], now: number) {
    for (const st of steps) {
      const dur = st.dur && st.dur > 0 ? st.dur : 0.1;
      const vol = st.vol && st.vol > 0 ? st.vol : 0.12;
      const delay = Math.max(0, st.delay ?? 0);
      if ((st.wave || "").toLowerCase() === "noise") {
        this.scheduleNoise(dur, vol, st.freq0 && st.freq0 > 0 ? st.freq0 : 4000, st.freq1 ?? 0, now + delay);
        continue;
      }
      const oscType = toOscType(st.wave);
      if (st.notes && st.notes.length > 0) {
        this.scheduleSeq(st.notes, dur, oscType, vol, Math.max(0, st.gap ?? 0), now + delay);
        continue;
      }
      this.scheduleTone(st.freq0 && st.freq0 > 0 ? st.freq0 : 440, dur, oscType, vol, st.freq1 ?? 0, now + delay);
    }
  }

  private scheduleNote(freq: number, dur: number, type: OscillatorType, vol: number, startTime: number) {
    if (!this.ctx || !this.master) return;
    const osc = this.ctx.createOscillator();
    const g = this.ctx.createGain();
    osc.type = type;
    osc.frequency.setValueAtTime(Math.max(20, freq), startTime);
    g.gain.setValueAtTime(0.0001, startTime);
    g.gain.linearRampToValueAtTime(vol, startTime + Math.min(0.008, dur * 0.2));
    g.gain.exponentialRampToValueAtTime(0.0001, startTime + dur);
    osc.connect(g);
    g.connect(this.master);
    osc.start(startTime);
    osc.stop(startTime + dur + 0.01);
  }

  private scheduleTone(
    f0: number,
    dur: number,
    type: OscillatorType,
    vol: number,
    f1: number,
    startTime: number
  ) {
    if (!this.ctx || !this.master) return;
    const osc = this.ctx.createOscillator();
    const g = this.ctx.createGain();
    osc.type = type;
    osc.frequency.setValueAtTime(Math.max(20, f0), startTime);
    if (f1 > 0) {
      osc.frequency.exponentialRampToValueAtTime(Math.max(20, f1), startTime + dur);
    }
    g.gain.setValueAtTime(Math.max(0.0001, vol), startTime);
    g.gain.exponentialRampToValueAtTime(0.0001, startTime + dur);
    osc.connect(g);
    g.connect(this.master);
    osc.start(startTime);
    osc.stop(startTime + dur + 0.01);
  }

  private scheduleSeq(
    notes: number[],
    dur: number,
    type: OscillatorType,
    vol: number,
    gap: number,
    startTime: number
  ) {
    notes.forEach((n, i) => {
      if (n > 0) this.scheduleTone(midiHz(n), dur, type, vol, 0, startTime + i * gap);
    });
  }

  private scheduleNoise(dur: number, vol: number, filt0: number, filt1: number, startTime: number) {
    if (!this.ctx || !this.master || !this.noiseBuf) return;
    const src = this.ctx.createBufferSource();
    src.buffer = this.noiseBuf;
    src.loop = true;

    const filter = this.ctx.createBiquadFilter();
    filter.type = "lowpass";
    filter.frequency.setValueAtTime(Math.max(40, filt0), startTime);
    if (filt1 > 0) {
      filter.frequency.exponentialRampToValueAtTime(Math.max(40, filt1), startTime + dur);
    }

    const g = this.ctx.createGain();
    g.gain.setValueAtTime(Math.max(0.0001, vol), startTime);
    g.gain.exponentialRampToValueAtTime(0.0001, startTime + dur);

    src.connect(filter);
    filter.connect(g);
    g.connect(this.master);
    src.start(startTime);
    src.stop(startTime + dur + 0.01);
  }

  private applySynthLab(spec: SynthLabSpec) {
    if (!spec.enabled) {
      if (this.labMaster && this.ctx) {
        this.labMaster.gain.setTargetAtTime(0, this.ctx.currentTime, 0.01);
      }
      return;
    }
    const ctx = this.ensureContext();
    if (!ctx || !this.master || ctx.state !== "running") return;

    if (!this.labOsc1 || !this.labOsc2 || !this.labGain1 || !this.labGain2 || !this.labDelay2 || !this.labMaster) {
      this.labMaster = ctx.createGain();
      this.labMaster.gain.value = 0;
      this.labMaster.connect(this.master);

      this.labOsc1 = ctx.createOscillator();
      this.labGain1 = ctx.createGain();
      this.labGain1.gain.value = 0.5;
      this.labOsc1.connect(this.labGain1);
      this.labGain1.connect(this.labMaster);

      this.labOsc2 = ctx.createOscillator();
      this.labDelay2 = ctx.createDelay(0.1);
      this.labGain2 = ctx.createGain();
      this.labGain2.gain.value = 0.5;
      this.labOsc2.connect(this.labDelay2);
      this.labDelay2.connect(this.labGain2);
      this.labGain2.connect(this.labMaster);

      const t0 = ctx.currentTime + 0.01;
      this.labOsc1.start(t0);
      this.labOsc2.start(t0);
    }

    const now = ctx.currentTime;
    const f1 = Math.max(40, Math.min(2000, spec.freq1 || 220));
    const f2 = Math.max(40, Math.min(2000, spec.freq2 || f1));
    const phaseFrac = (((spec.phase2 ?? 0) % 360) + 360) % 360 / 360;
    const delaySec = Math.min(0.095, phaseFrac / f2);
    const sub = (spec.op || "").toLowerCase().trim() === "sub";
    const gain = Math.min(0.6, spec.gain && spec.gain > 0 ? spec.gain : 0.34);

    this.labOsc1.type = toOscType(spec.wave1);
    this.labOsc2.type = toOscType(spec.wave2);
    this.labOsc1.frequency.setTargetAtTime(f1, now, 0.008);
    this.labOsc2.frequency.setTargetAtTime(f2, now, 0.008);
    this.labDelay2.delayTime.setTargetAtTime(delaySec, now, 0.008);
    this.labGain2.gain.setTargetAtTime(sub ? -0.5 : 0.5, now, 0.008);
    this.labMaster.gain.setTargetAtTime(gain, now, 0.012);
  }

  private stopSynthLab() {
    this.labSpec = null;
    try {
      this.labOsc1?.stop();
      this.labOsc2?.stop();
    } catch {
      // ignore already stopped
    }
    this.labOsc1?.disconnect();
    this.labOsc2?.disconnect();
    this.labGain1?.disconnect();
    this.labGain2?.disconnect();
    this.labDelay2?.disconnect();
    this.labMaster?.disconnect();
    this.labOsc1 = null;
    this.labOsc2 = null;
    this.labGain1 = null;
    this.labGain2 = null;
    this.labDelay2 = null;
    this.labMaster = null;
  }

  private applyEngineSynth(spec: EngineSynthSpec) {
    if (!this.engDsp) {
      this.engDsp = new EngineSynthDSP();
    }
    this.engDsp.configure(spec);
    if (!spec.enabled) {
      return;
    }
    const ctx = this.ensureContext();
    if (!ctx || !this.master || ctx.state !== "running") return;

    if (!this.engNode) {
      const node = ctx.createScriptProcessor(1024, 0, 1);
      const dsp = this.engDsp;
      const sr = ctx.sampleRate;
      node.onaudioprocess = (ev) => {
        const out = ev.outputBuffer.getChannelData(0);
        dsp.render(out, sr);
      };
      node.connect(this.master);
      this.engNode = node;
    }
  }

  private stopEngineSynth() {
    this.engSpec = null;
    if (this.engNode) {
      this.engNode.onaudioprocess = null;
      this.engNode.disconnect();
      this.engNode = null;
    }
    this.engDsp = null;
  }
}

interface SVFState {
  low: number;
  band: number;
}

function processSVF(f: SVFState, input: number, freq: number, q: number, dt: number): [number, number] {
  let c = 2 * Math.sin(Math.PI * Math.min(freq, 9000) * dt);
  if (c > 0.85) c = 0.85;
  const damp = 1 / Math.max(q, 0.5);
  f.low += c * f.band;
  const high = input - f.low - damp * f.band;
  f.band += c * high;
  return [f.low, f.band];
}

function wrapUnit(x: number): number {
  const r = x - Math.floor(x);
  return r < 0 ? r + 1 : r;
}

function cylPulse(d: number, sharpness: number, ring: number): number {
  const rise = 1 - Math.exp(-d * sharpness * 5.5);
  const decay = Math.exp(-d * sharpness);
  const osc = 0.68 + 0.32 * Math.sin(d * ring * 2 * Math.PI);
  return rise * decay * osc;
}

/**
 * Physically-modeled 7-engine DSP synthesizer mirroring internal/audio/engine.go.
 */
class EngineSynthDSP {
  private enabled = false;
  private kind: "i4" | "boxer" | "v6" | "v8" | "v10sc" | "w12" | "f1" = "i4";
  private targetRPM = 850;
  private curRPM = 850;
  private targetThr = 0;
  private curThr = 0;
  private targetBoost = 0;
  private curBoost = 0;
  private targetBOV = 0;
  private curBOV = 0;
  private targetPop = 0;
  private curPop = 0;
  private limiter = false;
  private cranking = false;
  private gainTarget = 0;
  private gainCur = 0;

  private crankPhase = 0;
  private turboPhase = 0;
  private mgukPhase = 0;
  private bovLfoPhase = 0;
  private limPhase = 0;
  private crankLfo = 0;
  private popEnv = 0;
  private popCooldown = 0;
  private rngState = 0x5eed1234;

  private bankL: SVFState = { low: 0, band: 0 };
  private bankR: SVFState = { low: 0, band: 0 };
  private formant: SVFState = { low: 0, band: 0 };
  private intakeSVF: SVFState = { low: 0, band: 0 };
  private bovSVF: SVFState = { low: 0, band: 0 };
  private popSVF: SVFState = { low: 0, band: 0 };
  private dcPrevIn = 0;
  private dcState = 0;

  configure(spec: EngineSynthSpec) {
    this.enabled = Boolean(spec.enabled);
    const e = (spec.engine || "i4").toLowerCase().trim();
    if (e === "boxer" || e === "wrx" || e === "sti" || e === "flat4") {
      this.kind = "boxer";
    } else if (e === "v6") {
      this.kind = "v6";
    } else if (e === "v8") {
      this.kind = "v8";
    } else if (e === "v10" || e === "v10sc" || e === "v10+sc") {
      this.kind = "v10sc";
    } else if (e === "w12" || e === "w12tt" || e === "veyron" || e === "bugatti") {
      this.kind = "w12";
    } else if (e === "f1" || e === "v6t" || e === "f1v6t") {
      this.kind = "f1";
    } else {
      this.kind = "i4";
    }
    if (!this.enabled) {
      this.gainTarget = 0;
      return;
    }
    const rpm = Math.max(0, Math.min(16000, spec.rpm ?? 850));
    this.targetRPM = rpm;
    if (this.curRPM <= 0 && rpm > 0) this.curRPM = rpm;
    this.targetThr = Math.max(0, Math.min(1, spec.throttle ?? 0));
    this.targetBoost = Math.max(0, Math.min(1, spec.boost ?? 0));
    this.targetBOV = Math.max(0, Math.min(1, spec.bov ?? 0));
    this.targetPop = Math.max(0, Math.min(1, spec.pop ?? 0));
    this.limiter = Boolean(spec.limiter);
    this.cranking = Boolean(spec.cranking);
    const g = spec.gain && spec.gain > 0 ? spec.gain : 0.48;
    this.gainTarget = Math.min(0.75, g);
  }

  private nextRand(): number {
    let x = this.rngState || 0x13579bdf;
    x ^= (x << 13) >>> 0;
    x ^= x >>> 17;
    x ^= (x << 5) >>> 0;
    this.rngState = x >>> 0;
    return (this.rngState & 0xffff) / 65535;
  }

  render(out: Float32Array, sampleRate: number) {
    const dt = 1 / Math.max(8000, sampleRate);
    const gainStep = dt / 0.006;
    const smooth = 1 - Math.exp(-dt / 0.014);
    const bovSmooth = 1 - Math.exp(-dt / 0.008);

    if (!this.enabled && this.gainCur <= 0) {
      out.fill(0);
      return;
    }

    for (let i = 0; i < out.length; i++) {
      if (this.gainCur < this.gainTarget) {
        this.gainCur = Math.min(this.gainTarget, this.gainCur + gainStep);
      } else if (this.gainCur > this.gainTarget) {
        this.gainCur = Math.max(this.gainTarget, this.gainCur - gainStep);
      }
      if (this.gainCur <= 0) {
        out[i] = 0;
        continue;
      }

      this.curRPM += (this.targetRPM - this.curRPM) * smooth;
      this.curThr += (this.targetThr - this.curThr) * smooth;
      this.curBoost += (this.targetBoost - this.curBoost) * smooth;
      this.curBOV += (this.targetBOV - this.curBOV) * bovSmooth;
      this.curPop += (this.targetPop - this.curPop) * smooth;

      const noise = this.nextRand() * 2 - 1;

      if (this.cranking) {
        this.crankLfo = wrapUnit(this.crankLfo + 4.8 * dt);
        const comp = 0.55 + 0.45 * Math.sin(this.crankLfo * 2 * Math.PI);
        this.turboPhase = wrapUnit(this.turboPhase + (215 + 35 * comp) * dt);
        this.crankPhase = wrapUnit(this.crankPhase + (48 + 12 * comp) * dt);
        const whir = Math.sin(this.turboPhase * 2 * Math.PI) * 0.22 + (2 * this.turboPhase - 1) * 0.1;
        const chug = Math.sin(this.crankPhase * 2 * Math.PI) * comp * 0.35;
        const [, air] = processSVF(this.intakeSVF, noise, 720, 1.4, dt);
        out[i] = Math.tanh((whir + chug + air * 0.14) * 1.6) * 0.85 * this.gainCur;
        continue;
      }

      const rpm = Math.max(0, this.curRPM);
      if (rpm < 120) {
        out[i] = 0;
        continue;
      }

      this.crankPhase = wrapUnit(this.crankPhase + (rpm / 120) * dt);
      const thr = this.curThr;
      const rpmNorm = Math.max(0, Math.min(1, (rpm - 650) / 7850));

      let ignGate = 1;
      if (this.limiter) {
        this.limPhase = wrapUnit(this.limPhase + (this.kind === "f1" ? 22 : 15.5) * dt);
        if (this.limPhase > 0.48) ignGate = 0.08;
      } else {
        this.limPhase = 0;
      }

      let exhaustMix = 0;
      let intakeMix = 0;

      if (this.kind === "i4") {
        const sharp = 10 + thr * 6 + rpmNorm * 4;
        const ring = 6 + thr * 4;
        let rawL =
          (cylPulse(wrapUnit(this.crankPhase), sharp, ring) * 1.0 +
            cylPulse(wrapUnit(this.crankPhase - 0.25), sharp, ring) * 0.96 +
            cylPulse(wrapUnit(this.crankPhase - 0.5), sharp, ring) * 1.03 +
            cylPulse(wrapUnit(this.crankPhase - 0.75), sharp, ring) * 0.97 -
            0.55) *
          ignGate;
        const vtec = Math.max(0, Math.min(1, (rpm - 5400) / 1300));
        const camBite =
          Math.sin(this.crankPhase * 8 * Math.PI) * 0.22 +
          Math.sin(this.crankPhase * 16 * Math.PI) * (0.12 + 0.24 * vtec) * thr;
        rawL += camBite * ignGate;

        const fRes = 185 + rpm * 0.085 + thr * 140 + vtec * 260;
        const [lp, bp] = processSVF(this.bankL, rawL, fRes, 1.8 + vtec * 0.9, dt);
        const [, fmtBP] = processSVF(this.formant, rawL, 520 + rpm * 0.14 + vtec * 380, 2.2, dt);
        exhaustMix = lp * 0.62 + bp * (0.55 + thr * 0.35) + fmtBP * (0.24 + vtec * 0.42) * thr;
        const [, inBP] = processSVF(this.intakeSVF, noise + camBite * 0.5, 900 + rpm * 0.22, 1.5, dt);
        intakeMix = inBP * (0.06 + thr * 0.22 + vtec * thr * 0.2);
      } else if (this.kind === "boxer") {
        const sharp = 8.5 + thr * 5 + rpmNorm * 2.5;
        const ring = 4.5 + thr * 3;
        const rawR =
          (cylPulse(wrapUnit(this.crankPhase), sharp, ring) * 1.12 +
            cylPulse(wrapUnit(this.crankPhase - 0.25), sharp, ring) * 1.06 -
            0.3) *
          ignGate;
        const rawL =
          (cylPulse(wrapUnit(this.crankPhase - 0.58), sharp * 0.92, ring * 0.88) * 0.98 +
            cylPulse(wrapUnit(this.crankPhase - 0.83), sharp * 0.92, ring * 0.88) * 0.94 -
            0.28) *
          ignGate;
        const lope = Math.sin(this.crankPhase * 2 * Math.PI) * 0.24 + Math.sin(this.crankPhase * 4 * Math.PI) * 0.18;
        const [lpR, bpR] = processSVF(this.bankR, rawR + lope * 0.4, 150 + rpm * 0.055 + thr * 95, 1.7, dt);
        const [lpL, bpL] = processSVF(this.bankL, rawL - lope * 0.2, 118 + rpm * 0.045 + thr * 70, 1.9, dt);
        const [, fmtBP] = processSVF(this.formant, rawR + rawL, 280 + rpm * 0.08 + thr * 150, 2.0, dt);
        exhaustMix = (lpR + lpL) * 0.56 + (bpR + bpL) * (0.44 + thr * 0.3) + fmtBP * (0.2 + thr * 0.26);

        const boost = this.curBoost;
        if (boost > 0.01) {
          this.turboPhase = wrapUnit(this.turboPhase + (1150 + boost * 3750) * dt);
          const whine = Math.sin(this.turboPhase * 2 * Math.PI) * 0.75 + Math.sin(this.turboPhase * 4 * Math.PI) * 0.25;
          const [, airRush] = processSVF(this.intakeSVF, noise, 1700 + boost * 2100, 1.8, dt);
          intakeMix += (whine * 0.18 + airRush * 0.22) * Math.pow(boost, 1.15);
        }
        if (this.curBOV > 0.01) {
          this.bovLfoPhase = wrapUnit(this.bovLfoPhase + (16 + this.curBOV * 7) * dt);
          const flutter = 0.42 + 0.58 * Math.max(0, Math.sin(this.bovLfoPhase * 2 * Math.PI));
          const [, bovBP] = processSVF(this.bovSVF, noise, 950 + this.curBOV * 2200, 2.6, dt);
          intakeMix += bovBP * this.curBOV * flutter * 0.78;
        }
      } else if (this.kind === "v6") {
        const sharp = 11.5 + thr * 5.5 + rpmNorm * 3.5;
        const ring = 7 + thr * 3.5;
        const amps = [1.02, 0.96, 1.03, 0.97, 1.01, 0.98];
        let sum = 0;
        for (let k = 0; k < 6; k++) {
          sum += cylPulse(wrapUnit(this.crankPhase - k / 6), sharp, ring) * amps[k];
        }
        const howl =
          Math.sin(this.crankPhase * 6 * Math.PI) * 0.26 +
          Math.sin(this.crankPhase * 12 * Math.PI) * (0.18 + 0.18 * thr) +
          Math.sin(this.crankPhase * 18 * Math.PI) * 0.11 * thr;
        const rawL = (sum - 0.72 + howl) * ignGate;
        const [lp, bp] = processSVF(this.bankL, rawL, 210 + rpm * 0.095 + thr * 130, 2.3, dt);
        const [, fmtBP] = processSVF(this.formant, rawL, 480 + rpm * 0.16 + thr * 220, 2.8, dt);
        exhaustMix = lp * 0.52 + bp * (0.52 + thr * 0.36) + fmtBP * (0.34 + thr * 0.34);
        const [, inBP] = processSVF(this.intakeSVF, noise + howl * 0.35, 800 + rpm * 0.18, 1.6, dt);
        intakeMix = inBP * (0.05 + thr * 0.18);
      } else if (this.kind === "v8") {
        const sharp = 9 + thr * 5.5 + rpmNorm * 3;
        const ring = 4 + thr * 3.2;
        const bankLPh = [0.0, 0.375, 0.625, 0.875];
        const bankRPh = [0.125, 0.25, 0.5, 0.75];
        let rawL = 0;
        let rawR = 0;
        for (let k = 0; k < 4; k++) {
          rawL += cylPulse(wrapUnit(this.crankPhase - bankLPh[k]), sharp, ring);
          rawR += cylPulse(wrapUnit(this.crankPhase - bankRPh[k]), sharp * 0.95, ring * 1.06);
        }
        rawL = (rawL - 0.55) * ignGate;
        rawR = (rawR - 0.55) * ignGate;
        const burble =
          Math.sin(this.crankPhase * 2 * Math.PI) * 0.22 +
          Math.sin(this.crankPhase * 4 * Math.PI) * 0.2 +
          Math.sin(this.crankPhase * 8 * Math.PI) * (0.15 + 0.15 * thr);
        const [lpL, bpL] = processSVF(this.bankL, rawL * 1.12 + burble * 0.35, 115 + rpm * 0.052 + thr * 110, 1.9, dt);
        const [lpR, bpR] = processSVF(this.bankR, rawR * 0.86 - burble * 0.18, 148 + rpm * 0.064 + thr * 140, 1.7, dt);
        const [, fmtBP] = processSVF(this.formant, rawL + rawR * 0.75, 290 + rpm * 0.095 + thr * 200, 2.0, dt);
        exhaustMix = (lpL + lpR) * 0.62 + (bpL + bpR) * (0.46 + thr * 0.36) + fmtBP * (0.22 + thr * 0.32);
        const [, inBP] = processSVF(this.intakeSVF, noise + burble * 0.4, 520 + rpm * 0.14, 1.4, dt);
        intakeMix = inBP * (0.06 + thr * 0.26);
      } else if (this.kind === "v10sc") {
        const sharp = 12.5 + thr * 6 + rpmNorm * 4.5;
        const ring = 8 + thr * 4;
        const amps = [1.03, 0.97, 1.01, 0.98, 1.02, 0.96, 1.03, 0.98, 1.0, 0.97];
        let sum = 0;
        for (let k = 0; k < 10; k++) {
          sum += cylPulse(wrapUnit(this.crankPhase - k / 10), sharp, ring) * amps[k];
        }
        const wail =
          Math.sin(this.crankPhase * 10 * Math.PI) * 0.3 +
          Math.sin(this.crankPhase * 20 * Math.PI) * (0.2 + 0.18 * thr) +
          Math.sin(this.crankPhase * 30 * Math.PI) * 0.12 * thr +
          Math.sin(this.crankPhase * 5 * Math.PI) * 0.11;
        const rawL = (sum - 1.05 + wail) * ignGate;
        const [lp, bp] = processSVF(this.bankL, rawL, 250 + rpm * 0.105 + thr * 165, 2.4, dt);
        const [, fmtBP] = processSVF(this.formant, rawL, 590 + rpm * 0.175 + thr * 280, 2.9, dt);
        exhaustMix = lp * 0.44 + bp * (0.55 + thr * 0.36) + fmtBP * (0.38 + thr * 0.36);

        const scHz = 440 + rpm * 0.44;
        this.turboPhase = wrapUnit(this.turboPhase + scHz * dt);
        this.mgukPhase = wrapUnit(this.mgukPhase + scHz * 2 * dt);
        const scWhine = Math.sin(this.turboPhase * 2 * Math.PI) * 0.72 + Math.sin(this.mgukPhase * 2 * Math.PI) * 0.28;
        const scAmt = 0.08 + thr * 0.22 + this.curBoost * 0.3;
        const [, airRush] = processSVF(this.intakeSVF, noise + wail * 0.25, 1450 + rpm * 0.28, 1.9, dt);
        intakeMix = scWhine * scAmt + airRush * (0.06 + thr * 0.18 + this.curBoost * 0.14);
      } else if (this.kind === "w12") {
        const sharp = 10.5 + thr * 5 + rpmNorm * 3;
        const ring = 6 + thr * 3.2;
        let rawL = 0;
        let rawR = 0;
        for (let k = 0; k < 6; k++) {
          rawL += cylPulse(wrapUnit(this.crankPhase - (k * 2) / 12), sharp, ring);
          rawR += cylPulse(wrapUnit(this.crankPhase - (k * 2 + 1) / 12), sharp * 0.97, ring * 1.03);
        }
        rawL = (rawL - 0.78) * ignGate;
        rawR = (rawR - 0.78) * ignGate;
        const turbine =
          Math.sin(this.crankPhase * 12 * Math.PI) * 0.28 +
          Math.sin(this.crankPhase * 24 * Math.PI) * (0.18 + 0.16 * thr) +
          Math.sin(this.crankPhase * 6 * Math.PI) * 0.22 +
          Math.sin(this.crankPhase * 3 * Math.PI) * 0.16;
        const [lpL, bpL] = processSVF(this.bankL, rawL + turbine * 0.42, 145 + rpm * 0.068 + thr * 115, 1.9, dt);
        const [lpR, bpR] = processSVF(this.bankR, rawR + turbine * 0.34, 175 + rpm * 0.078 + thr * 130, 2.0, dt);
        const [, fmtBP] = processSVF(this.formant, rawL + rawR, 380 + rpm * 0.13 + thr * 210, 2.2, dt);
        exhaustMix = (lpL + lpR) * 0.56 + (bpL + bpR) * (0.48 + thr * 0.34) + fmtBP * (0.28 + thr * 0.3);

        const boost = this.curBoost;
        if (boost > 0.01) {
          const turbo1Hz = 1250 + boost * 3900;
          const turbo2Hz = turbo1Hz * 1.045;
          this.turboPhase = wrapUnit(this.turboPhase + turbo1Hz * dt);
          this.mgukPhase = wrapUnit(this.mgukPhase + turbo2Hz * dt);
          const twinWhine =
            (Math.sin(this.turboPhase * 2 * Math.PI) + Math.sin(this.mgukPhase * 2 * Math.PI)) * 0.42 +
            Math.sin(this.turboPhase * 4 * Math.PI) * 0.16;
          const [, airRush] = processSVF(this.intakeSVF, noise, 1850 + boost * 2350, 1.9, dt);
          intakeMix += (twinWhine * 0.22 + airRush * 0.26) * Math.pow(boost, 1.08);
        }
        if (this.curBOV > 0.01) {
          this.bovLfoPhase = wrapUnit(this.bovLfoPhase + (14 + this.curBOV * 6) * dt);
          const flutter = 0.45 + 0.55 * Math.max(0, Math.sin(this.bovLfoPhase * 2 * Math.PI));
          const [, bovBP] = processSVF(this.bovSVF, noise, 880 + this.curBOV * 2100, 2.4, dt);
          intakeMix += bovBP * this.curBOV * flutter * 0.84;
        }
      } else {
        const f1Norm = Math.max(0, Math.min(1, (rpm - 2600) / 12400));
        const sharp = 14 + thr * 7 + f1Norm * 6;
        const ring = 9 + thr * 4.5;
        const amps = [1.02, 0.98, 1.01, 0.99, 1.03, 0.97];
        let sum = 0;
        for (let k = 0; k < 6; k++) {
          sum += cylPulse(wrapUnit(this.crankPhase - k / 6), sharp, ring) * amps[k];
        }
        const scream =
          Math.sin(this.crankPhase * 6 * Math.PI) * 0.3 +
          Math.sin(this.crankPhase * 12 * Math.PI) * (0.24 + 0.2 * thr) +
          Math.sin(this.crankPhase * 18 * Math.PI) * (0.12 + 0.18 * f1Norm) * thr;
        const rawL = (sum - 0.68 + scream) * ignGate;
        const [lp, bp] = processSVF(this.bankL, rawL, 320 + rpm * 0.12 + thr * 220, 2.6, dt);
        const [, fmtBP] = processSVF(this.formant, rawL, 760 + rpm * 0.19 + thr * 360, 3.0, dt);
        exhaustMix = lp * 0.36 + bp * (0.56 + thr * 0.36) + fmtBP * (0.42 + thr * 0.38);

        const boost = this.curBoost;
        if (boost > 0.01) {
          this.turboPhase = wrapUnit(this.turboPhase + (1950 + boost * 4200) * dt);
          const whine = Math.sin(this.turboPhase * 2 * Math.PI) * 0.78 + Math.sin(this.turboPhase * 4 * Math.PI) * 0.22;
          const [, airRush] = processSVF(this.intakeSVF, noise, 2400 + boost * 2600, 2.0, dt);
          intakeMix += (whine * 0.16 + airRush * 0.16) * Math.pow(boost, 1.1);
        }
        this.mgukPhase = wrapUnit(this.mgukPhase + (680 + rpm * 0.175 + boost * 320) * dt);
        const mgukWave = Math.sin(this.mgukPhase * 2 * Math.PI) * 0.72 + Math.sin(this.mgukPhase * 6 * Math.PI) * 0.28;
        const deployAmt = thr * (0.35 + 0.65 * boost);
        const harvestAmt = (1 - thr) * f1Norm * 0.55;
        intakeMix += mgukWave * (deployAmt * 0.24 + harvestAmt * 0.18);

        if (this.curBOV > 0.01) {
          this.bovLfoPhase = wrapUnit(this.bovLfoPhase + 24 * dt);
          const flutter = 0.5 + 0.5 * Math.max(0, Math.sin(this.bovLfoPhase * 2 * Math.PI));
          const [, bovBP] = processSVF(this.bovSVF, noise, 1800 + this.curBOV * 2600, 3.0, dt);
          intakeMix += bovBP * this.curBOV * flutter * 0.52;
        }
      }

      let popSig = 0;
      if (this.popCooldown > 0) this.popCooldown -= dt;
      if ((this.curPop > 0.05 || (this.limiter && this.limPhase < 0.06)) && this.popCooldown <= 0) {
        const prob = (this.curPop * 14 + 2) * dt;
        if (this.nextRand() < prob) {
          this.popEnv = 0.65 + 0.35 * this.nextRand();
          this.popCooldown = 0.045 + 0.075 * this.nextRand();
        }
      }
      if (this.popEnv > 0.001) {
        this.popEnv *= Math.exp(-dt / 0.018);
        const [, popBP] = processSVF(this.popSVF, noise * this.popEnv * 2.2, 340 + this.popEnv * 480, 1.6, dt);
        popSig = popBP * 0.95;
      }

      const loadGain = 0.58 + thr * 0.52 + rpmNorm * 0.24;
      const total = (exhaustMix * loadGain + intakeMix + popSig) * 1.15;
      const saturated = Math.tanh(total * (1.25 + thr * 0.55));
      this.dcState = saturated - this.dcPrevIn + 0.996 * this.dcState;
      this.dcPrevIn = saturated;
      out[i] = this.dcState * this.gainCur;
    }
  }
}
