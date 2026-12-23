package parentconn

const portalHTMLTemplate = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<title>GAYMBOIII Parent</title>
<style>
  :root {
    --bg: #0c061a;
    --glow: #28104e;
    --header: #180d34;
    --header-rule: #7442e0;
    --panel: #100922;
    --panel-border: #9258f8;
    --panel-sheen: rgba(206, 174, 255, 0.42);
    --divider: #482a88;
    --pill-bg: #2c165c;
    --pill-border: #7448ce;
    --pill-text: #c6aef8;
    --row-sel: #582ab2;
    --row-sel-border: #ba8cff;
    --text: #f8f4ff;
    --text-sec: #c4b8e4;
    --muted: #8e78c6;
    --card: #180d34;
    --card-border: #482a88;
    --card-ridge: #2a1856;
    --card-sel: #261452;
    --dock: #140b2c;
    --dock-border: #4c2c92;
    --cta: #6a34d6;
    --cta-border: #dabeff;
    --slider-lo: #7e42ff;
    --slider-hi: #deccff;
    --slider-empty: #281848;
    --swatch: #a86cff;
    --mono-top: #ac76ff;
    --word-rim: #b07aff;
    --mono-deep: #7e42e8;
    --chrome: #f4eeff;
    --ok: #5ce088;
    --danger: #f26480;
    --danger-bg: rgba(242, 100, 128, 0.16);
  }
  * { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
  html, body { margin: 0; padding: 0; }
  body {
    background: radial-gradient(ellipse at 50% 0%, var(--glow) 0%, var(--bg) 68%);
    background-attachment: fixed;
    color: var(--text);
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Rounded", "Segoe UI", Roboto, sans-serif;
    min-height: 100vh;
    padding-bottom: 36px;
  }
  .mono {
    font-family: ui-monospace, "SF Mono", Menlo, Consolas, monospace;
    letter-spacing: 0.06em;
  }

  /* Top GAYMBOIII OS Header Bar — mirrors drawLibrary / sysMenu header */
  .topbar {
    position: sticky;
    top: 0;
    z-index: 30;
    background: var(--header);
    border-bottom: 2px solid var(--header-rule);
    box-shadow: 0 4px 0 rgba(2, 1, 6, 0.45);
  }
  .topbar-inner {
    max-width: 500px;
    margin: 0 auto;
    padding: 10px 14px;
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
  }
  .brand-wrap {
    display: flex;
    align-items: center;
    gap: 9px;
    min-width: 0;
  }
  .emblem {
    width: 26px;
    height: 26px;
    flex: 0 0 auto;
    image-rendering: pixelated;
  }
  .brand-name {
    font-weight: 900;
    font-size: 1rem;
    letter-spacing: 0.1em;
    color: var(--text);
    white-space: nowrap;
  }
  .badge-pill {
    font-size: 0.65rem;
    font-weight: 800;
    letter-spacing: 0.09em;
    padding: 3px 7px;
    border-radius: 2px;
    background: var(--pill-bg);
    border: 1px solid var(--pill-border);
    color: var(--pill-text);
    text-transform: uppercase;
    white-space: nowrap;
  }
  .top-right {
    display: flex;
    align-items: center;
    gap: 10px;
    flex: 0 0 auto;
  }
  .batt-wrap {
    display: inline-flex;
    align-items: center;
    gap: 5px;
    font-size: 0.76rem;
    font-weight: 800;
    color: var(--text-sec);
  }
  .batt-icon {
    position: relative;
    width: 24px;
    height: 12px;
    border: 2px solid var(--text-sec);
    border-radius: 1px;
    padding: 1px;
    display: flex;
    align-items: stretch;
  }
  .batt-icon::after {
    content: "";
    position: absolute;
    right: -4px;
    top: 2px;
    width: 2px;
    height: 4px;
    background: var(--text-sec);
  }
  .batt-fill {
    height: 100%;
    background: var(--ok);
    width: 0%;
    transition: width 250ms ease;
  }
  .live-chip {
    display: inline-flex;
    align-items: center;
    gap: 5px;
    font-size: 0.68rem;
    font-weight: 800;
    letter-spacing: 0.08em;
    padding: 3px 8px;
    border-radius: 2px;
    background: var(--pill-bg);
    border: 1px solid var(--pill-border);
    color: var(--ok);
    text-transform: uppercase;
  }
  .live-chip.locked { color: var(--pill-text); }
  .live-chip.saving { color: var(--slider-hi); }
  .live-chip.offline { color: var(--danger); border-color: var(--danger); }
  .dot {
    width: 6px;
    height: 6px;
    background: currentColor;
    border-radius: 1px;
  }

  /* Main Container */
  .wrap {
    max-width: 500px;
    margin: 0 auto;
    padding: 12px 14px 0;
  }

  /* Calm status feedback strip */
  #toast {
    min-height: 20px;
    margin: 2px 0 10px;
    text-align: center;
    font-size: 0.82rem;
    font-weight: 700;
    color: var(--pill-text);
    transition: opacity 200ms ease;
  }

  /* Console Dock Navigation Tabs */
  .dock-tabs {
    display: grid;
    grid-template-columns: repeat(4, 1fr);
    gap: 6px;
    background: var(--dock);
    border: 2px solid var(--dock-border);
    border-radius: 3px;
    padding: 5px;
    margin-bottom: 14px;
    box-shadow: 4px 4px 0 rgba(2, 1, 6, 0.65);
  }
  .tab-btn {
    min-height: 40px;
    border: 1px solid transparent;
    border-radius: 2px;
    background: transparent;
    color: var(--text-sec);
    font-size: 0.72rem;
    font-weight: 800;
    letter-spacing: 0.08em;
    text-transform: uppercase;
    cursor: pointer;
    padding: 6px 4px;
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    gap: 2px;
    flex: 1 1 auto;
  }
  .tab-btn.active {
    background: var(--row-sel);
    border-color: var(--row-sel-border);
    color: var(--text);
  }
  .tab-ico { font-size: 0.95rem; line-height: 1; }

  /* Crisp Handheld Console Panels — mirrors sysMenu modal panel */
  .panel {
    background: var(--panel);
    border: 2px solid var(--panel-border);
    border-radius: 3px;
    margin-bottom: 14px;
    box-shadow: inset 0 1px 0 var(--panel-sheen), 4px 4px 0 rgba(2, 1, 6, 0.72);
    overflow: hidden;
  }
  .panel-head {
    background: var(--header);
    border-bottom: 1px solid var(--divider);
    padding: 9px 13px;
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
  }
  .panel-title {
    margin: 0;
    font-size: 0.76rem;
    font-weight: 900;
    letter-spacing: 0.1em;
    text-transform: uppercase;
    color: var(--text);
  }
  .panel-body {
    padding: 13px;
  }

  .help {
    font-size: 0.82rem;
    line-height: 1.42;
    color: var(--text-sec);
    margin: 0 0 12px 0;
  }
  .sub {
    font-size: 0.78rem;
    color: var(--muted);
    line-height: 1.38;
  }

  /* Colorway Swatch Grid */
  .swatches {
    display: grid;
    grid-template-columns: repeat(5, 1fr);
    gap: 6px;
    margin-bottom: 14px;
  }
  .swatch-btn {
    min-height: 54px;
    border: 2px solid var(--card-border);
    border-radius: 3px;
    background: var(--card);
    color: var(--text-sec);
    padding: 7px 2px;
    cursor: pointer;
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    gap: 5px;
    font-size: 0.68rem;
    font-weight: 800;
    letter-spacing: 0.04em;
    text-transform: uppercase;
  }
  .swatch-btn.active {
    background: var(--row-sel);
    border-color: var(--row-sel-border);
    color: var(--text);
    box-shadow: 0 0 0 1px var(--panel-sheen);
  }
  .swatch-dot {
    width: 16px;
    height: 16px;
    border-radius: 2px;
    border: 2px solid rgba(255, 255, 255, 0.72);
    box-shadow: 0 1px 0 rgba(0, 0, 0, 0.5);
  }

  /* Retro Inline Slider Rows (matches sysMenu volume/brightness bars) */
  .slider-block {
    margin-bottom: 14px;
  }
  .slider-head {
    display: flex;
    justify-content: space-between;
    align-items: baseline;
    margin-bottom: 7px;
  }
  .slider-label {
    font-size: 0.86rem;
    font-weight: 800;
    color: var(--text);
  }
  .slider-val {
    font-size: 0.82rem;
    font-weight: 900;
    color: var(--pill-text);
  }
  input[type=range].console-range {
    -webkit-appearance: none;
    appearance: none;
    width: 100%;
    height: 16px;
    border-radius: 2px;
    border: 2px solid var(--card-border);
    background: var(--slider-empty);
    outline: none;
    cursor: pointer;
  }
  input[type=range].console-range::-webkit-slider-thumb {
    -webkit-appearance: none;
    appearance: none;
    width: 24px;
    height: 24px;
    border-radius: 2px;
    background: var(--text);
    border: 2px solid var(--panel-border);
    box-shadow: 2px 2px 0 rgba(0, 0, 0, 0.65);
    cursor: pointer;
  }
  input[type=range].console-range::-moz-range-thumb {
    width: 22px;
    height: 22px;
    border-radius: 2px;
    background: var(--text);
    border: 2px solid var(--panel-border);
    box-shadow: 2px 2px 0 rgba(0, 0, 0, 0.65);
    cursor: pointer;
  }

  /* Retro Console Toggle Switch */
  .toggle-row {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 12px;
    padding: 10px 11px;
    background: var(--card);
    border: 1px solid var(--card-border);
    border-radius: 3px;
    cursor: pointer;
    margin-bottom: 10px;
  }
  .toggle-row:last-child { margin-bottom: 0; }
  .toggle-text { min-width: 0; }
  .toggle-title { font-size: 0.9rem; font-weight: 700; color: var(--text); }
  .toggle-desc { font-size: 0.76rem; color: var(--text-sec); margin-top: 2px; }
  .switch {
    position: relative;
    width: 58px;
    height: 30px;
    flex: 0 0 auto;
  }
  .switch input {
    opacity: 0;
    width: 0;
    height: 0;
    position: absolute;
  }
  .switch-track {
    position: absolute;
    inset: 0;
    background: var(--bg);
    border: 2px solid var(--card-border);
    border-radius: 3px;
    transition: background-color 140ms ease, border-color 140ms ease;
  }
  .switch-track::before {
    content: "OFF";
    position: absolute;
    right: 5px;
    top: 50%;
    transform: translateY(-50%);
    font-family: ui-monospace, "SF Mono", Menlo, monospace;
    font-size: 0.58rem;
    font-weight: 900;
    letter-spacing: 0.04em;
    color: var(--muted);
  }
  .switch-track::after {
    content: "";
    position: absolute;
    left: 2px;
    top: 2px;
    width: 22px;
    height: 22px;
    background: var(--text-sec);
    border-radius: 2px;
    transition: transform 140ms ease, background-color 140ms ease;
  }
  .switch input:checked + .switch-track {
    background: var(--ok);
    border-color: var(--text);
  }
  .switch input:checked + .switch-track::before {
    content: "ON";
    left: 7px;
    right: auto;
    color: var(--bg);
  }
  .switch input:checked + .switch-track::after {
    transform: translateX(28px);
    background: var(--bg);
  }

  /* Buttons */
  .row { display: flex; gap: 8px; flex-wrap: wrap; align-items: center; }
  .grid2 { display: grid; grid-template-columns: 1fr 1fr; gap: 10px; }
  .btn, .btn-link {
    flex: 1 1 auto;
    min-height: 44px;
    padding: 10px 13px;
    border-radius: 3px;
    border: 2px solid var(--card-border);
    background: var(--card);
    color: var(--text);
    font-weight: 800;
    font-size: 0.84rem;
    letter-spacing: 0.04em;
    cursor: pointer;
    text-align: center;
    text-decoration: none;
    display: inline-flex;
    align-items: center;
    justify-content: center;
    gap: 6px;
    box-shadow: 2px 2px 0 rgba(2, 1, 6, 0.55);
  }
  .btn:active, .btn-link:active { transform: translate(1px, 1px); box-shadow: 1px 1px 0 rgba(2, 1, 6, 0.55); }
  .btn.primary {
    background: var(--cta);
    border-color: var(--cta-border);
    color: var(--text);
  }
  .btn.danger {
    background: var(--danger-bg);
    border-color: var(--danger);
    color: #ffb8c6;
  }
  .btn.sm {
    min-height: 34px;
    padding: 6px 10px;
    font-size: 0.76rem;
    flex: 0 0 auto;
  }

  /* Inputs & Selects */
  .field { margin-bottom: 12px; }
  .field:last-child { margin-bottom: 0; }
  .field label {
    display: flex;
    justify-content: space-between;
    font-size: 0.8rem;
    font-weight: 700;
    color: var(--text-sec);
    margin-bottom: 5px;
  }
  input[type=text], input[type=password], input[type=number], input[type=time], select {
    width: 100%;
    min-height: 42px;
    padding: 9px 11px;
    border-radius: 3px;
    border: 2px solid var(--card-border);
    background: var(--bg);
    color: var(--text);
    font-size: 0.94rem;
    outline: none;
  }
  input:focus, select:focus { border-color: var(--row-sel-border); }

  /* Big Status Readout Box (Time / Clock) */
  .hero-stat {
    background: var(--card);
    border: 1px solid var(--card-border);
    border-radius: 3px;
    padding: 12px;
    display: flex;
    align-items: center;
    justify-content: space-between;
    margin-bottom: 12px;
  }
  .hero-stat .k { font-size: 0.74rem; font-weight: 800; letter-spacing: 0.08em; text-transform: uppercase; color: var(--muted); }
  .hero-stat .v { font-size: 1.25rem; font-weight: 900; color: var(--text); margin-top: 2px; }

  /* Cartridge Cards (mirrors GAYMBOIII Library shelf cartridges) */
  .cart-card {
    background: var(--card);
    border: 2px solid var(--card-border);
    border-top: 5px solid var(--card-ridge);
    border-radius: 3px;
    padding: 10px;
    margin-bottom: 10px;
    box-shadow: 3px 3px 0 rgba(2, 1, 6, 0.55);
  }
  .cart-card:last-child { margin-bottom: 0; }
  .cart-card.hidden-game { opacity: 0.62; }
  .cart-main {
    display: flex;
    gap: 11px;
    align-items: center;
  }
  .cart-cover {
    width: 72px;
    height: 54px;
    border-radius: 2px;
    border: 2px solid var(--divider);
    image-rendering: pixelated;
    background: var(--bg);
    flex: 0 0 auto;
    object-fit: cover;
  }
  .cart-info { flex: 1 1 auto; min-width: 0; }
  .cart-title {
    font-weight: 800;
    font-size: 0.95rem;
    color: var(--text);
    display: flex;
    align-items: center;
    flex-wrap: wrap;
    gap: 6px;
  }
  .esrb-tag {
    display: inline-block;
    font-size: 0.64rem;
    font-weight: 900;
    letter-spacing: 0.04em;
    padding: 2px 5px;
    border-radius: 2px;
    background: var(--pill-bg);
    border: 1px solid var(--pill-border);
    color: var(--pill-text);
  }
  .cart-meta {
    font-size: 0.76rem;
    color: var(--text-sec);
    margin-top: 3px;
  }
  .cart-rules {
    margin-top: 9px;
    padding-top: 9px;
    border-top: 1px solid var(--divider);
  }
  .cart-rules summary {
    font-size: 0.76rem;
    font-weight: 700;
    color: var(--pill-text);
    cursor: pointer;
    list-style: none;
    display: flex;
    align-items: center;
    justify-content: space-between;
  }
  .cart-rules summary::-webkit-details-marker { display: none; }
  .cart-rules-body { margin-top: 10px; }

  /* Selectable Radio Option Cards (Wi-Fi Mode — unmistakable checked state) */
  .mode-card {
    display: flex;
    align-items: flex-start;
    gap: 11px;
    padding: 11px 12px;
    border: 2px solid var(--card-border);
    border-left-width: 5px;
    border-radius: 3px;
    background: var(--bg);
    margin-bottom: 9px;
    cursor: pointer;
    opacity: 0.76;
    transition: background-color 140ms ease, border-color 140ms ease, opacity 140ms ease;
  }
  .mode-card:last-child { margin-bottom: 0; }
  .mode-card.active {
    background: var(--row-sel);
    border-color: var(--row-sel-border);
    border-left-color: var(--ok);
    opacity: 1;
    box-shadow: 3px 3px 0 rgba(2, 1, 6, 0.55);
  }
  .mode-bullet {
    width: 22px;
    height: 22px;
    margin-top: 1px;
    border: 2px solid var(--muted);
    border-radius: 50%;
    background: var(--panel);
    flex: 0 0 auto;
    display: flex;
    align-items: center;
    justify-content: center;
    font-size: 0.85rem;
    font-weight: 900;
    line-height: 1;
    color: transparent;
  }
  .mode-card.active .mode-bullet {
    border-color: var(--ok);
    background: var(--ok);
    color: var(--bg);
  }
  .mode-bullet::after { content: "\2713"; }
  .mode-content { flex: 1 1 auto; min-width: 0; }
  .mode-head {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
  }
  .mode-title { font-size: 0.9rem; font-weight: 800; color: var(--text); }
  .mode-tag {
    display: none;
    font-family: ui-monospace, "SF Mono", Menlo, monospace;
    font-size: 0.62rem;
    font-weight: 900;
    letter-spacing: 0.08em;
    padding: 2px 6px;
    border-radius: 2px;
    background: var(--ok);
    color: var(--bg);
    flex: 0 0 auto;
  }
  .mode-card.active .mode-tag { display: inline-block; }
  .mode-desc { font-size: 0.77rem; color: var(--text-sec); margin-top: 3px; line-height: 1.38; }

  /* Subtle Advanced Drawer */
  details.advanced {
    margin-top: 6px;
    border: 1px solid var(--card-border);
    border-radius: 3px;
    background: var(--dock);
  }
  details.advanced > summary {
    padding: 11px 13px;
    font-size: 0.76rem;
    font-weight: 800;
    letter-spacing: 0.08em;
    text-transform: uppercase;
    color: var(--muted);
    cursor: pointer;
  }
  .adv-body {
    padding: 0 13px 13px;
    border-top: 1px solid var(--divider);
  }
  .adv-section {
    padding-top: 12px;
    margin-top: 12px;
    border-top: 1px solid var(--divider);
  }
  .adv-section:first-child { border-top: none; margin-top: 0; }
  .pub-row {
    background: var(--card);
    border: 1px solid var(--card-border);
    border-radius: 3px;
    padding: 9px;
    margin-bottom: 8px;
    font-size: 0.8rem;
  }
  .pub-key {
    font-family: ui-monospace, Menlo, monospace;
    font-size: 0.68rem;
    color: var(--muted);
    word-break: break-all;
    margin-top: 4px;
  }
  pre {
    background: var(--bg);
    border: 1px solid var(--card-border);
    border-radius: 3px;
    padding: 9px;
    font-size: 0.7rem;
    overflow-x: auto;
    color: var(--text-sec);
    max-height: 200px;
    margin: 8px 0 0;
  }
  .muted-block { opacity: 0.52; pointer-events: none; }
