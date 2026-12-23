import { FONT_5X7 } from "./font5x7";
import { findTheme } from "../ui/theme";

export const LOGICAL_WIDTH = 384;
export const LOGICAL_HEIGHT = 240;

export interface RawSpriteDef {
  id?: string;
  rows?: string[];
  pal?: Record<string, string>;
}

export interface RawSpriteSheet {
  palette?: Record<string, string>;
  sprites?: RawSpriteDef[];
}

/** Raw elm-canvas-v1 draw command tuple emitted on Ports.frame.draws. */
export type RawDrawCmd = unknown[];

interface RGBA {
  r: number;
  g: number;
  b: number;
  a: number;
}

interface BakedSprite {
  w: number;
  h: number;
  img: Uint8ClampedArray;
  flash: Uint8ClampedArray;
}

function parseHexColor(raw: string, cache: Map<string, RGBA>): RGBA {
  const cached = cache.get(raw);
  if (cached) return cached;

  let s = (raw || "").trim();
  let col: RGBA = { r: 255, g: 255, b: 255, a: 255 };

  if (s.startsWith("#")) {
    const h = s.slice(1);
    if (h.length === 3) {
      col = {
        r: Number.parseInt(h[0] + h[0], 16) || 0,
        g: Number.parseInt(h[1] + h[1], 16) || 0,
        b: Number.parseInt(h[2] + h[2], 16) || 0,
        a: 255,
      };
    } else if (h.length === 6) {
      col = {
        r: Number.parseInt(h.slice(0, 2), 16) || 0,
        g: Number.parseInt(h.slice(2, 4), 16) || 0,
        b: Number.parseInt(h.slice(4, 6), 16) || 0,
        a: 255,
      };
    } else if (h.length === 8) {
      col = {
        r: Number.parseInt(h.slice(0, 2), 16) || 0,
        g: Number.parseInt(h.slice(2, 4), 16) || 0,
        b: Number.parseInt(h.slice(4, 6), 16) || 0,
        a: Number.parseInt(h.slice(6, 8), 16) || 0,
      };
    }
  } else if (s.startsWith("rgba(") || s.startsWith("rgb(")) {
    const m = s.match(/rgba?\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)(?:\s*,\s*([\d.]+))?\s*\)/i);
    if (m) {
      col = {
        r: Math.max(0, Math.min(255, Math.round(Number(m[1])))),
        g: Math.max(0, Math.min(255, Math.round(Number(m[2])))),
        b: Math.max(0, Math.min(255, Math.round(Number(m[3])))),
        a: m[4] !== undefined ? Math.max(0, Math.min(255, Math.round(Number(m[4]) * 255))) : 255,
      };
    }
  } else if (s === "transparent") {
    col = { r: 0, g: 0, b: 0, a: 0 };
  }

  cache.set(raw, col);
  return col;
}

/**
 * Exact 384x240 pixel software framebuffer renderer matching internal/renderer/renderer.go
 * and internal/fb/fb.go on the physical RG35XX Pro handheld.
 */
export class PixelRenderer {
  readonly width = LOGICAL_WIDTH;
  readonly height = LOGICAL_HEIGHT;
  private imageData: ImageData;
  private pix: Uint8ClampedArray;
  private alpha = 255;
  private sprites = new Map<string, BakedSprite>();
  private colorCache = new Map<string, RGBA>();

  constructor(private ctx: CanvasRenderingContext2D) {
    this.imageData = ctx.createImageData(LOGICAL_WIDTH, LOGICAL_HEIGHT);
    this.pix = this.imageData.data;
  }

  clearSprites() {
    this.sprites.clear();
  }

