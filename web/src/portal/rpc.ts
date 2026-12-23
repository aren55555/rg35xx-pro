const RPC_BASE = "/gaymboiii.v1.ParentService/";

export interface TitlePolicy {
  id: string;
  title?: string;
  enabled?: boolean;
  dailyLimitMinutes?: number;
  exemptFromDailyLimit?: boolean;
  earnBonusRatioPct?: number;
}

export interface TrustedPublisher {
  id: string;
  name?: string;
  ed25519PubkeyHex: string;
  catalogUrl?: string;
  enabled?: boolean;
  builtin?: boolean;
}

export interface DeviceSettings {
  schemaVersion?: number;
  revision?: number | string;
  display?: {
    theme?: string;
    brightnessPct?: number;
  };
  audio?: {
    volumePct?: number;
    muted?: boolean;
  };
  playTime?: {
    dailyLimitWeekdayMinutes?: number;
    dailyLimitWeekendMinutes?: number;
    bedtime?: {
      enabled?: boolean;
      startMinuteOfDay?: number;
      endMinuteOfDay?: number;
    };
  };
  network?: {
    mode?: string;
    bluetoothControllersEnabled?: boolean;
    homeWifi?: {
      ssid?: string;
      psk?: string;
      hasPsk?: boolean;
    };
    updatePolicy?: {
      catalogUrl?: string;
      publishers?: TrustedPublisher[];
    };
  };
  titles?: TitlePolicy[];
}

export interface CartridgeManifest {
  id: string;
  title?: string;
  version?: string;
  versionCode?: number;
  summary?: string;
  category?: string;
  esrbRating?: string;
  contentDescriptors?: string[];
  publisherId?: string;
}

export interface InstalledCartridge {
  manifest?: CartridgeManifest;
  totalBytes?: number | string;
  enabled?: boolean;
  coverUrl?: string;
}

export interface DiscoveredCartridge {
  entry?: {
    manifest?: CartridgeManifest;
    archiveSizeBytes?: number | string;
    coverUrl?: string;
  };
  publisherId?: string;
  publisherName?: string;
  catalogUrl?: string;
  status?: string;
}

export interface StatusResponse {
  batteryPct?: number;
  charging?: boolean;
  theme?: string;
  revision?: number | string;
  consoleTime?: string;
  sessionRemainingSec?: number;
  buildSha?: string;
}

export interface AuthStatusResponse {
  passcodeConfigured?: boolean;
  unlocked?: boolean;
  lockoutRemainingSec?: number;
  failedAttempts?: number;
}

export class ConnectError extends Error {
  code: string;
  constructor(code: string, message: string) {
    super(message);
    this.code = code;
  }
}

async function parseConnectError(r: Response): Promise<ConnectError> {
  const txt = await r.text();
  try {
    const j = JSON.parse(txt) as { code?: string; message?: string };
    if (j && j.message) {
      return new ConnectError(j.code ?? "", j.message);
    }
  } catch {
    // plain text fallback
  }
  return new ConnectError("", txt || `HTTP ${r.status}`);
}

export class ParentRPCClient {
  private token: string;
  private unlockToken = "";
  private onUnauthenticated?: () => void;

  constructor(token: string, onUnauthenticated?: () => void) {
    this.token = token;
    this.onUnauthenticated = onUnauthenticated;
  }

  setUnlockToken(tok: string) {
    this.unlockToken = tok;
  }

  getUnlockToken(): string {
    return this.unlockToken;
  }

  downloadSettingsUrl(): string {
    let href = `/api/v1/settings.pb?t=${encodeURIComponent(this.token)}`;
    if (this.unlockToken) {
      href += `&u=${encodeURIComponent(this.unlockToken)}`;
    }
    return href;
  }

  private headers(contentType: string): Record<string, string> {
    const h: Record<string, string> = {
      "Content-Type": contentType,
      "Connect-Protocol-Version": "1",
      "X-Parent-Token": this.token,
    };
    if (this.unlockToken) {
      h["X-Parent-Unlock"] = this.unlockToken;
    }
    return h;
  }

  async call<T>(method: string, payload: Record<string, unknown> = {}): Promise<T> {
    const r = await fetch(RPC_BASE + method, {
      method: "POST",
      headers: this.headers("application/json"),
      body: JSON.stringify(payload),
    });
    if (!r.ok) {
      const err = await parseConnectError(r);
      if (
        err.code === "unauthenticated" &&
        method !== "UnlockParent" &&
        method !== "SetParentPasscode"
      ) {
        this.onUnauthenticated?.();
      }
      throw err;
    }
    return (await r.json()) as T;
  }

  async callBinary(method: string, protoBytes: Uint8Array): Promise<ArrayBuffer> {
    const r = await fetch(RPC_BASE + method, {
      method: "POST",
      headers: this.headers("application/proto"),
      body: protoBytes as unknown as BodyInit,
    });
    if (!r.ok) {
      const err = await parseConnectError(r);
      if (err.code === "unauthenticated") {
        this.onUnauthenticated?.();
      }
      throw err;
    }
    return r.arrayBuffer();
  }
}

function encodeVarint(n: number): number[] {
  const out: number[] = [];
  let v = n >>> 0;
  while (v >= 0x80) {
    out.push((v & 0x7f) | 0x80);
    v >>>= 7;
  }
  out.push(v);
  return out;
}

export function encodeBytesProto(bytesField1: ArrayBuffer, optionalStrField2?: string): Uint8Array {
  const b1 = new Uint8Array(bytesField1);
  const parts: Uint8Array[] = [new Uint8Array([0x0a, ...encodeVarint(b1.length)]), b1];
  if (optionalStrField2) {
    const b2 = new TextEncoder().encode(optionalStrField2);
    parts.push(new Uint8Array([0x12, ...encodeVarint(b2.length)]), b2);
  }
  const total = parts.reduce((acc, a) => acc + a.length, 0);
  const buf = new Uint8Array(total);
  let off = 0;
  for (const p of parts) {
    buf.set(p, off);
    off += p.length;
  }
  return buf;
}

export function fmtESRB(rating?: string): string {
  const map: Record<string, string> = {
    AGE_RATING_E: "E",
    AGE_RATING_E10: "E10+",
    AGE_RATING_T: "T",
    AGE_RATING_M: "M",
    AGE_RATING_RP: "RP",
  };
  return (rating && map[rating]) || "RP";
}

export function fmtCategory(cat?: string): string {
  const raw = String(cat ?? "arcade")
    .replace(/^CARTRIDGE_CATEGORY_/, "")
    .toLowerCase();
  if (raw === "educational") return "Learning";
  return raw.charAt(0).toUpperCase() + raw.slice(1);
}

export function fmtTimer(sec?: number): string {
  if (!sec || sec <= 0) return "No timer running";
  const h = Math.floor(sec / 3600);
  const m = Math.floor((sec % 3600) / 60);
  const s = sec % 60;
  if (h > 0) return `${h}h ${m}m left`;
  return `${m}m ${String(s).padStart(2, "0")}s left`;
}

export function minToTime(m?: number): string {
  const val = m ?? 0;
  const hh = String(Math.floor(val / 60) % 24).padStart(2, "0");
  const mm = String(val % 60).padStart(2, "0");
  return `${hh}:${mm}`;
}

export function timeToMin(v: string): number {
  const parts = (v || "00:00").split(":");
  return (Number.parseInt(parts[0], 10) || 0) * 60 + (Number.parseInt(parts[1], 10) || 0);
}