</style>
</head>
<body>

<div class="topbar">
  <div class="topbar-inner">
    <div class="brand-wrap">
      <!-- Exact 12x12 pixel G emblem matching GAYMBOIII handheld header -->
      <svg class="emblem" viewBox="0 0 12 12" shape-rendering="crispEdges" aria-hidden="true">
        <rect x="0" y="0" width="12" height="12" fill="var(--pill-bg)"/>
        <path d="M0 0h12v1H0zM0 11h12v1H0zM0 0h1v12H0zM11 0h1v12h-1z" fill="var(--mono-top)"/>
        <rect x="2" y="2" width="8" height="2" fill="var(--word-rim)"/>
        <rect x="2" y="2" width="2" height="8" fill="var(--mono-top)"/>
        <rect x="2" y="8" width="8" height="2" fill="var(--mono-deep)"/>
        <rect x="8" y="5" width="2" height="5" fill="var(--chrome)"/>
        <rect x="6" y="5" width="4" height="2" fill="var(--chrome)"/>
      </svg>
      <span class="brand-name mono">GAYMBOIII</span>
      <span class="badge-pill mono">PARENT</span>
    </div>
    <div class="top-right">
      <div class="batt-wrap mono" id="battWrap" style="display:none">
        <span id="stBatt">--%</span>
        <span class="batt-icon"><span class="batt-fill" id="battFill"></span></span>
      </div>
      <div class="live-chip mono" id="connPill"><span class="dot"></span><span id="connText">LIVE</span></div>
    </div>
  </div>