  bakeSprites(sheet: RawSpriteSheet | null | undefined) {
    this.sprites.clear();
    if (!sheet || !Array.isArray(sheet.sprites)) return;
    const globalPal = sheet.palette ?? {};

    for (const def of sheet.sprites) {
      const id = def.id ?? "";
      const rows = def.rows ?? [];
      const h = rows.length;
      const w = h > 0 ? rows[0].length : 0;
      if (!id || w <= 0 || h <= 0) continue;

      const localPal = def.pal ?? {};
      const img = new Uint8ClampedArray(w * h * 4);
      const flash = new Uint8ClampedArray(w * h * 4);

      for (let y = 0; y < h; y++) {
        const row = rows[y];
        for (let x = 0; x < row.length && x < w; x++) {
          const ch = row[x];
          if (ch === ".") continue;
          const hex = localPal[ch] ?? globalPal[ch];
          if (!hex) continue;
          const col = parseHexColor(hex, this.colorCache);
          if (col.a === 0) continue;
          const off = (y * w + x) * 4;
          img[off] = col.r;
          img[off + 1] = col.g;
          img[off + 2] = col.b;
          img[off + 3] = col.a;

          flash[off] = 0xfc;
          flash[off + 1] = 0xfc;
          flash[off + 2] = 0xfc;
          flash[off + 3] = 255;
        }
      }
      this.sprites.set(id, { w, h, img, flash });
    }
  }

  render(draws: RawDrawCmd[]) {
    this.alpha = 255;
    this.clear(0, 0, 0);

    for (let i = 0; i < draws.length; i++) {
      const d = draws[i];
      if (!Array.isArray(d) || d.length < 2) continue;
      const op = d[0];
      switch (op) {
        case "r": {
          // ['r', x, y, w, h, color]
          const x = Math.round(Number(d[1]) || 0);
          const y = Math.round(Number(d[2]) || 0);
          const w = Math.round(Number(d[3]) || 0);
          const h = Math.round(Number(d[4]) || 0);
          if (w <= 0 || h <= 0) continue;
          const col = parseHexColor(String(d[5] ?? "#fff"), this.colorCache);
          this.fillRect(x, y, w, h, col);
          break;
        }
        case "s": {
          // ['s', id, x, y, anchor, flip, flash, scale]
          const s = this.sprites.get(String(d[1] ?? ""));
          if (!s) continue;
          const x = Number(d[2]) || 0;
          const y = Number(d[3]) || 0;
          const anchor = Number(d[4]) || 0;
          const flip = Boolean(d[5]);
          const flash = Boolean(d[6]);
          const scale = Number(d[7]) > 0 ? Number(d[7]) : 1;
          const w = s.w * scale;
          const h = s.h * scale;
          let left: number;
          let top: number;
          if (anchor === 0) {
            left = Math.round(x);
            top = Math.round(y);
          } else if (anchor === 1) {
            left = Math.round(x - w / 2);
            top = Math.round(y - h);
          } else {
            left = Math.round(x - w / 2);
            top = Math.round(y - h / 2);
          }
          this.blitSprite(s.w, s.h, flash ? s.flash : s.img, left, top, scale, flip);
          break;
        }
        case "t": {
          // ['t', text, x, y, color, align, scale]
          const text = String(d[1] ?? "").toUpperCase();
          if (!text) continue;
          const x = Number(d[2]) || 0;
          const y = Math.round(Number(d[3]) || 0);
          const col = parseHexColor(String(d[4] ?? "#fff"), this.colorCache);
          const align = Number(d[5]) || 0;
          const scale = Math.max(1, Math.round(Number(d[6]) || 1));
          const width = (text.length * 6 - 1) * scale;
          let cx = Math.round(x);
          if (align === 1) cx = Math.round(x - width / 2);
          else if (align === 2) cx = Math.round(x) - width;
          this.drawText(cx, y, text, col, scale);
          break;
        }
        case "c": {
          // ['c', x, y, r, color, filled]
          const cx = Math.round(Number(d[1]) || 0);
          const cy = Math.round(Number(d[2]) || 0);
          const r = Number(d[3]) || 0;
          const col = parseHexColor(String(d[4] ?? "#fff"), this.colorCache);
          const filled = d[5] === undefined ? true : Boolean(d[5]);
          this.drawPixelCircle(cx, cy, r, col, filled);
          break;
        }
        case "l": {
          // ['l', x1, y1, x2, y2, thickness, color]
          const x1 = Number(d[1]) || 0;
          const y1 = Number(d[2]) || 0;
          const x2 = Number(d[3]) || 0;
          const y2 = Number(d[4]) || 0;
          const thick = Math.max(1, Math.round(Number(d[5]) || 1));
          const col = parseHexColor(String(d[6] ?? "#fff"), this.colorCache);
          this.drawPixelLine(x1, y1, x2, y2, thick, col);
          break;
        }
        case "a": {
          // ['a', alpha]
          const a = Math.max(0, Math.min(1, Number(d[1]) || 0));
          this.alpha = Math.round(a * 255);
          break;
        }
      }
    }

    this.alpha = 255;
    this.ctx.putImageData(this.imageData, 0, 0);
  }

