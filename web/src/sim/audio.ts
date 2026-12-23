/**
 * Web Audio API chiptune synthesizer matching internal/audio/synth.go on the RG35XX Pro:
 * built-in tracks, built-in + custom SFX cues, voice_* cues, and continuous dual-oscillator SynthLab.
 */

export interface SongDef {
  bpm: number;
  bass?: number[];
  lead?: number[];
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

export interface AudioBank {
  songs?: Record<string, SongDef>;
  sfx?: Record<string, SFXStep[]>;
  samples?: Record<string, SampleDef>;
  synth_lab?: SynthLabSpec;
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
    if (lead.length === 0 && bass.length === 0) return;

    const bpm = song.bpm > 0 ? song.bpm : 120;
    const stepDur = 60 / bpm / 2;
    const horizon = this.ctx.currentTime + 0.14;
    if (this.nextNoteTime < this.ctx.currentTime - stepDur) {
      this.nextNoteTime = this.ctx.currentTime + 0.02;
    }

    while (this.nextNoteTime < horizon) {
      const t = this.nextNoteTime;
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
      this.nextNoteTime += stepDur;
      this.step++;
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
}