</div>

<div class="wrap">
  <div id="toast"></div>

  <!-- Parent Passcode Lock Screen -->
  <div class="panel" id="lockCard" style="display:none">
    <div class="panel-head">
      <h2 class="panel-title mono">Parent Passcode</h2>
      <span class="badge-pill mono">LOCKED</span>
    </div>
    <div class="panel-body">
      <p class="help">Enter your parent passcode to manage games, play time, and console settings.</p>
      <form id="unlockForm" onsubmit="unlockPortal(event)" autocomplete="on">
        <input type="text" name="username" value="gaymboiii-parent" autocomplete="username" style="position:absolute;left:-9999px;width:1px;height:1px;opacity:0" tabindex="-1" aria-hidden="true">
        <div class="field">
          <label for="inUnlockPass">Passcode</label>
          <input type="password" id="inUnlockPass" name="password" autocomplete="current-password" placeholder="Enter your passcode" required>
        </div>
        <div class="row">
          <button type="submit" class="btn primary mono" id="btnUnlock">UNLOCK</button>
        </div>
        <div class="sub" id="lockMsg" style="color:#ffb8c6;margin-top:8px"></div>
      </form>
    </div>
  </div>

  <!-- First-Time Setup: Prompt Parent to Create Passcode -->
  <div class="panel" id="setupCard" style="display:none">
    <div class="panel-head">
      <h2 class="panel-title mono">Create Parent Passcode</h2>
      <span class="badge-pill mono">FIRST SETUP</span>
    </div>
    <div class="panel-body">
      <p class="help">Welcome! Create a parent passcode so kids can't change play limits, Wi-Fi settings, or games on this GAYMBOIII. Your phone can save it for 1-tap Face ID or Touch ID next time.</p>
      <form id="setupPassForm" onsubmit="setupPasscode(event)" autocomplete="on">
        <input type="text" name="username" value="gaymboiii-parent" autocomplete="username" style="position:absolute;left:-9999px;width:1px;height:1px;opacity:0" tabindex="-1" aria-hidden="true">
        <div class="field">
          <label for="inSetupPass">Choose a Passcode (4+ characters)</label>
          <input type="password" id="inSetupPass" name="new-password" autocomplete="new-password" placeholder="e.g. a PIN or short phrase" required>
        </div>
        <div class="field">
          <label for="inSetupConf">Confirm Passcode</label>
          <input type="password" id="inSetupConf" name="confirm-password" autocomplete="new-password" placeholder="Enter passcode again" required>
        </div>
        <div class="row" style="margin-top:12px">
          <button type="submit" class="btn primary mono">SAVE PASSCODE &amp; CONTINUE</button>
        </div>
        <div class="sub" id="setupMsg" style="color:#ffb8c6;margin-top:8px"></div>
        <div style="text-align:center;margin-top:12px">
          <button type="button" class="btn sm" style="background:transparent;border-color:transparent;box-shadow:none;color:var(--muted)" onclick="skipPasscodeSetup()">Skip for now</button>
        </div>
      </form>
    </div>
  </div>

  <!-- Unlocked Companion Portal -->
  <div id="portalBody" style="display:none">

    <!-- 4-Tab Console Dock -->
    <nav class="dock-tabs" role="tablist">
      <button class="tab-btn active mono" data-tab="console" onclick="openTab('console')">
        <span class="tab-ico">&#9635;</span><span>Console</span>
      </button>
      <button class="tab-btn mono" data-tab="time" onclick="openTab('time')">
        <span class="tab-ico">&#9201;</span><span>Time</span>
      </button>
      <button class="tab-btn mono" data-tab="games" onclick="openTab('games')">
        <span class="tab-ico">&#9654;</span><span>Games</span>
      </button>
      <button class="tab-btn mono" data-tab="safety" onclick="openTab('safety')">
        <span class="tab-ico">&#128274;</span><span>Safety</span>
      </button>
    </nav>

    <!-- TAB 1: CONSOLE (Look, Sound, Quick Actions) -->
    <section id="tab-console">
      <div class="panel">
        <div class="panel-head">
          <h2 class="panel-title mono">Look &amp; Sound</h2>
          <span class="badge-pill mono" id="stTheme">PURPLE</span>
        </div>
        <div class="panel-body">
          <div class="slider-head" style="margin-bottom:8px">
            <span class="slider-label">Console Color</span>
          </div>
          <div class="swatches">
            <button class="swatch-btn" data-theme="COLOR_THEME_PURPLE" onclick="pickTheme('COLOR_THEME_PURPLE', true)">
              <span class="swatch-dot" style="background:#a86cff"></span><span>Purple</span>
            </button>
            <button class="swatch-btn" data-theme="COLOR_THEME_RUBY" onclick="pickTheme('COLOR_THEME_RUBY', true)">
              <span class="swatch-dot" style="background:#f84262"></span><span>Ruby</span>
            </button>
            <button class="swatch-btn" data-theme="COLOR_THEME_TEAL" onclick="pickTheme('COLOR_THEME_TEAL', true)">
              <span class="swatch-dot" style="background:#20e2a8"></span><span>Teal</span>
            </button>
            <button class="swatch-btn" data-theme="COLOR_THEME_STEALTH" onclick="pickTheme('COLOR_THEME_STEALTH', true)">
              <span class="swatch-dot" style="background:#b8bcc6"></span><span>Stealth</span>
            </button>
            <button class="swatch-btn" data-theme="COLOR_THEME_FOREST" onclick="pickTheme('COLOR_THEME_FOREST', true)">
              <span class="swatch-dot" style="background:#2cc668"></span><span>Forest</span>
            </button>
          </div>

          <div class="slider-block">
            <div class="slider-head">
              <span class="slider-label">Screen Brightness</span>
              <span class="slider-val mono" id="lblBri">80%</span>
            </div>
            <input type="range" class="console-range" id="inBri" min="10" max="100" step="5" value="80"
              oninput="onSliderInput('inBri','lblBri','Brightness set to '+this.value+'%')"
              onchange="scheduleSave(0,'Brightness set to '+this.value+'%')">
          </div>

          <div class="slider-block">
            <div class="slider-head">
              <span class="slider-label">Speaker Volume</span>
              <span class="slider-val mono" id="lblVol">50%</span>
            </div>
            <input type="range" class="console-range" id="inVol" min="0" max="100" step="5" value="50"
              oninput="onSliderInput('inVol','lblVol','Volume set to '+this.value+'%')"
              onchange="scheduleSave(0,'Volume set to '+this.value+'%')">
          </div>

          <label class="toggle-row">
            <div class="toggle-text">
              <div class="toggle-title">Mute Speaker</div>
              <div class="toggle-desc">Silence all game and menu sounds</div>
            </div>
            <span class="switch"><input type="checkbox" id="inMute" onchange="scheduleSave(0,this.checked?'Speaker muted':'Speaker unmuted')"><span class="switch-track"></span></span>
          </label>
        </div>
      </div>

      <div class="panel">
        <div class="panel-head">
          <h2 class="panel-title mono">Quick Tools</h2>
          <span class="badge-pill mono" id="stClock">--:--</span>
        </div>
        <div class="panel-body">
          <p class="help">Keep the console clock accurate for bedtime and daily limits, or play a chime to test the connection.</p>
          <div class="row">
            <button class="btn primary" onclick="syncTime()">Match Phone Clock</button>
            <button class="btn" onclick="pingConsole()">Play Chime</button>
          </div>
        </div>
      </div>
    </section>

    <!-- TAB 2: TIME (Timer, Daily Limits, Bedtime) -->
    <section id="tab-time" style="display:none">
      <div class="panel">
        <div class="panel-head">
          <h2 class="panel-title mono">Play Timer</h2>
          <span class="badge-pill mono" id="stTimerBadge">OFF</span>
        </div>
        <div class="panel-body">
          <div class="hero-stat">
            <div>
              <div class="k mono">Time Remaining</div>
              <div class="v mono" id="stTimer">No timer running</div>
            </div>
            <button class="btn sm" id="btnClearTimer" onclick="clearSession()" style="display:none">Clear</button>
          </div>
          <div class="row">
            <button class="btn primary" onclick="addSession(15)">+15 min</button>
            <button class="btn primary" onclick="addSession(30)">+30 min</button>
            <button class="btn primary" onclick="addSession(60)">+1 hour</button>
          </div>
        </div>
      </div>

      <div class="panel">
        <div class="panel-head">
          <h2 class="panel-title mono">Daily Limits</h2>
        </div>
        <div class="panel-body">
          <p class="help">Choose how long kids can play each day. Learning games can be exempted on the Games tab.</p>
          <div class="grid2">
            <div class="field">
              <label for="inWeekday">School Days (Mon&ndash;Fri)</label>
              <select id="inWeekday" onchange="scheduleSave(0,'School-day limit updated')">
                <option value="0">No limit</option>
                <option value="15">15 minutes</option>
                <option value="30">30 minutes</option>
                <option value="45">45 minutes</option>
                <option value="60">1 hour</option>
                <option value="90">1.5 hours</option>
                <option value="120">2 hours</option>
                <option value="180">3 hours</option>
              </select>
            </div>
            <div class="field">
              <label for="inWeekend">Weekends (Sat&ndash;Sun)</label>
              <select id="inWeekend" onchange="scheduleSave(0,'Weekend limit updated')">
                <option value="0">No limit</option>
                <option value="30">30 minutes</option>
                <option value="45">45 minutes</option>
                <option value="60">1 hour</option>
                <option value="90">1.5 hours</option>
                <option value="120">2 hours</option>
                <option value="180">3 hours</option>
                <option value="240">4 hours</option>
              </select>
            </div>
          </div>
        </div>
      </div>

      <div class="panel">
        <div class="panel-head">
          <h2 class="panel-title mono">Bedtime</h2>
        </div>
        <div class="panel-body">
          <label class="toggle-row" style="margin-bottom:12px">
            <div class="toggle-text">
              <div class="toggle-title">Quiet Hours at Bedtime</div>
              <div class="toggle-desc">Pause gameplay overnight</div>
            </div>
            <span class="switch"><input type="checkbox" id="inBedEn" onchange="updateBedtimeUI();scheduleSave(0,this.checked?'Bedtime enabled':'Bedtime turned off')"><span class="switch-track"></span></span>
          </label>
          <div class="grid2" id="bedtimeTimes">
            <div class="field">
              <label for="inBedStart">Bedtime Starts</label>
              <input type="time" id="inBedStart" value="20:00" onchange="scheduleSave(0,'Bedtime schedule updated')">
            </div>
            <div class="field">
              <label for="inBedEnd">Morning Wake-Up</label>
              <input type="time" id="inBedEnd" value="07:00" onchange="scheduleSave(0,'Bedtime schedule updated')">
            </div>
          </div>
        </div>
      </div>
    </section>

    <!-- TAB 3: GAMES (Unified Cartridge Library + Add More Games) -->
    <section id="tab-games" style="display:none">
      <div class="panel">
        <div class="panel-head">
          <h2 class="panel-title mono">On This Console</h2>
          <span class="badge-pill mono" id="cartCount">0 GAMES</span>
        </div>
        <div class="panel-body">
          <div id="cartList" class="sub">Loading games...</div>
        </div>
      </div>

      <div class="panel">
        <div class="panel-head">
          <h2 class="panel-title mono">Get More Games</h2>
        </div>
        <div class="panel-body">
          <p class="help">Browse verified games to add to your child's console, or install a game file saved on your phone.</p>
          <div class="row" style="margin-bottom:12px">
            <button class="btn primary" onclick="discoverCartridges()">Check for New Games</button>
            <button class="btn" onclick="document.getElementById('upCartFile').click()">Add Game File</button>
            <input type="file" id="upCartFile" accept=".gz,.tgz,.gbcart.tar.gz,application/gzip,application/octet-stream" style="display:none" onchange="uploadCartridge(this)">
          </div>
          <div id="discoverList"></div>
        </div>
      </div>
    </section>

    <!-- TAB 4: SAFETY (Parent Passcode, Wi-Fi, Finish, Hidden Advanced) -->
    <section id="tab-safety" style="display:none">
      <div class="panel">
        <div class="panel-head">
          <h2 class="panel-title mono">Parent Passcode</h2>
          <span class="badge-pill mono" id="passStatusBadge">NOT SET</span>
        </div>
        <div class="panel-body">
          <p class="help">Lock Parent Mode with a passcode so kids can't change limits or add games. Your phone can save it for Face ID / Touch ID.</p>
          <form id="passForm" onsubmit="savePasscode(event)" autocomplete="on">
            <input type="text" name="username" value="gaymboiii-parent" autocomplete="username" style="position:absolute;left:-9999px;width:1px;height:1px;opacity:0" tabindex="-1" aria-hidden="true">
            <div class="field" id="curPassWrap" style="display:none">
              <label for="inCurPass">Current Passcode</label>
              <input type="password" id="inCurPass" name="current-password" autocomplete="current-password" placeholder="Required to change or remove">
            </div>
            <div class="grid2 field">
              <div>
                <label for="inNewPass">New Passcode</label>
                <input type="password" id="inNewPass" name="new-password" autocomplete="new-password" placeholder="4+ characters">
              </div>
              <div>
                <label for="inConfPass">Confirm Passcode</label>
                <input type="password" id="inConfPass" name="confirm-password" autocomplete="new-password" placeholder="Repeat passcode">
              </div>
            </div>
            <div class="row">
              <button type="submit" class="btn primary" id="btnSavePass">Set Parent Passcode</button>
              <button type="button" class="btn danger" id="btnRemovePass" style="display:none" onclick="removePasscode()">Remove Lock</button>
            </div>
          </form>
        </div>
      </div>

      <div class="panel">
        <div class="panel-head">
          <h2 class="panel-title mono">Wi-Fi &amp; Controllers</h2>
        </div>
        <div class="panel-body">
          <label class="toggle-row" style="margin-bottom:14px">
            <div class="toggle-text">
              <div class="toggle-title">Wireless Controllers</div>
              <div class="toggle-desc">Allow Bluetooth gamepads to pair</div>
            </div>
            <span class="switch"><input type="checkbox" id="inBT" onchange="scheduleSave(0,this.checked?'Wireless controllers enabled':'Wireless controllers disabled')"><span class="switch-track"></span></span>
          </label>

          <div class="field">
            <label>When can GAYMBOIII use Wi-Fi?</label>
            <div id="netModes" role="radiogroup" aria-label="Wi-Fi access mode">
              <div class="mode-card" role="radio" aria-checked="false" tabindex="0" data-mode="NETWORK_MODE_OFFLINE_ONLY" onclick="selectNetMode('NETWORK_MODE_OFFLINE_ONLY', true)">
                <span class="mode-bullet" aria-hidden="true"></span>
                <div class="mode-content">
                  <div class="mode-head">
                    <div class="mode-title">Always Offline (Recommended)</div>
                    <span class="mode-tag">SELECTED</span>
                  </div>
                  <div class="mode-desc">Safest everyday setting. Never connects to the internet.</div>
                </div>
              </div>
              <div class="mode-card" role="radio" aria-checked="false" tabindex="0" data-mode="NETWORK_MODE_LAN_COOP" onclick="selectNetMode('NETWORK_MODE_LAN_COOP', true)">
                <span class="mode-bullet" aria-hidden="true"></span>
                <div class="mode-content">
                  <div class="mode-head">
                    <div class="mode-title">Nearby Friends Only</div>
                    <span class="mode-tag">SELECTED</span>
                  </div>
                  <div class="mode-desc">Local multiplayer on your home network, with no internet.</div>
                </div>
              </div>
              <div class="mode-card" role="radio" aria-checked="false" tabindex="0" data-mode="NETWORK_MODE_PARENT_OTA" onclick="selectNetMode('NETWORK_MODE_PARENT_OTA', true)">
                <span class="mode-bullet" aria-hidden="true"></span>
                <div class="mode-content">
                  <div class="mode-head">
                    <div class="mode-title">Home Wi-Fi for New Games</div>
                    <span class="mode-tag">SELECTED</span>
                  </div>
                  <div class="mode-desc">Connects to your Wi-Fi only while you're in Parent Mode to download games.</div>
                </div>
              </div>
            </div>
          </div>

          <div id="wifiBox" style="margin-top:12px">
            <div class="grid2">
              <div class="field">
                <label for="inWifiSsid">Home Wi-Fi Name</label>
                <input type="text" id="inWifiSsid" placeholder="Wi-Fi network" oninput="scheduleSave(650,'Home Wi-Fi updated')" onchange="scheduleSave(0,'Home Wi-Fi updated')">
              </div>
              <div class="field">
                <label for="inWifiPsk"><span>Wi-Fi Password</span><span id="lblPsk"></span></label>
                <input type="password" id="inWifiPsk" placeholder="Leave blank to keep" onchange="scheduleSave(0,'Wi-Fi password saved')">
              </div>
            </div>
          </div>
        </div>
      </div>

      <div class="panel">
        <div class="panel-head">
          <h2 class="panel-title mono">Finish Session</h2>
        </div>
        <div class="panel-body">
          <p class="help">When you're finished, close Parent Mode to turn Wi-Fi completely off and return GAYMBOIII to offline play.</p>
          <div class="row">
            <button class="btn danger" onclick="disconnect()">Done &mdash; Turn Off Wi-Fi</button>
          </div>
        </div>
      </div>

      <!-- Quiet Power-User / Developer Tools Drawer (out of sight for everyday parents) -->
      <details class="advanced">
        <summary class="mono">Advanced &amp; Backup</summary>
        <div class="adv-body">
          <div class="adv-section">
            <div class="field">
              <label for="inCatalogUrl">Custom Game RSS Feed URL</label>
              <input type="text" id="inCatalogUrl" placeholder="https://.../feed.xml (blank = official feed)" oninput="scheduleSave(650,'Game feed URL updated')" onchange="scheduleSave(0,'Game feed URL updated')">
            </div>
          </div>

          <div class="adv-section">
            <div class="field"><label>Trusted Game Publishers</label></div>
            <div id="pubList" class="sub">Loading publishers...</div>
            <details style="margin-top:8px">
              <summary class="sub" style="cursor:pointer">+ Add trusted publisher &amp; RSS feed</summary>
              <div style="margin-top:8px">
                <div class="grid2 field">
                  <div><label>Publisher ID</label><input type="text" id="newPubId" placeholder="friend-studio"></div>
                  <div><label>Name</label><input type="text" id="newPubName" placeholder="Friend Studio"></div>
                </div>
                <div class="field"><label>Ed25519 Public Key (64 hex chars)</label><input type="text" id="newPubKey" placeholder="64 lowercase hex chars"></div>
                <div class="field"><label>RSS 2.0 Feed URL (optional)</label><input type="text" id="newPubCat" placeholder="https://.../feed.xml"></div>
                <button class="btn sm" onclick="addPublisher()">Add Publisher</button>
              </div>
            </details>
          </div>

          <div class="adv-section">
            <div class="field"><label>Settings Backup</label></div>
            <div class="row">
              <a class="btn-link sm" id="dlPbLink" href="#">Download Backup</a>
              <button class="btn sm" onclick="document.getElementById('upPbFile').click()">Restore Backup</button>
              <input type="file" id="upPbFile" accept=".pb,application/x-protobuf" style="display:none" onchange="uploadPB(this)">
            </div>
          </div>

          <div class="adv-section">
            <div class="sub mono" id="advInfo">GAYMBOIII OS</div>
            <details style="margin-top:6px">
              <summary class="sub" style="cursor:pointer">Inspect raw settings data</summary>
              <pre id="protoPreview">{}</pre>
            </details>
          </div>
        </div>
      </details>
    </section>

  </div>