  /** Renders the GAYMBOIII OS cartridge load-in artwork splash matching cmd/runtime/splash.go. */
  renderLoadingSplash(title: string, subtitle: string, themeProtoKey: string, coverImg?: HTMLImageElement | null) {
    const t = findTheme(themeProtoKey);
    const bg = parseHexColor(t.bg, this.colorCache);
    const glow = parseHexColor(t.glow, this.colorCache);
    const header = parseHexColor(t.header, this.colorCache);
    const headerRule = parseHexColor(t.headerRule, this.colorCache);
    const pillBg = parseHexColor(t.pillBg, this.colorCache);
    const pillBorder = parseHexColor(t.pillBorder, this.colorCache);
    const pillText = parseHexColor(t.pillText, this.colorCache);
    const cardSel = parseHexColor(t.cardSel, this.colorCache);
    const ctaBorder = parseHexColor(t.ctaBorder, this.colorCache);
    const cardBorder = parseHexColor(t.cardBorder, this.colorCache);
    const textCol = parseHexColor(t.text, this.colorCache);

    this.alpha = 255;
    // Studio radial backdrop
    const cx = 192;
    const cy = 112;
    for (let y = 0; y < LOGICAL_HEIGHT; y++) {
      const dy = (y - cy) / 132;
      const dy2 = dy * dy;
      const rowOff = y * LOGICAL_WIDTH * 4;
      for (let x = 0; x < LOGICAL_WIDTH; x++) {
        const dx = (x - cx) / 210;
        let g = 1 - Math.sqrt(dx * dx + dy2) * 0.88;
        if (g < 0) g = 0;
        g = g * g;
        const idx = rowOff + x * 4;
        this.pix[idx] = Math.round(bg.r + (glow.r - bg.r) * g);
        this.pix[idx + 1] = Math.round(bg.g + (glow.g - bg.g) * g);
        this.pix[idx + 2] = Math.round(bg.b + (glow.b - bg.b) * g);
        this.pix[idx + 3] = 255;
      }
    }

    // Header bar
    this.fillRect(0, 0, LOGICAL_WIDTH, 25, header);
    this.fillRect(0, 25, LOGICAL_WIDTH, 1, headerRule);
    this.drawText(12, 9, "GAYMBOIII OS", textCol, 1);

    const badge = "CARTRIDGE";
    const badgeW = badge.length * 6 + 7;
    this.fillRect(LOGICAL_WIDTH - 10 - badgeW, 7, badgeW, 11, pillBg);
    this.drawRectOutline(LOGICAL_WIDTH - 10 - badgeW, 7, badgeW, 11, pillBorder);
    this.drawText(LOGICAL_WIDTH - 10 - badgeW + 4, 9, badge, pillText, 1);

    // Beveled 192x144 cover frame
    const artW = 192;
    const artH = 144;
    const artX = (LOGICAL_WIDTH - artW) / 2;
    const artY = 38;
    const fx = artX - 5;
    const fy = artY - 5;
    const fw = artW + 10;
    const fh = artH + 10;

    this.fillRect(fx + 4, fy + 5, fw, fh, { r: 3, g: 2, b: 6, a: 185 });
    this.fillRect(fx, fy, fw, fh, cardSel);
    this.drawRectOutline(fx, fy, fw, fh, ctaBorder);
    this.fillRect(artX - 2, artY - 2, artW + 4, artH + 4, bg);
    this.drawRectOutline(artX - 2, artY - 2, artW + 4, artH + 4, cardBorder);

    // Title below frame
    const upTitle = title.toUpperCase();
    let tScale = 2;
    let tw = (upTitle.length * 6 - 1) * tScale;
    if (tw > LOGICAL_WIDTH - 24) {
      tScale = 1;
      tw = (upTitle.length * 6 - 1) * tScale;
    }
    const tx = Math.floor((LOGICAL_WIDTH - tw) / 2);
    const ty = fy + fh + 7;
    this.drawText(tx + 1, ty + 2, upTitle, { r: 8, g: 4, b: 16, a: 255 }, tScale);
    this.drawText(tx, ty, upTitle, textCol, tScale);

    // Subtitle pill
    const upSub = subtitle.toUpperCase();
    const sw = upSub.length * 6 - 1;
    const pw = sw + 14;
    const px = Math.floor((LOGICAL_WIDTH - pw) / 2);
    const py = LOGICAL_HEIGHT - 26;
    this.fillRect(px, py, pw, 13, pillBg);
    this.drawRectOutline(px, py, pw, 13, pillBorder);
    this.drawText(Math.floor((LOGICAL_WIDTH - sw) / 2), py + 3, upSub, pillText, 1);

    this.ctx.putImageData(this.imageData, 0, 0);

    // Overlay crisp nearest-neighbor cover art directly onto canvas if loaded
    if (coverImg && coverImg.complete && coverImg.naturalWidth > 0) {
      this.ctx.imageSmoothingEnabled = false;
      this.ctx.drawImage(coverImg, artX, artY, artW, artH);
    }
  }

