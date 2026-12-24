/**
 * Pure-browser .gbcart.tar.gz cartridge unpacker using native DecompressionStream("gzip")
 * and a minimal POSIX ustar TAR reader (zero external dependencies).
 */

export interface LoadedCartridge {
  kind: "elm" | "wasm";
  elmCode?: string;
  wasmBytes?: Uint8Array;
  coverBlobUrl?: string;
  files: Map<string, Uint8Array>;
}

async function gunzip(bytes: Uint8Array): Promise<Uint8Array> {
  if (typeof DecompressionStream === "undefined") {
    throw new Error("This browser does not support DecompressionStream('gzip').");
  }
  const ds = new DecompressionStream("gzip");
  const writer = ds.writable.getWriter();
  const copy = new Uint8Array(bytes.byteLength);
  copy.set(bytes);
  void writer.write(copy).then(() => writer.close());

  const chunks: Uint8Array[] = [];
  let total = 0;
  const reader = ds.readable.getReader();
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    if (value) {
      chunks.push(value);
      total += value.byteLength;
    }
  }
  const out = new Uint8Array(total);
  let off = 0;
  for (const c of chunks) {
    out.set(c, off);
    off += c.byteLength;
  }
  return out;
}

function readTarString(buf: Uint8Array, start: number, len: number): string {
  let end = start;
  const max = start + len;
  while (end < max && buf[end] !== 0) end++;
  return new TextDecoder("utf-8").decode(buf.subarray(start, end)).trim();
}

function parseTar(tar: Uint8Array): Map<string, Uint8Array> {
  const files = new Map<string, Uint8Array>();
  let offset = 0;

  while (offset + 512 <= tar.byteLength) {
    // Check for empty 512-byte EOF block
    let empty = true;
    for (let i = 0; i < 512; i++) {
      if (tar[offset + i] !== 0) {
        empty = false;
        break;
      }
    }
    if (empty) break;

    const name = readTarString(tar, offset, 100);
    const prefix = readTarString(tar, offset + 345, 155);
    const fullName = (prefix ? `${prefix}/${name}` : name).replace(/^\.\//, "");
    const sizeStr = readTarString(tar, offset + 124, 12);
    const size = Number.parseInt(sizeStr, 8) || 0;
    const typeFlag = tar[offset + 156];

    offset += 512;
    if (offset + size > tar.byteLength) break;

    // Regular file ('0' or '\0')
    if ((typeFlag === 0 || typeFlag === 48) && fullName) {
      files.set(fullName, tar.slice(offset, offset + size));
    }

    const padded = Math.ceil(size / 512) * 512;
    offset += padded;
  }

  return files;
}

export async function unpackCartridgeArchive(archiveBytes: Uint8Array): Promise<LoadedCartridge> {
  const tarBytes = await gunzip(archiveBytes);
  const files = parseTar(tarBytes);

  let coverBlobUrl: string | undefined;
  const coverBytes = files.get("cover.png");
  if (coverBytes) {
    const coverCopy = new Uint8Array(coverBytes.byteLength);
    coverCopy.set(coverBytes);
    coverBlobUrl = URL.createObjectURL(new Blob([coverCopy], { type: "image/png" }));
  }

  // Prefer wasm-canvas-v1 entrypoint (game.wasm or any *.wasm) when present
  let wasmBytes = files.get("game.wasm");
  if (!wasmBytes) {
    for (const [path, data] of files.entries()) {
      if (path.endsWith(".wasm")) {
        wasmBytes = data;
        break;
      }
    }
  }
  if (wasmBytes) {
    return { kind: "wasm", wasmBytes, coverBlobUrl, files };
  }

  // Otherwise fall back to elm-canvas-v1 JS entrypoint (default elm.js, or any *.js)
  let elmBytes = files.get("elm.js");
  if (!elmBytes) {
    for (const [path, data] of files.entries()) {
      if (path.endsWith(".js")) {
        elmBytes = data;
        break;
      }
    }
  }
  if (!elmBytes) {
    throw new Error("Cartridge archive does not contain an elm-canvas-v1 (.js) or wasm-canvas-v1 (.wasm) entrypoint.");
  }

  const elmCode = new TextDecoder("utf-8").decode(elmBytes);
  return { kind: "elm", elmCode, coverBlobUrl, files };
}

/**
 * Loads a playable cartridge from one or more candidate URLs (.gbcart.tar.gz or raw elm.js).
 * Tries candidate URLs in order so same-origin Pages mirrors work even when GitHub Releases lacks CORS.
 */
export async function loadCartridgeFromUrls(urls: string[]): Promise<LoadedCartridge> {
  let lastErr: unknown = new Error("No cartridge URL provided");

  for (const rawUrl of urls) {
    const url = rawUrl.trim();
    if (!url) continue;
    try {
      const res = await fetch(url, { cache: "no-cache" });
      if (!res.ok) {
        lastErr = new Error(`HTTP ${res.status} fetching ${url}`);
        continue;
      }
      if (url.toLowerCase().endsWith(".js")) {
        const elmCode = await res.text();
        return { kind: "elm", elmCode, files: new Map() };
      }
      if (url.toLowerCase().endsWith(".wasm")) {
        const wasmBytes = new Uint8Array(await res.arrayBuffer());
        return { kind: "wasm", wasmBytes, files: new Map() };
      }
      const bytes = new Uint8Array(await res.arrayBuffer());
      return await unpackCartridgeArchive(bytes);
    } catch (err) {
      lastErr = err;
    }
  }

  throw lastErr instanceof Error ? lastErr : new Error(String(lastErr));
}