</div>

<script>
const TOKEN = "__TOKEN__";
const INITIAL_THEME = "__INITIAL_THEME__";
const RPC_BASE = "/gaymboiii.v1.ParentService/";

let currentSettings = null;
let installedCartridges = [];
let selectedTheme = INITIAL_THEME || "COLOR_THEME_PURPLE";
let selectedNetMode = "NETWORK_MODE_OFFLINE_ONLY";
let unlockToken = "";
let passcodeConfigured = false;
let portalUnlocked = false;
let statusTimer = null;
let saveTimer = null;
let saveInFlight = false;
let saveQueued = false;
let queuedReason = "";
let lastKnownRevision = 0;
let toastClearTimer = null;

// Exact RGB palettes from internal/artwork/theme.go
const THEME_PALETTES = {
  COLOR_THEME_PURPLE: {
    label: "PURPLE", bg: "#0c061a", glow: "#28104e", header: "#180d34", headerRule: "#7442e0",
    panel: "#100922", panelBorder: "#9258f8", panelSheen: "rgba(206,174,255,0.42)", divider: "#482a88",
    pillBg: "#2c165c", pillBorder: "#7448ce", pillText: "#c6aef8", rowSel: "#582ab2", rowSelBorder: "#ba8cff",
    text: "#f8f4ff", textSec: "#c4b8e4", muted: "#8e78c6", card: "#180d34", cardBorder: "#482a88",
    cardRidge: "#2a1856", cardSel: "#261452", dock: "#140b2c", dockBorder: "#4c2c92",
    cta: "#6a34d6", ctaBorder: "#dabeff", sliderLo: "#7e42ff", sliderHi: "#deccff", sliderEmpty: "#281848",
    swatch: "#a86cff", monoTop: "#ac76ff", wordRim: "#b07aff", monoDeep: "#7e42e8", chrome: "#f4eeff"
  },
  COLOR_THEME_RUBY: {
    label: "RUBY RED", bg: "#160509", glow: "#4a0e1a", header: "#2e0a12", headerRule: "#da2e50",
    panel: "#1e070d", panelBorder: "#ec4262", panelSheen: "rgba(255,176,192,0.42)", divider: "#801c30",
    pillBg: "#541020", pillBorder: "#c63452", pillText: "#ffbac8", rowSel: "#a41834", rowSelBorder: "#ff8aa2",
    text: "#fff4f6", textSec: "#eac2ca", muted: "#be7888", card: "#2c0a12", cardBorder: "#7e1c30",
    cardRidge: "#4e1220", cardSel: "#4a101e", dock: "#24080f", dockBorder: "#862036",
    cta: "#c61e3e", ctaBorder: "#ffbcca", sliderLo: "#e02a4c", sliderHi: "#ffc6d2", sliderEmpty: "#40121c",
    swatch: "#f84262", monoTop: "#ff748c", wordRim: "#ff7e96", monoDeep: "#e42e50", chrome: "#fff2f5"
  },
  COLOR_THEME_TEAL: {
    label: "TEAL", bg: "#031812", glow: "#08523c", header: "#062a1f", headerRule: "#1ace9a",
    panel: "#051c15", panelBorder: "#24e0aa", panelSheen: "rgba(152,254,222,0.42)", divider: "#107054",
    pillBg: "#0a4a38", pillBorder: "#20c090", pillText: "#a0fade", rowSel: "#0e8c66", rowSelBorder: "#6af8cc",
    text: "#ecfff8", textSec: "#b2e8d6", muted: "#60b89a", card: "#07281e", cardBorder: "#147658",
    cardRidge: "#0c4836", cardSel: "#0b4634", dock: "#052219", dockBorder: "#167c5c",
    cta: "#0ea478", ctaBorder: "#9efee0", sliderLo: "#12c692", sliderHi: "#aafee4", sliderEmpty: "#0c3a2c",
    swatch: "#20e2a8", monoTop: "#52f0be", wordRim: "#5ef4c4", monoDeep: "#1cca98", chrome: "#ecfff8"
  },
  COLOR_THEME_STEALTH: {
    label: "STEALTH", bg: "#070709", glow: "#1c1e24", header: "#101114", headerRule: "#767a86",
    panel: "#0c0d10", panelBorder: "#989ca8", panelSheen: "rgba(224,228,236,0.38)", divider: "#3e414a",
    pillBg: "#1e2026", pillBorder: "#6e727e", pillText: "#d2d6e0", rowSel: "#424650", rowSelBorder: "#d6dae4",
    text: "#f8f9fc", textSec: "#c4c8d2", muted: "#808490", card: "#121317", cardBorder: "#40434c",
    cardRidge: "#24262c", cardSel: "#202228", dock: "#0f1013", dockBorder: "#424650",
    cta: "#4e525e", ctaBorder: "#e4e8f0", sliderLo: "#7a7e8a", sliderHi: "#eef0f6", sliderEmpty: "#22242a",
    swatch: "#b8bcc6", monoTop: "#c6cad4", wordRim: "#bcc0ca", monoDeep: "#787c86", chrome: "#fafafe"
  },
  COLOR_THEME_FOREST: {
    label: "FOREST GREEN", bg: "#042312", glow: "#0c4c26", header: "#073019", headerRule: "#26ba62",
    panel: "#042312", panelBorder: "#34ce70", panelSheen: "rgba(162,248,192,0.42)", divider: "#146636",
    pillBg: "#0c4424", pillBorder: "#2aae5c", pillText: "#acf6c6", rowSel: "#12763c", rowSelBorder: "#7cf2a4",
    text: "#eefcf3", textSec: "#b6e2c6", muted: "#68ac80", card: "#082e18", cardBorder: "#186c3a",
    cardRidge: "#0e4224", cardSel: "#0e4826", dock: "#062814", dockBorder: "#1a723e",
    cta: "#148e46", ctaBorder: "#a6f8c2", sliderLo: "#1cb258", sliderHi: "#b2faca", sliderEmpty: "#0e3820",
    swatch: "#2cc668", monoTop: "#5ee48a", wordRim: "#6cec96", monoDeep: "#26b65e", chrome: "#eefcf3"
  }
};

