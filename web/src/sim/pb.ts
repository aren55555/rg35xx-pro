/**
 * Zero-dependency binary Protobuf3 wire decoders for gaymboiii.v1.AudioBank and
 * gaymboiii.v1.SpriteSheet (matches proto/gaymboiii/v1/cartridge_io.proto).
 */

import type { AudioBank, EngineSynthSpec, SampleDef, SFXStep, SongDef, SynthLabSpec } from "./audio";
import type { RawSpriteDef, RawSpriteSheet } from "./renderer";

const utf8 = new TextDecoder("utf-8");

class PbReader {
  private pos: number;
  private readonly end: number;
  private readonly view: DataView;

  constructor(private readonly buf: Uint8Array, start = 0, len = buf.byteLength) {
    this.pos = start;
    this.end = start + len;
    this.view = new DataView(buf.buffer, buf.byteOffset, buf.byteLength);
  }

  hasMore(): boolean {
    return this.pos < this.end;
  }

  readVarint(): number {
    let result = 0;
    let shift = 0;
    while (this.pos < this.end) {
      const b = this.buf[this.pos++];
      if (shift < 32) {
        result += (b & 0x7f) * Math.pow(2, shift);
      }
      if ((b & 0x80) === 0) break;
      shift += 7;
    }
    return result >>> 0;
  }

  readFloat32(): number {
    if (this.pos + 4 > this.end) {
      this.pos = this.end;
      return 0;
    }
    const v = this.view.getFloat32(this.pos, true);
    this.pos += 4;
    return v;
  }

  readBytes(): Uint8Array {
    const len = this.readVarint();
    const start = this.pos;
    const end = Math.min(this.end, start + len);
    this.pos = end;
    return this.buf.subarray(start, end);
  }

  readString(): string {
    return utf8.decode(this.readBytes());
  }

  readPackedUint32(out: number[]) {
    const slice = this.readBytes();
    const sub = new PbReader(slice, 0, slice.byteLength);
    while (sub.hasMore()) {
      out.push(sub.readVarint());
    }
  }

  skip(wireType: number) {
    switch (wireType) {
      case 0:
        this.readVarint();
        break;
      case 1:
        this.pos = Math.min(this.end, this.pos + 8);
        break;
      case 2:
        this.readBytes();
        break;
      case 5:
        this.pos = Math.min(this.end, this.pos + 4);
        break;
      default:
        this.pos = this.end;
        break;
    }
  }
}

function decodeSwatch(raw: Uint8Array): [string, string] {
  const r = new PbReader(raw);
  let key = "";
  let hex = "";
  while (r.hasMore()) {
    const tag = r.readVarint();
    const field = tag >>> 3;
    const wire = tag & 7;
    if (field === 1 && wire === 2) key = r.readString();
    else if (field === 2 && wire === 2) hex = r.readString();
    else r.skip(wire);
  }
  return [key, hex];
}

function decodeSpriteDef(raw: Uint8Array): RawSpriteDef {
  const r = new PbReader(raw);
  let id = "";
  const rows: string[] = [];
  const pal: Record<string, string> = {};
  let hasPal = false;
  while (r.hasMore()) {
    const tag = r.readVarint();
    const field = tag >>> 3;
    const wire = tag & 7;
    if (field === 1 && wire === 2) id = r.readString();
    else if (field === 2 && wire === 2) rows.push(r.readString());
    else if (field === 3 && wire === 2) {
      const [k, v] = decodeSwatch(r.readBytes());
      if (k) {
        pal[k] = v;
        hasPal = true;
      }
    } else r.skip(wire);
  }
  return hasPal ? { id, rows, pal } : { id, rows };
}

export function decodeSpriteSheetPB(raw: Uint8Array): RawSpriteSheet {
  const r = new PbReader(raw);
  const palette: Record<string, string> = {};
  const sprites: RawSpriteDef[] = [];
  while (r.hasMore()) {
    const tag = r.readVarint();
    const field = tag >>> 3;
    const wire = tag & 7;
    if (field === 1 && wire === 2) {
      const [k, v] = decodeSwatch(r.readBytes());
      if (k) palette[k] = v;
    } else if (field === 2 && wire === 2) {
      sprites.push(decodeSpriteDef(r.readBytes()));
    } else {
      r.skip(wire);
    }
  }
  return { palette, sprites };
}

function decodeSongDef(raw: Uint8Array): [string, SongDef] {
  const r = new PbReader(raw);
  let name = "";
  const song: SongDef = { bpm: 0, bass: [], lead: [], pad: [], arp: [] };
  while (r.hasMore()) {
    const tag = r.readVarint();
    const field = tag >>> 3;
    const wire = tag & 7;
    if (field === 1 && wire === 2) name = r.readString();
    else if (field === 2 && wire === 0) song.bpm = r.readVarint();
    else if (field === 3 && wire === 2) r.readPackedUint32(song.bass!);
    else if (field === 3 && wire === 0) song.bass!.push(r.readVarint());
    else if (field === 4 && wire === 2) r.readPackedUint32(song.lead!);
    else if (field === 4 && wire === 0) song.lead!.push(r.readVarint());
    else if (field === 5 && wire === 2) r.readPackedUint32(song.pad!);
    else if (field === 5 && wire === 0) song.pad!.push(r.readVarint());
    else if (field === 6 && wire === 2) r.readPackedUint32(song.arp!);
    else if (field === 6 && wire === 0) song.arp!.push(r.readVarint());
    else if (field === 7 && wire === 2) song.style = r.readString();
    else if (field === 8 && wire === 0) song.hihat_step = r.readVarint();
    else r.skip(wire);
  }
  return [name, song];
}