  private clear(r: number, g: number, b: number) {
    const p = this.pix;
    for (let i = 0; i < p.length; i += 4) {
      p[i] = r;
      p[i + 1] = g;
      p[i + 2] = b;
      p[i + 3] = 255;
    }
  }

  private setPixel(x: number, y: number, col: RGBA) {
    if (x < 0 || y < 0 || x >= LOGICAL_WIDTH || y >= LOGICAL_HEIGHT) return;
    const a = (col.a * this.alpha) / 255;
    if (a <= 0) return;
    const idx = (y * LOGICAL_WIDTH + x) * 4;
    if (a >= 254.5) {
      this.pix[idx] = col.r;
      this.pix[idx + 1] = col.g;
      this.pix[idx + 2] = col.b;
      this.pix[idx + 3] = 255;
    } else {
      const f = a / 255;
      const inv = 1 - f;
      this.pix[idx] = Math.round(col.r * f + this.pix[idx] * inv);
      this.pix[idx + 1] = Math.round(col.g * f + this.pix[idx + 1] * inv);
      this.pix[idx + 2] = Math.round(col.b * f + this.pix[idx + 2] * inv);
      this.pix[idx + 3] = 255;
    }
  }

  private fillRect(x: number, y: number, w: number, h: number, col: RGBA) {
    const x0 = Math.max(0, x);
    const y0 = Math.max(0, y);
    const x1 = Math.min(LOGICAL_WIDTH, x + w);
    const y1 = Math.min(LOGICAL_HEIGHT, y + h);
    if (x0 >= x1 || y0 >= y1) return;

    const a = (col.a * this.alpha) / 255;
    if (a <= 0) return;

    const p = this.pix;
    if (a >= 254.5) {
      for (let py = y0; py < y1; py++) {
        let idx = (py * LOGICAL_WIDTH + x0) * 4;
        for (let px = x0; px < x1; px++) {
          p[idx] = col.r;
          p[idx + 1] = col.g;
          p[idx + 2] = col.b;
          p[idx + 3] = 255;
          idx += 4;
        }
      }
      return;
    }

    const f = a / 255;
    const inv = 1 - f;
    for (let py = y0; py < y1; py++) {
      let idx = (py * LOGICAL_WIDTH + x0) * 4;
      for (let px = x0; px < x1; px++) {
        p[idx] = Math.round(col.r * f + p[idx] * inv);
        p[idx + 1] = Math.round(col.g * f + p[idx + 1] * inv);
        p[idx + 2] = Math.round(col.b * f + p[idx + 2] * inv);
        p[idx + 3] = 255;
        idx += 4;
      }
    }
  }

  private drawRectOutline(x: number, y: number, w: number, h: number, col: RGBA) {
    this.fillRect(x, y, w, 1, col);
    this.fillRect(x, y + h - 1, w, 1, col);
    this.fillRect(x, y, 1, h, col);
    this.fillRect(x + w - 1, y, 1, h, col);
  }