function applyPortalTheme(t) {
  const p = THEME_PALETTES[t] || THEME_PALETTES.COLOR_THEME_PURPLE;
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
  paintSlider("inBri");
  paintSlider("inVol");
  return p.label;
}

function themeProtoFromName(name) {
  const key = "COLOR_THEME_" + String(name || "").toUpperCase();
  return THEME_PALETTES[key] ? key : "COLOR_THEME_PURPLE";
}

function paintSlider(id) {
  const el = document.getElementById(id);
  if (!el) return;
  const min = parseFloat(el.min) || 0;
  const max = parseFloat(el.max) || 100;
  const val = parseFloat(el.value) || 0;
  const pct = Math.max(0, Math.min(100, ((val - min) / (max - min)) * 100));
  el.style.background = "linear-gradient(90deg, var(--slider-lo) 0%, var(--slider-hi) " + pct + "%, var(--slider-empty) " + pct + "%, var(--slider-empty) 100%)";
}

function onSliderInput(id, lblId, msg) {
  const el = document.getElementById(id);
  document.getElementById(lblId).textContent = el.value + "%";
  paintSlider(id);
  scheduleSave(150, msg);
}

// Immediately paint the console's active colorway before first fetch completes!
applyPortalTheme(selectedTheme);

function openTab(name) {
  ["console", "time", "games", "safety"].forEach(t => {
    const sec = document.getElementById("tab-" + t);
    if (sec) sec.style.display = (t === name) ? "block" : "none";
  });
  document.querySelectorAll(".tab-btn").forEach(b => {
    b.classList.toggle("active", b.dataset.tab === name);
  });
}

function setConnPill(state, text) {
  const pill = document.getElementById("connPill");
  pill.className = "live-chip mono" + (state ? (" " + state) : "");
  document.getElementById("connText").textContent = text;
}

function toast(msg, isErr) {
  const el = document.getElementById("toast");
  el.textContent = msg || "";
  el.style.color = isErr ? "#ffb8c6" : "var(--pill-text)";
  if (toastClearTimer) clearTimeout(toastClearTimer);
  if (msg && !isErr) {
    toastClearTimer = setTimeout(() => {
      if (el.textContent === msg) el.textContent = "";
    }, 3200);
  }
}

function updateDownloadLink() {
  let href = "/api/v1/settings.pb?t=" + encodeURIComponent(TOKEN);
  if (unlockToken) href += "&u=" + encodeURIComponent(unlockToken);
  document.getElementById("dlPbLink").href = href;
}
updateDownloadLink();

function fmtTimer(sec) {
  if (!sec || sec <= 0) return "No timer running";
  const h = Math.floor(sec / 3600);
  const m = Math.floor((sec % 3600) / 60);
  const s = sec % 60;
  if (h > 0) return h + "h " + m + "m left";
  return m + "m " + String(s).padStart(2, "0") + "s left";
}

function minToTime(m) {
  const hh = String(Math.floor((m || 0) / 60) % 24).padStart(2, "0");
  const mm = String((m || 0) % 60).padStart(2, "0");
  return hh + ":" + mm;
}

function timeToMin(v) {
  const parts = (v || "00:00").split(":");
  return (parseInt(parts[0], 10) || 0) * 60 + (parseInt(parts[1], 10) || 0);
}

function setSelectMinutes(id, mins) {
  const sel = document.getElementById(id);
  const v = String(mins || 0);
  let found = false;
  for (let i = 0; i < sel.options.length; i++) {
    if (sel.options[i].value === v) { found = true; break; }
  }
  if (!found && mins > 0) {
    const opt = document.createElement("option");
    opt.value = v;
    opt.textContent = mins + " minutes";
    sel.appendChild(opt);
  }
  sel.value = v;
}

async function parseConnectError(r) {
  const txt = await r.text();
  try {
    const j = JSON.parse(txt);
    if (j && j.message) return { code: j.code || "", message: j.message };
  } catch (_) {}
  return { code: "", message: txt || ("HTTP " + r.status) };
}

function authHeaders(contentType) {
  const h = {
    "Content-Type": contentType,
    "Connect-Protocol-Version": "1",
    "X-Parent-Token": TOKEN
  };
  if (unlockToken) h["X-Parent-Unlock"] = unlockToken;
  return h;
}

async function rpc(method, payload) {
  const r = await fetch(RPC_BASE + method, {
    method: "POST",
    headers: authHeaders("application/json"),
    body: JSON.stringify(payload || {})
  });
  if (!r.ok) {
    const err = await parseConnectError(r);
    if (err.code === "unauthenticated" && method !== "UnlockParent" && method !== "SetParentPasscode") {
      showLockedView("Please enter your parent passcode.");
    }
    throw new Error(err.message);
  }
  return r.json();
}

function encodeVarint(n) {
  const out = [];
  let v = n >>> 0;
  while (v >= 0x80) { out.push((v & 0x7f) | 0x80); v >>>= 7; }
  out.push(v);
  return out;
}

function encodeBytesProto(bytesField1, optionalStrField2) {
  const b1 = new Uint8Array(bytesField1);
  const parts = [new Uint8Array([0x0a, ...encodeVarint(b1.length)]), b1];
  if (optionalStrField2) {
    const b2 = new TextEncoder().encode(optionalStrField2);
    parts.push(new Uint8Array([0x12, ...encodeVarint(b2.length)]), b2);
  }
  const total = parts.reduce((acc, a) => acc + a.length, 0);
  const buf = new Uint8Array(total);
  let off = 0;
  for (const p of parts) { buf.set(p, off); off += p.length; }
  return buf;
}