function decodeSfxStep(raw: Uint8Array): SFXStep {
  const r = new PbReader(raw);
  const st: SFXStep = {};
  while (r.hasMore()) {
    const tag = r.readVarint();
    const field = tag >>> 3;
    const wire = tag & 7;
    if (field === 1 && wire === 2) st.wave = r.readString();
    else if (field === 2 && wire === 5) st.freq0 = r.readFloat32();
    else if (field === 3 && wire === 5) st.freq1 = r.readFloat32();
    else if (field === 4 && wire === 5) st.dur = r.readFloat32();
    else if (field === 5 && wire === 5) st.vol = r.readFloat32();
    else if (field === 6 && wire === 5) st.delay = r.readFloat32();
    else if (field === 7 && wire === 2) {
      st.notes ??= [];
      r.readPackedUint32(st.notes);
    } else if (field === 7 && wire === 0) {
      st.notes ??= [];
      st.notes.push(r.readVarint());
    } else if (field === 8 && wire === 5) st.gap = r.readFloat32();
    else r.skip(wire);
  }
  return st;
}

function decodeSfxDef(raw: Uint8Array): [string, SFXStep[]] {
  const r = new PbReader(raw);
  let name = "";
  const steps: SFXStep[] = [];
  while (r.hasMore()) {
    const tag = r.readVarint();
    const field = tag >>> 3;
    const wire = tag & 7;
    if (field === 1 && wire === 2) name = r.readString();
    else if (field === 2 && wire === 2) steps.push(decodeSfxStep(r.readBytes()));
    else r.skip(wire);
  }
  return [name, steps];
}

function decodeSampleDef(raw: Uint8Array): [string, SampleDef] {
  const r = new PbReader(raw);
  let name = "";
  const smp: SampleDef = { path: "" };
  while (r.hasMore()) {
    const tag = r.readVarint();
    const field = tag >>> 3;
    const wire = tag & 7;
    if (field === 1 && wire === 2) name = r.readString();
    else if (field === 2 && wire === 2) smp.path = r.readString();
    else if (field === 3 && wire === 5) smp.start_ms = r.readFloat32();
    else if (field === 4 && wire === 5) smp.end_ms = r.readFloat32();
    else if (field === 5 && wire === 5) smp.gain = r.readFloat32();
    else if (field === 6 && wire === 0) smp.exclusive = r.readVarint() !== 0;
    else if (field === 7 && wire === 0) r.readVarint(); // loop
    else r.skip(wire);
  }
  return [name, smp];
}

function decodeSynthLab(raw: Uint8Array): SynthLabSpec {
  const r = new PbReader(raw);
  const spec: SynthLabSpec = { enabled: false };
  while (r.hasMore()) {
    const tag = r.readVarint();
    const field = tag >>> 3;
    const wire = tag & 7;
    if (field === 1 && wire === 0) spec.enabled = r.readVarint() !== 0;
    else if (field === 2 && wire === 2) spec.wave1 = r.readString();
    else if (field === 3 && wire === 5) spec.freq1 = r.readFloat32();
    else if (field === 4 && wire === 2) spec.wave2 = r.readString();
    else if (field === 5 && wire === 5) spec.freq2 = r.readFloat32();
    else if (field === 6 && wire === 5) spec.phase2 = r.readFloat32();
    else if (field === 7 && wire === 2) spec.op = r.readString();
    else if (field === 8 && wire === 5) spec.gain = r.readFloat32();
    else r.skip(wire);
  }
  return spec;
}

function decodeEngineSynth(raw: Uint8Array): EngineSynthSpec {
  const r = new PbReader(raw);
  const spec: EngineSynthSpec = { enabled: false };
  while (r.hasMore()) {
    const tag = r.readVarint();
    const field = tag >>> 3;
    const wire = tag & 7;
    if (field === 1 && wire === 0) spec.enabled = r.readVarint() !== 0;
    else if (field === 2 && wire === 2) spec.engine = r.readString();
    else if (field === 3 && wire === 5) spec.rpm = r.readFloat32();
    else if (field === 4 && wire === 5) spec.throttle = r.readFloat32();
    else if (field === 5 && wire === 5) spec.boost = r.readFloat32();
    else if (field === 6 && wire === 5) spec.bov = r.readFloat32();
    else if (field === 7 && wire === 5) spec.pop = r.readFloat32();
    else if (field === 8 && wire === 0) spec.limiter = r.readVarint() !== 0;
    else if (field === 9 && wire === 0) spec.cranking = r.readVarint() !== 0;
    else if (field === 10 && wire === 5) spec.gain = r.readFloat32();
    else r.skip(wire);
  }
  return spec;
}

export function decodeAudioBankPB(raw: Uint8Array): AudioBank {
  const r = new PbReader(raw);
  const bank: AudioBank = {};
  while (r.hasMore()) {
    const tag = r.readVarint();
    const field = tag >>> 3;
    const wire = tag & 7;
    if (field === 1 && wire === 2) {
      const [name, song] = decodeSongDef(r.readBytes());
      if (name) {
        bank.songs ??= {};
        bank.songs[name] = song;
      }
    } else if (field === 2 && wire === 2) {
      const [name, steps] = decodeSfxDef(r.readBytes());
      if (name && steps.length > 0) {
        bank.sfx ??= {};
        bank.sfx[name] = steps;
      }
    } else if (field === 3 && wire === 2) {
      const [name, smp] = decodeSampleDef(r.readBytes());
      if (name) {
        bank.samples ??= {};
        bank.samples[name] = smp;
      }
    } else if (field === 4 && wire === 2) {
      bank.synth_lab = decodeSynthLab(r.readBytes());
    } else if (field === 5 && wire === 2) {
      bank.engine_synth = decodeEngineSynth(r.readBytes());
    } else {
      r.skip(wire);
    }
  }
  return bank;
}
