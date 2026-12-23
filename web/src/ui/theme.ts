import { THEMES, THEME_BY_PROTO, type ThemePalette } from "./themes.generated";

export { THEMES, THEME_BY_PROTO, type ThemePalette };

export function findTheme(protoOrId?: string | null): ThemePalette {
  const raw = (protoOrId ?? "").trim();
  if (raw && THEME_BY_PROTO[raw]) {
    return THEME_BY_PROTO[raw];
  }
  const byProto = "COLOR_THEME_" + raw.toUpperCase();
  if (THEME_BY_PROTO[byProto]) {
    return THEME_BY_PROTO[byProto];
  }
  return THEMES[0];
}

export function applyThemeToDocument(protoOrId?: string | null): ThemePalette {
  const p = findTheme(protoOrId);
  const r = document.documentElement.style;
  r.setProperty("--bg", p.bg);
  r.setProperty("--glow", p.glow);
  r.setProperty("--header", p.header);
  r.setProperty("--header-rule", p.headerRule);
  r.setProperty("--panel", p.panel);
  r.setProperty("--panel-border", p.panelBorder);
  r.setProperty("--panel-sheen", p.panelSheen);
  r.setProperty("--divider", p.divider);
  r.setProperty("--pill-bg", p.pillBg);
  r.setProperty("--pill-border", p.pillBorder);
  r.setProperty("--pill-text", p.pillText);
  r.setProperty("--row-sel", p.rowSel);
  r.setProperty("--row-sel-border", p.rowSelBorder);
  r.setProperty("--text", p.text);
  r.setProperty("--text-sec", p.textSec);
  r.setProperty("--muted", p.muted);
  r.setProperty("--card", p.card);
  r.setProperty("--card-border", p.cardBorder);
  r.setProperty("--card-ridge", p.cardRidge);
  r.setProperty("--card-sel", p.cardSel);
  r.setProperty("--dock", p.dock);
  r.setProperty("--dock-border", p.dockBorder);
  r.setProperty("--cta", p.cta);
  r.setProperty("--cta-border", p.ctaBorder);
  r.setProperty("--slider-lo", p.sliderLo);
  r.setProperty("--slider-hi", p.sliderHi);
  r.setProperty("--slider-empty", p.sliderEmpty);
  r.setProperty("--swatch", p.swatch);
  r.setProperty("--mono-top", p.monoTop);
  r.setProperty("--word-rim", p.wordRim);
  r.setProperty("--mono-deep", p.monoDeep);
  r.setProperty("--chrome", p.chrome);
  return p;
}