async function rpcBinary(method, protoBytes) {
  const r = await fetch(RPC_BASE + method, {
    method: "POST",
    headers: authHeaders("application/proto"),
    body: protoBytes
  });
  if (!r.ok) {
    const err = await parseConnectError(r);
    if (err.code === "unauthenticated") {
      showLockedView("Please enter your parent passcode.");
    }
    throw new Error(err.message);
  }
  return r.arrayBuffer();
}

function escHtml(s) {
  return String(s || "").replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
}

function fmtESRB(r) {
  const m = { AGE_RATING_E: "E", AGE_RATING_E10: "E10+", AGE_RATING_T: "T", AGE_RATING_M: "M", AGE_RATING_RP: "RP" };
  return m[r] || "RP";
}

function fmtCategory(c) {
  const raw = String(c || "arcade").replace(/^CARTRIDGE_CATEGORY_/, "").toLowerCase();
  if (raw === "educational") return "Learning";
  return raw.charAt(0).toUpperCase() + raw.slice(1);
}

function pickTheme(t, liveSave) {
  selectedTheme = t;
  const label = applyPortalTheme(t);
  document.querySelectorAll(".swatch-btn").forEach(b => b.classList.toggle("active", b.dataset.theme === t));
  document.getElementById("stTheme").textContent = label;
  if (liveSave) scheduleSave(0, "Switched color to " + label);
}

function selectNetMode(mode, liveSave) {
  selectedNetMode = mode || "NETWORK_MODE_OFFLINE_ONLY";
  document.querySelectorAll(".mode-card").forEach(c => {
    const isSel = c.dataset.mode === selectedNetMode;
    c.classList.toggle("active", isSel);
    c.setAttribute("aria-checked", isSel ? "true" : "false");
  });
  const wifiBox = document.getElementById("wifiBox");
  const hasWifi = !!(currentSettings && currentSettings.network && currentSettings.network.homeWifi && currentSettings.network.homeWifi.ssid);
  wifiBox.style.display = (selectedNetMode === "NETWORK_MODE_OFFLINE_ONLY" && !hasWifi) ? "none" : "block";
  if (liveSave) scheduleSave(0, "Wi-Fi preference updated");
}

function updateBedtimeUI() {
  const en = document.getElementById("inBedEn").checked;
  document.getElementById("bedtimeTimes").classList.toggle("muted-block", !en);
}

function ensureTitlePolicy(id, title) {
  if (!currentSettings) return null;
  currentSettings.titles = currentSettings.titles || [];
  let tp = currentSettings.titles.find(x => x.id === id);
  if (!tp) {
    tp = { id: id, title: title || id, enabled: true, dailyLimitMinutes: 0, exemptFromDailyLimit: false };
    currentSettings.titles.push(tp);
  }
  return tp;
}

function toggleGameEnabled(id, title, enabled) {
  const tp = ensureTitlePolicy(id, title);
  if (!tp) return;
  tp.enabled = !!enabled;
  const card = document.querySelector('.cart-card[data-game-id="' + CSS.escape(id) + '"]');
  if (card) card.classList.toggle("hidden-game", !tp.enabled);
  scheduleSave(0, (tp.enabled ? "Showing " : "Hidden ") + (title || id));
}

function toggleGameExempt(id, title, exempt) {
  const tp = ensureTitlePolicy(id, title);
  if (!tp) return;
  tp.exemptFromDailyLimit = !!exempt;
  scheduleSave(0, (title || id) + (tp.exemptFromDailyLimit ? " set as unlimited learning game" : " counts toward daily limit"));
}

function setGameDailyLimit(id, title, mins) {
  const tp = ensureTitlePolicy(id, title);
  if (!tp) return;
  tp.dailyLimitMinutes = parseInt(mins, 10) || 0;
  scheduleSave(0, "Updated daily limit for " + (title || id));
}

function renderGames() {
  const box = document.getElementById("cartList");
  const countEl = document.getElementById("cartCount");
  const items = installedCartridges || [];
  countEl.textContent = items.length + (items.length === 1 ? " GAME" : " GAMES");
  if (items.length === 0) {
    box.textContent = "No games installed yet. Tap Check for New Games below to add some.";
    return;
  }
  box.innerHTML = "";
  const titles = (currentSettings && currentSettings.titles) || [];
  items.forEach(c => {
    const m = c.manifest || {};
    const tp = titles.find(x => x.id === m.id) || { enabled: c.enabled !== false, dailyLimitMinutes: 0, exemptFromDailyLimit: false };
    const desc = Array.isArray(m.contentDescriptors) && m.contentDescriptors.length ? (" \u00b7 " + m.contentDescriptors.join(", ")) : "";
    const curLim = tp.dailyLimitMinutes || 0;
    const limOpts = [
      [0, "Use daily limit"],
      [15, "15 min / day"],
      [30, "30 min / day"],
      [45, "45 min / day"],
      [60, "1 hour / day"]
    ];
    if (curLim > 0 && !limOpts.some(o => o[0] === curLim)) {
      limOpts.push([curLim, curLim + " min / day"]);
    }
    const optsHtml = limOpts.map(o => '<option value="' + o[0] + '"' + (o[0] === curLim ? ' selected' : '') + '>' + o[1] + '</option>').join("");
    const safeId = escHtml(m.id);
    const safeTitle = escHtml(m.title || m.id);
    const div = document.createElement("div");
    div.className = "cart-card" + (tp.enabled ? "" : " hidden-game");
    div.dataset.gameId = m.id;
    div.innerHTML =
      '<div class="cart-main">' +
        '<img class="cart-cover" src="' + escHtml(c.coverUrl) + '" alt="' + safeTitle + '">' +
        '<div class="cart-info">' +
          '<div class="cart-title">' + safeTitle + ' <span class="esrb-tag mono">ESRB ' + escHtml(fmtESRB(m.esrbRating)) + '</span></div>' +
          '<div class="cart-meta">' + escHtml(fmtCategory(m.category)) + escHtml(desc) + '</div>' +
        '</div>' +
        '<label class="switch" title="Show on console">' +
          '<input type="checkbox"' + (tp.enabled ? ' checked' : '') + ' onchange="toggleGameEnabled(\'' + safeId + '\',\'' + safeTitle + '\',this.checked)">' +
          '<span class="switch-track"></span>' +
        '</label>' +
      '</div>' +
      '<details class="cart-rules">' +
        '<summary><span>Game Rules &amp; Options</span><span>&#9662;</span></summary>' +
        '<div class="cart-rules-body">' +
          '<label class="toggle-row" style="margin-bottom:10px">' +
            '<div class="toggle-text"><div class="toggle-title">Learning Game</div><div class="toggle-desc">Does not count against daily play limit</div></div>' +
            '<span class="switch"><input type="checkbox"' + (tp.exemptFromDailyLimit ? ' checked' : '') + ' onchange="toggleGameExempt(\'' + safeId + '\',\'' + safeTitle + '\',this.checked)"><span class="switch-track"></span></span>' +
          '</label>' +
          '<div class="row" style="justify-content:space-between">' +
            '<div style="flex:1 1 160px"><select onchange="setGameDailyLimit(\'' + safeId + '\',\'' + safeTitle + '\',this.value)">' + optsHtml + '</select></div>' +
            '<button class="btn danger sm" onclick="uninstallCartridge(\'' + safeId + '\',\'' + safeTitle + '\')">Remove</button>' +
          '</div>' +
        '</div>' +
      '</details>';
    box.appendChild(div);
  });
}

function renderPublishers(pubs) {
  const box = document.getElementById("pubList");
  if (!pubs || pubs.length === 0) {
    box.textContent = "Official GAYMBOIII publisher key active.";
    return;
  }
  box.innerHTML = "";
  pubs.forEach((p, idx) => {
    const div = document.createElement("div");
    div.className = "pub-row";
    const rmBtn = p.builtin ? "" : '<button class="btn danger sm" onclick="removePublisher(' + idx + ')">Remove</button>';
    div.innerHTML =
      '<div class="row" style="justify-content:space-between">' +
        '<strong>' + escHtml(p.name || p.id) + (p.builtin ? ' <span class="sub">(Built-in)</span>' : '') + '</strong>' +
        '<div class="row" style="gap:8px;flex:0 0 auto">' +
          '<label class="switch"><input type="checkbox" data-pi="' + idx + '"' + (p.enabled ? ' checked' : '') + ' onchange="togglePublisher(' + idx + ',this.checked)"><span class="switch-track"></span></label>' +
          rmBtn +
        '</div>' +
      '</div>' +
      '<div class="pub-key">' + escHtml(p.ed25519PubkeyHex) + '</div>';
    box.appendChild(div);
  });
}

function togglePublisher(idx, enabled) {
  if (!currentSettings || !currentSettings.network || !currentSettings.network.updatePolicy) return;
  const pubs = currentSettings.network.updatePolicy.publishers || [];
  if (!pubs[idx]) return;
  pubs[idx].enabled = !!enabled;
  scheduleSave(0, "Publisher list updated");
}

function populateForm(ds) {
  ds = ds || {};
  currentSettings = ds;
  lastKnownRevision = Number(ds.revision || 0);

  pickTheme((ds.display && ds.display.theme) || "COLOR_THEME_PURPLE", false);

  const bri = (ds.display && ds.display.brightnessPct) || 80;
  document.getElementById("inBri").value = bri;
  document.getElementById("lblBri").textContent = bri + "%";
  paintSlider("inBri");

  const vol = (ds.audio && ds.audio.volumePct != null) ? ds.audio.volumePct : 50;
  document.getElementById("inVol").value = vol;
  document.getElementById("lblVol").textContent = vol + "%";
  paintSlider("inVol");
  document.getElementById("inMute").checked = !!(ds.audio && ds.audio.muted);

  const pt = ds.playTime || {};
  setSelectMinutes("inWeekday", pt.dailyLimitWeekdayMinutes || 0);
  setSelectMinutes("inWeekend", pt.dailyLimitWeekendMinutes || 0);

  const bed = pt.bedtime || {};
  document.getElementById("inBedEn").checked = !!bed.enabled;
  document.getElementById("inBedStart").value = minToTime(bed.startMinuteOfDay != null ? bed.startMinuteOfDay : 1200);
  document.getElementById("inBedEnd").value = minToTime(bed.endMinuteOfDay != null ? bed.endMinuteOfDay : 420);
  updateBedtimeUI();

  const net = ds.network || {};
  document.getElementById("inBT").checked = !!net.bluetoothControllersEnabled;
  const wifi = net.homeWifi || {};
  document.getElementById("inWifiSsid").value = wifi.ssid || "";
  document.getElementById("inWifiPsk").value = "";
  document.getElementById("lblPsk").textContent = wifi.hasPsk ? "Saved" : "";
  selectNetMode(net.mode || "NETWORK_MODE_OFFLINE_ONLY", false);
  document.getElementById("inCatalogUrl").value = (net.updatePolicy && net.updatePolicy.catalogUrl) || "";

  renderPublishers((net.updatePolicy && net.updatePolicy.publishers) || []);
  renderGames();
  document.getElementById("protoPreview").textContent = JSON.stringify(ds, null, 2);
}