  private drawText(x: number, y: number, text: string, col: RGBA, scale: number) {
    let curX = x;
    for (let i = 0; i < text.length; i++) {
      const glyph = FONT_5X7[text[i]] ?? FONT_5X7["?"];
      if (glyph) {
        for (let row = 0; row < 7; row++) {
          const bits = glyph[row];
          if (bits === 0) continue;
          for (let colIdx = 0; colIdx < 5; colIdx++) {
            if ((bits & (1 << (4 - colIdx))) !== 0) {
              if (scale === 1) {
                this.setPixel(curX + colIdx, y + row, col);
              } else {
                this.fillRect(curX + colIdx * scale, y + row * scale, scale, scale, col);
              }
            }
          }
        }
      }
      curX += 6 * scale;
    }
  }

  private blitSprite(
    sw: number,
    sh: number,
    pix: Uint8ClampedArray,
    left: number,
    top: number,
    scale: number,
    flip: boolean
  ) {
    const intScale = Math.round(scale);
    if (Math.abs(scale - intScale) < 1e-6 && intScale >= 1) {
      for (let sy = 0; sy < sh; sy++) {
        const dy = top + sy * intScale;
        if (dy + intScale <= 0 || dy >= LOGICAL_HEIGHT) continue;
        const rowOff = sy * sw;
        for (let sx = 0; sx < sw; sx++) {
          const srcX = flip ? sw - 1 - sx : sx;
          const off = (rowOff + srcX) * 4;
          const a = pix[off + 3];
          if (a === 0) continue;
          const col = { r: pix[off], g: pix[off + 1], b: pix[off + 2], a };
          const dx = left + sx * intScale;
          if (intScale === 1) {
            this.setPixel(dx, dy, col);
          } else {
            this.fillRect(dx, dy, intScale, intScale, col);
          }
        }
      }
      return;
    }

    const dw = Math.round(sw * scale);
    const dh = Math.round(sh * scale);
    if (dw <= 0 || dh <= 0) return;
    for (let py = 0; py < dh; py++) {
      const dy = top + py;
      if (dy < 0 || dy >= LOGICAL_HEIGHT) continue;
      const sy = Math.floor((py * sh) / dh);
      const rowOff = sy * sw;
      for (let px = 0; px < dw; px++) {
        const dx = left + px;
        if (dx < 0 || dx >= LOGICAL_WIDTH) continue;
        const sx = Math.floor((px * sw) / dw);
        const srcX = flip ? sw - 1 - sx : sx;
        const off = (rowOff + srcX) * 4;
        const a = pix[off + 3];
        if (a !== 0) {
          this.setPixel(dx, dy, { r: pix[off], g: pix[off + 1], b: pix[off + 2], a });
        }
      }
    }
  }

  private drawPixelCircle(cx: number, cy: number, radius: number, col: RGBA, filled: boolean) {
    const rr = Math.max(0, Math.round(radius));
    if (filled) {
      for (let dy = -rr; dy <= rr; dy++) {
        const dx = Math.floor(Math.sqrt(rr * rr - dy * dy));
        this.fillRect(cx - dx, cy + dy, dx * 2 + 1, 1, col);
      }
      return;
    }
    const lim = Math.ceil((rr * Math.SQRT2) / 2);
    for (let x = 0; x <= lim; x++) {
      const y = Math.round(Math.sqrt(rr * rr - x * x));
      this.setPixel(cx + x, cy + y, col);
      this.setPixel(cx + y, cy + x, col);
      this.setPixel(cx - x, cy + y, col);
      this.setPixel(cx - y, cy + x, col);
      this.setPixel(cx + x, cy - y, col);
      this.setPixel(cx + y, cy - x, col);
      this.setPixel(cx - x, cy - y, col);
      this.setPixel(cx - y, cy - x, col);
    }
  }

  private drawPixelLine(x1: number, y1: number, x2: number, y2: number, thickness: number, col: RGBA) {
    const steps = Math.max(1, Math.round(Math.max(Math.abs(x2 - x1), Math.abs(y2 - y1))));
    const o = Math.floor(thickness / 2);
    for (let i = 0; i <= steps; i++) {
      const t = i / steps;
      const x = Math.round(x1 + (x2 - x1) * t);
      const y = Math.round(y1 + (y2 - y1) * t);
      if (thickness === 1) {
        this.setPixel(x, y, col);
      } else {
        this.fillRect(x - o, y - o, thickness, thickness, col);
      }
    }
  }
}