async function loadSettings() {
  const res = await rpc("GetSettings", {});
  populateForm(res.settings);
}

function collectSettings() {
  const ds = JSON.parse(JSON.stringify(currentSettings || {}));
  ds.display = {
    theme: selectedTheme,
    brightnessPct: parseInt(document.getElementById("inBri").value, 10) || 80
  };
  ds.audio = {
    volumePct: parseInt(document.getElementById("inVol").value, 10) || 0,
    muted: document.getElementById("inMute").checked
  };
  ds.playTime = ds.playTime || {};
  ds.playTime.dailyLimitWeekdayMinutes = parseInt(document.getElementById("inWeekday").value, 10) || 0;
  ds.playTime.dailyLimitWeekendMinutes = parseInt(document.getElementById("inWeekend").value, 10) || 0;
  ds.playTime.bedtime = {
    enabled: document.getElementById("inBedEn").checked,
    startMinuteOfDay: timeToMin(document.getElementById("inBedStart").value),
    endMinuteOfDay: timeToMin(document.getElementById("inBedEnd").value)
  };
  ds.network = ds.network || {};
  ds.network.mode = selectedNetMode;
  ds.network.bluetoothControllersEnabled = document.getElementById("inBT").checked;
  const newPsk = document.getElementById("inWifiPsk").value;
  ds.network.homeWifi = {
    ssid: document.getElementById("inWifiSsid").value.trim(),
    psk: newPsk,
    hasPsk: !!(newPsk || (currentSettings && currentSettings.network && currentSettings.network.homeWifi && currentSettings.network.homeWifi.hasPsk))
  };
  ds.network.updatePolicy = ds.network.updatePolicy || {};
  ds.network.updatePolicy.catalogUrl = document.getElementById("inCatalogUrl").value.trim();
  return ds;
}

function isEditingInput() {
  const el = document.activeElement;
  if (!el) return false;
  const tag = el.tagName;
  if (tag === "SELECT" || tag === "TEXTAREA") return true;
  if (tag === "INPUT") {
    const t = (el.type || "").toLowerCase();
    return t === "text" || t === "password" || t === "number" || t === "time" || t === "range";
  }
  return false;
}

function scheduleSave(delayMs, reason) {
  if (!portalUnlocked || !currentSettings) return;
  queuedReason = reason || "Saved";
  if (saveTimer) { clearTimeout(saveTimer); saveTimer = null; }
  setConnPill("saving", "SAVING");
  if (!delayMs) {
    flushSave();
  } else {
    saveTimer = setTimeout(() => {
      saveTimer = null;
      flushSave();
    }, delayMs);
  }
}

async function flushSave() {
  if (!portalUnlocked || !currentSettings) return;
  if (saveInFlight) {
    saveQueued = true;
    return;
  }
  saveInFlight = true;
  const reason = queuedReason || "Saved";
  const hadNewPsk = document.getElementById("inWifiPsk").value.length > 0;
  try {
    const res = await rpc("UpdateSettings", { settings: collectSettings() });
    const saved = res.settings || {};
    currentSettings = saved;
    lastKnownRevision = Number(saved.revision || 0);
    document.getElementById("protoPreview").textContent = JSON.stringify(saved, null, 2);
    const hasPsk = !!(saved.network && saved.network.homeWifi && saved.network.homeWifi.hasPsk);
    document.getElementById("lblPsk").textContent = hasPsk ? "Saved" : "";
    if (hadNewPsk && !saveQueued) {
      document.getElementById("inWifiPsk").value = "";
    }
    setConnPill("", "LIVE");
    toast(reason);
  } catch (e) {
    setConnPill("offline", "ERROR");
    toast("Couldn't save: " + e.message, true);
  } finally {
    saveInFlight = false;
    if (saveQueued) {
      saveQueued = false;
      flushSave();
    }
  }
}

async function addPublisher() {
  const id = document.getElementById("newPubId").value.trim().toLowerCase();
  const name = document.getElementById("newPubName").value.trim() || id;
  const key = document.getElementById("newPubKey").value.trim().toLowerCase();
  const cat = document.getElementById("newPubCat").value.trim();
  if (!id || !/^[0-9a-f]{64}$/.test(key)) {
    toast("Enter a publisher ID and valid 64-character key.", true);
    return;
  }
  const ds = collectSettings();
  ds.network.updatePolicy.publishers = ds.network.updatePolicy.publishers || [];
  ds.network.updatePolicy.publishers.push({ id: id, name: name, ed25519PubkeyHex: key, catalogUrl: cat, enabled: true, builtin: false });
  try {
    const res = await rpc("UpdateSettings", { settings: ds });
    populateForm(res.settings);
    document.getElementById("newPubId").value = "";
    document.getElementById("newPubName").value = "";
    document.getElementById("newPubKey").value = "";
    document.getElementById("newPubCat").value = "";
    toast("Added publisher " + name);
  } catch (e) { toast("Couldn't add publisher: " + e.message, true); }
}

async function removePublisher(idx) {
  const ds = collectSettings();
  if (!ds.network || !ds.network.updatePolicy || !Array.isArray(ds.network.updatePolicy.publishers)) return;
  if (ds.network.updatePolicy.publishers[idx] && ds.network.updatePolicy.publishers[idx].builtin) return;
  ds.network.updatePolicy.publishers.splice(idx, 1);
  try {
    const res = await rpc("UpdateSettings", { settings: ds });
    populateForm(res.settings);
    toast("Removed publisher");
  } catch (e) { toast("Couldn't remove publisher: " + e.message, true); }
}

async function loadCartridges() {
  try {
    const res = await rpc("ListCartridges", {});
    installedCartridges = res.cartridges || [];
    renderGames();
  } catch (e) {
    document.getElementById("cartList").textContent = "Games could not be loaded.";
  }
}

async function uploadCartridge(input) {
  if (!input.files || !input.files[0]) return;
  const file = input.files[0];
  toast("Adding " + file.name + "...");
  try {
    const buf = await file.arrayBuffer();
    await rpcBinary("InstallCartridge", encodeBytesProto(buf, file.name));
    toast("Added " + file.name + " to console!");
    await Promise.all([loadCartridges(), loadSettings()]);
  } catch (e) { toast("Couldn't add game: " + e.message, true); }
  input.value = "";
}

async function uninstallCartridge(id, title) {
  if (!confirm("Remove " + title + " from GAYMBOIII? Saved progress will be kept.")) return;
  try {
    await rpc("UninstallCartridge", { id: id, deleteSaves: false });
    toast("Removed " + title);
    await Promise.all([loadCartridges(), loadSettings()]);
  } catch (e) { toast("Couldn't remove game: " + e.message, true); }
}

async function discoverCartridges() {
  const box = document.getElementById("discoverList");
  box.innerHTML = '<div class="sub">Checking for games...</div>';
  toast("Checking for new games...");
  try {
    const res = await rpc("DiscoverCartridges", { catalogUrl: "" });
    const items = res.cartridges || [];
    const errs = res.errors || [];
    box.innerHTML = "";
    if (items.length === 0) {
      if (errs.length > 0) {
        box.innerHTML = '<div class="sub" style="color:#ffb8c6">Couldn\'t reach the game catalog. To download games directly, enable <strong>Home Wi-Fi for New Games</strong> on the Safety tab first.</div>';
        toast("Connect Home Wi-Fi to browse new games", true);
      } else {
        box.innerHTML = '<div class="sub">All available games are already up to date.</div>';
        toast("No new games found");
      }
      return;
    }
    items.forEach(item => {
      const e = item.entry || {};
      const m = e.manifest || {};
      const st = item.status || "";
      let actionHtml = '<span class="badge-pill mono">INSTALLED</span>';
      if (st === "REMOTE_CARTRIDGE_STATUS_AVAILABLE") {
        actionHtml = '<button class="btn primary sm" onclick="installRemote(\'' + escHtml(item.catalogUrl) + '\',\'' + escHtml(m.id) + '\',\'' + escHtml(m.title) + '\')">Add</button>';
      } else if (st === "REMOTE_CARTRIDGE_STATUS_UPDATE_AVAILABLE") {
        actionHtml = '<button class="btn primary sm" onclick="installRemote(\'' + escHtml(item.catalogUrl) + '\',\'' + escHtml(m.id) + '\',\'' + escHtml(m.title) + '\')">Update</button>';
      }
      const desc = Array.isArray(m.contentDescriptors) && m.contentDescriptors.length ? (" \u00b7 " + m.contentDescriptors.join(", ")) : "";
      const div = document.createElement("div");
      div.className = "cart-card";
      div.innerHTML =
        '<div class="cart-main">' +
          '<img class="cart-cover" src="' + escHtml(e.coverUrl) + '" alt="' + escHtml(m.title) + '">' +
          '<div class="cart-info">' +
            '<div class="cart-title">' + escHtml(m.title) + ' <span class="esrb-tag mono">ESRB ' + escHtml(fmtESRB(m.esrbRating)) + '</span></div>' +
            '<div class="cart-meta">' + escHtml(fmtCategory(m.category)) + escHtml(desc) + '</div>' +
          '</div>' +
          actionHtml +
        '</div>';
      box.appendChild(div);
    });
    toast("Found " + items.length + (items.length === 1 ? " game" : " games"));
  } catch (e) {
    box.innerHTML = '<div class="sub" style="color:#ffb8c6">Couldn\'t check for games right now.</div>';
    toast("Couldn't check for games", true);
  }
}

async function installRemote(catalogUrl, id, title) {
  toast("Downloading " + title + "...");
  try {
    const res = await rpc("InstallRemoteCartridge", { catalogUrl: catalogUrl, cartridgeId: id });
    toast("Added " + ((res.cartridge && res.cartridge.manifest && res.cartridge.manifest.title) || title) + "!");
    await Promise.all([loadCartridges(), loadSettings(), discoverCartridges()]);
  } catch (e) { toast("Couldn't add game: " + e.message, true); }
}

async function uploadPB(input) {
  if (!input.files || !input.files[0]) return;
  try {
    const buf = await input.files[0].arrayBuffer();
    await rpcBinary("ImportSettingsBinary", encodeBytesProto(buf));
    await loadSettings();
    toast("Settings backup restored!");
  } catch (e) { toast("Restore failed: " + e.message, true); }
  input.value = "";
}

async function refreshStatus() {
  if (!portalUnlocked) return;
  try {
    const s = await rpc("GetStatus", {});
    const batt = s.batteryPct != null ? s.batteryPct : -1;
    const battWrap = document.getElementById("battWrap");
    if (batt >= 0) {
      battWrap.style.display = "inline-flex";
      document.getElementById("stBatt").textContent = (s.charging ? "+" : "") + batt + "%";
      const fill = document.getElementById("battFill");
      fill.style.width = Math.max(4, Math.min(100, batt)) + "%";
      fill.style.background = batt <= 20 ? "var(--danger)" : "var(--ok)";
    } else {
      battWrap.style.display = "none";
    }

    const rem = s.sessionRemainingSec || 0;
    document.getElementById("stTimer").textContent = fmtTimer(rem);
    document.getElementById("stTimerBadge").textContent = rem > 0 ? "ACTIVE" : "OFF";
    document.getElementById("btnClearTimer").style.display = rem > 0 ? "inline-flex" : "none";
    document.getElementById("stClock").textContent = s.consoleTime || "--:--";
    document.getElementById("advInfo").textContent = "GAYMBOIII OS " + (s.buildSha || "DEV") + " \u00b7 REV " + (s.revision || 0);

    if (!saveInFlight && !saveTimer) setConnPill("", "LIVE");

    const remoteRev = Number(s.revision || 0);
    if (remoteRev > lastKnownRevision && !saveInFlight && !saveTimer && !isEditingInput()) {
      await loadSettings();
    } else if (s.theme && !saveInFlight && !saveTimer) {
      const tp = themeProtoFromName(s.theme);
      if (tp !== selectedTheme) pickTheme(tp, false);
    }
  } catch (e) {
    setConnPill("offline", "OFFLINE");
  }
}

async function syncTime() {
  const d = new Date();
  const tz = Intl.DateTimeFormat().resolvedOptions().timeZone || "";
  try {
    const r = await rpc("SyncClock", {
      unixSec: String(Math.floor(d.getTime() / 1000)),
      tzOffsetMinutes: d.getTimezoneOffset(),
      timezone: tz
    });
    toast("Console clock matched to your phone (" + (r.consoleTime || "OK") + ")");
    await loadSettings();
    refreshStatus();
  } catch (e) { toast("Couldn't sync clock", true); }
}

async function pingConsole() {
  try {
    await rpc("Ping", {});
    toast("Chime played on GAYMBOIII!");
  } catch (e) { toast("Couldn't reach console", true); }
}

async function addSession(mins) {
  try {
    const r = await rpc("AdjustSession", { addMinutes: mins, clear: false });
    toast("Added +" + mins + " min (" + fmtTimer(r.sessionRemainingSec) + ")");
    await loadSettings();
    refreshStatus();
  } catch (e) { toast("Couldn't update timer", true); }
}

async function clearSession() {
  try {
    await rpc("AdjustSession", { clear: true });
    toast("Play timer cleared");
    await loadSettings();
    refreshStatus();
  } catch (e) { toast("Couldn't clear timer", true); }
}

async function disconnect() {
  try {
    await rpc("Disconnect", {});
    setConnPill("offline", "OFFLINE");
    toast("Wi-Fi turned off. You can close this page.");
  } catch (e) { toast("Wi-Fi turned off."); }
}

function updatePasscodeUI() {
  document.getElementById("passStatusBadge").textContent = passcodeConfigured ? "PROTECTED" : "NOT SET";
  document.getElementById("curPassWrap").style.display = passcodeConfigured ? "block" : "none";
  document.getElementById("btnRemovePass").style.display = passcodeConfigured ? "inline-flex" : "none";
  document.getElementById("btnSavePass").textContent = passcodeConfigured ? "Change Passcode" : "Set Parent Passcode";
}

function showLockedView(msg) {
  portalUnlocked = false;
  if (statusTimer) { clearInterval(statusTimer); statusTimer = null; }
  document.getElementById("portalBody").style.display = "none";
  document.getElementById("setupCard").style.display = "none";
  document.getElementById("lockCard").style.display = "block";
  setConnPill("locked", "LOCKED");
  document.getElementById("lockMsg").textContent = msg || "";
  setTimeout(() => {
    const el = document.getElementById("inUnlockPass");
    if (el) el.focus();
  }, 60);
}

function showSetupView() {
  portalUnlocked = false;
  if (statusTimer) { clearInterval(statusTimer); statusTimer = null; }
  document.getElementById("portalBody").style.display = "none";
  document.getElementById("lockCard").style.display = "none";
  document.getElementById("setupCard").style.display = "block";
  setConnPill("locked", "SETUP");
  document.getElementById("setupMsg").textContent = "";
  setTimeout(() => {
    const el = document.getElementById("inSetupPass");
    if (el) el.focus();
  }, 60);
}

function showUnlockedView() {
  portalUnlocked = true;
  document.getElementById("lockCard").style.display = "none";
  document.getElementById("setupCard").style.display = "none";
  document.getElementById("portalBody").style.display = "block";
  setConnPill("", "LIVE");
  updatePasscodeUI();
  updateDownloadLink();
  loadSettings().then(() => { refreshStatus(); loadCartridges(); });
  if (!statusTimer) statusTimer = setInterval(refreshStatus, 2500);
}

async function setupPasscode(ev) {
  ev.preventDefault();
  const nw = document.getElementById("inSetupPass").value;
  const cf = document.getElementById("inSetupConf").value;
  const msgEl = document.getElementById("setupMsg");
  if (nw.trim().length < 4) {
    msgEl.textContent = "Passcode must be at least 4 characters.";
    return;
  }
  if (nw !== cf) {
    msgEl.textContent = "Passcodes do not match.";
    return;
  }
  msgEl.textContent = "Saving passcode...";
  try {
    const res = await rpc("SetParentPasscode", {
      currentPasscode: "",
      newPasscode: nw,
      disable: false
    });
    passcodeConfigured = !!res.passcodeConfigured;
    unlockToken = res.unlockToken || "";
    document.getElementById("inSetupPass").value = "";
    document.getElementById("inSetupConf").value = "";
    msgEl.textContent = "";
    showUnlockedView();
    toast("Parent passcode set! Welcome to GAYMBOIII.");
  } catch (e) {
    msgEl.textContent = e.message;
  }
}

function skipPasscodeSetup() {
  showUnlockedView();
  toast("You can set a parent passcode anytime on the Safety tab.");
}

async function unlockPortal(ev) {
  ev.preventDefault();
  const passEl = document.getElementById("inUnlockPass");
  const pass = passEl.value;
  if (!pass) return;
  document.getElementById("lockMsg").textContent = "Checking passcode...";
  try {
    const res = await rpc("UnlockParent", { passcode: pass });
    unlockToken = res.unlockToken || "";
    passEl.value = "";
    document.getElementById("lockMsg").textContent = "";
    showUnlockedView();
    toast("Welcome back!");
  } catch (e) {
    document.getElementById("lockMsg").textContent = e.message;
  }
}

async function savePasscode(ev) {
  ev.preventDefault();
  const cur = document.getElementById("inCurPass").value;
  const nw = document.getElementById("inNewPass").value;
  const cf = document.getElementById("inConfPass").value;
  if (nw.trim().length < 4) {
    toast("Passcode must be at least 4 characters.", true);
    return;
  }
  if (nw !== cf) {
    toast("Passcodes do not match.", true);
    return;
  }
  if (passcodeConfigured && !cur) {
    toast("Enter your current passcode first.", true);
    return;
  }
  try {
    const res = await rpc("SetParentPasscode", {
      currentPasscode: cur,
      newPasscode: nw,
      disable: false
    });
    passcodeConfigured = !!res.passcodeConfigured;
    unlockToken = res.unlockToken || "";
    document.getElementById("inCurPass").value = "";
    document.getElementById("inNewPass").value = "";
    document.getElementById("inConfPass").value = "";
    updatePasscodeUI();
    updateDownloadLink();
    await Promise.all([loadSettings(), loadCartridges()]);
    toast("Parent passcode saved!");
  } catch (e) { toast(e.message, true); }
}

async function removePasscode() {
  const cur = document.getElementById("inCurPass").value;
  if (!cur) {
    toast("Enter your current passcode first.", true);
    return;
  }
  if (!confirm("Remove the Parent Passcode lock?")) return;
  try {
    const res = await rpc("SetParentPasscode", {
      currentPasscode: cur,
      disable: true
    });
    passcodeConfigured = !!res.passcodeConfigured;
    unlockToken = "";
    document.getElementById("inCurPass").value = "";
    document.getElementById("inNewPass").value = "";
    document.getElementById("inConfPass").value = "";
    updatePasscodeUI();
    updateDownloadLink();
    await Promise.all([loadSettings(), loadCartridges()]);
    toast("Parent passcode removed");
  } catch (e) { toast(e.message, true); }
}

async function boot() {
  try {
    const st = await rpc("GetAuthStatus", {});
    passcodeConfigured = !!st.passcodeConfigured;
    if (st.passcodeConfigured && !st.unlocked) {
      const msg = st.lockoutRemainingSec > 0 ? ("Too many tries. Please wait " + st.lockoutRemainingSec + "s.") : "";
      showLockedView(msg);
    } else if (!st.passcodeConfigured) {
      showSetupView();
    } else {
      showUnlockedView();
    }
  } catch (e) {
    setConnPill("offline", "OFFLINE");
    toast("Couldn't reach GAYMBOIII. Check your Wi-Fi connection.", true);
  }
}

boot();
</script>
</body>
</html>
`
