package parentconn

import (
	"encoding/json"
	"fmt"
	"html"
	"net"
	"net/http"
	"os"
	"strings"
	"time"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/reflect/protodesc"
	"google.golang.org/protobuf/types/descriptorpb"

	"github.com/aren55555/rg35xx-pro/internal/cartridge"
	"github.com/aren55555/rg35xx-pro/internal/settings"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
	"github.com/aren55555/rg35xx-pro/internal/settingspb/settingspbconnect"
)

const contentTypeProtobuf = "application/x-protobuf"

func (s *Session) newHTTPHandler() http.Handler {
	mux := http.NewServeMux()

	// Canonical Connect RPC service: /gaymboiii.v1.ParentService/<Method>
	// Supports Connect JSON, Connect Binary Protobuf, and gRPC-Web clients over HTTP/1.1.
	rpcPath, rpcHandler := settingspbconnect.NewParentServiceHandler(
		&parentRPC{s: s},
		connect.WithInterceptors(s.connectAuthInterceptor()),
		connect.WithReadMaxBytes(int(cartridge.DefaultMaxCompressedBytes+(1<<20))),
	)
	mux.Handle(rpcPath, s.wrapConnectHTTP(rpcHandler))

	// Captive portal & binary asset / download endpoints.
	mux.HandleFunc("/capport", s.handleCapport)
	mux.HandleFunc("/api/v1/settings.pb", s.handleAPIV1SettingsDownload)
	mux.HandleFunc("/api/v1/descriptor.pb", s.handleAPIV1Descriptor)
	mux.HandleFunc("/api/v1/cartridges/", s.handleCartridgeCover)
	mux.HandleFunc("/", s.handleRootOrPortal)
	return mux
}

func clientIPFromReq(r *http.Request) string {
	if host, _, err := net.SplitHostPort(r.RemoteAddr); err == nil {
		return host
	}
	return r.RemoteAddr
}

// handleAPIV1SettingsDownload downloads the raw deterministic binary protobuf file (.pb).
func (s *Session) handleAPIV1SettingsDownload(w http.ResponseWriter, r *http.Request) {
	if !s.authorizeToken(r) {
		http.Error(w, "invalid token", http.StatusForbidden)
		return
	}
	if !s.authorizeUnlock(r) {
		http.Error(w, "parent passcode required", http.StatusUnauthorized)
		return
	}
	if r.Method != http.MethodGet {
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	s.noteClientContact(clientIPFromReq(r), true, "EXPORTED .PB")
	raw, err := settings.MarshalBinary(s.hooks.Settings.RedactedSnapshot())
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", contentTypeProtobuf)
	w.Header().Set("Content-Disposition", `attachment; filename="gaymboiii-settings.pb"`)
	w.Header().Set("Cache-Control", "no-store")
	_, _ = w.Write(raw)
}

// handleAPIV1Descriptor serves a FileDescriptorSet for the full gaymboiii.v1 schema
// (settings.proto, cartridge.proto, and parent.proto) for tools like buf curl.
func (s *Session) handleAPIV1Descriptor(w http.ResponseWriter, r *http.Request) {
	if !s.authorizeToken(r) {
		http.Error(w, "invalid token", http.StatusForbidden)
		return
	}
	fds := &descriptorpb.FileDescriptorSet{
		File: []*descriptorpb.FileDescriptorProto{
			protodesc.ToFileDescriptorProto(settingspb.File_gaymboiii_v1_settings_proto),
			protodesc.ToFileDescriptorProto(settingspb.File_gaymboiii_v1_cartridge_proto),
			protodesc.ToFileDescriptorProto(settingspb.File_gaymboiii_v1_parent_proto),
		},
	}
	raw, err := proto.Marshal(fds)
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", contentTypeProtobuf)
	w.Header().Set("Cache-Control", "no-store")
	_, _ = w.Write(raw)
}

// handleCartridgeCover serves GET /api/v1/cartridges/<id>/cover.png for <img> rendering in the portal.
func (s *Session) handleCartridgeCover(w http.ResponseWriter, r *http.Request) {
	if !s.authorizeToken(r) {
		http.Error(w, "invalid token", http.StatusForbidden)
		return
	}
	if !s.authorizeUnlock(r) {
		http.Error(w, "parent passcode required", http.StatusUnauthorized)
		return
	}
	if r.Method != http.MethodGet {
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	if s.hooks.Cartridges == nil {
		http.Error(w, "cartridge store unavailable", http.StatusServiceUnavailable)
		return
	}
	rest := strings.Trim(strings.TrimPrefix(r.URL.Path, "/api/v1/cartridges/"), "/")
	parts := strings.Split(rest, "/")
	if len(parts) != 2 || parts[1] != "cover.png" || !cartridge.IsValidID(parts[0]) {
		http.NotFound(w, r)
		return
	}
	inst, ok, err := s.hooks.Cartridges.Get(parts[0])
	if err != nil || !ok {
		http.NotFound(w, r)
		return
	}
	raw, err := os.ReadFile(inst.CoverPath)
	if err != nil {
		http.NotFound(w, r)
		return
	}
	w.Header().Set("Content-Type", "image/png")
	w.Header().Set("Cache-Control", "no-store")
	_, _ = w.Write(raw)
}

func (s *Session) applySettingsSideEffects(ds *settingspb.DeviceSettings, clientIP, event string) {
	s.mu.Lock()
	if ds.PlayTime != nil && ds.PlayTime.ActiveSession != nil && ds.PlayTime.ActiveSession.ExpiresUnixSec > 0 {
		s.sessionEnd = time.Unix(ds.PlayTime.ActiveSession.ExpiresUnixSec, 0)
	} else {
		s.sessionEnd = time.Time{}
	}
	if ds.Clock != nil && ds.Clock.Timezone != "" {
		s.timezone = ds.Clock.Timezone
		s.tzOffsetMin = int(ds.Clock.TzOffsetMinutes)
	}
	s.mu.Unlock()

	s.noteClientContact(clientIP, true, event)

	if s.hooks.OnSettingsApplied != nil {
		s.hooks.OnSettingsApplied(ds)
	} else if s.hooks.SetTheme != nil && ds.Display != nil {
		s.hooks.SetTheme(string(settings.ThemeIDFromProto(ds.Display.Theme)))
	}
	if s.hooks.OnSessionUpdate != nil {
		s.hooks.OnSessionUpdate(s.Snapshot().SessionRemaining)
	}
	if s.hooks.OnPing != nil {
		s.hooks.OnPing()
	}
}

func (s *Session) handleCapport(w http.ResponseWriter, r *http.Request) {
	s.noteClientContact(clientIPFromReq(r), false, "")
	snap := s.Snapshot()
	w.Header().Set("Content-Type", "application/captive+json")
	w.Header().Set("Cache-Control", "no-store")
	_ = json.NewEncoder(w).Encode(map[string]any{
		"captive":           true,
		"user-portal-url":   snap.PortalURL,
		"seconds-remaining": int(s.idleRemaining().Seconds()),
	})
}

func (s *Session) handleRootOrPortal(w http.ResponseWriter, r *http.Request) {
	ip := clientIPFromReq(r)
	portalPath := "/p/" + s.token

	if r.URL.Path == portalPath {
		s.noteClientContact(ip, true, "PORTAL OPENED")
		s.servePortalHTML(w)
		return
	}

	// Captive portal probe (Apple CNA /hotspot-detect.html, Android /generate_204,
	// Windows /connecttest.txt, or any root hit): redirect straight into our portal.
	s.noteClientContact(ip, false, "")
	snap := s.Snapshot()
	target := snap.PortalURL
	w.Header().Set("Cache-Control", "no-store, no-cache, must-revalidate")
	w.Header().Set("Location", target)
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.WriteHeader(http.StatusFound)
	escaped := html.EscapeString(target)
	_, _ = fmt.Fprintf(w, `<!doctype html><html><head><meta http-equiv="refresh" content="0;url=%s"><title>GAYMBOIII Parent Connect</title></head><body><a href="%s">Open GAYMBOIII Parent Portal</a></body></html>`, escaped, escaped)
}

func (s *Session) authorizeToken(r *http.Request) bool {
	tok := r.URL.Query().Get("t")
	if tok == "" {
		tok = r.Header.Get("X-Parent-Token")
	}
	return tok == s.token
}

func (s *Session) authorizeUnlock(r *http.Request) bool {
	if !s.passcodeConfigured() {
		return true
	}
	u := strings.TrimSpace(r.Header.Get("X-Parent-Unlock"))
	if u == "" {
		u = strings.TrimSpace(r.URL.Query().Get("u"))
	}
	return s.isUnlockedToken(u)
}

func (s *Session) servePortalHTML(w http.ResponseWriter) {
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	page := strings.ReplaceAll(portalHTMLTemplate, "__TOKEN__", s.token)
	_, _ = w.Write([]byte(page))
}

const portalHTMLTemplate = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<title>GAYMBOIII Parent Portal</title>
<style>
  :root {
    --bg: #0c061a;
    --bg-glow: #211044;
    --card: #170d2e;
    --border: #4a2a8c;
    --accent: #a86eff;
    --accent-hi: #d0b2ff;
    --input-bg: #100822;
    --btn-bg: #27154d;
    --btn-active: #37206b;
    --pri-a: #7c3aed;
    --pri-b: #a855f7;
    --ok: #5ce088;
    --danger: #f25674;
    --text: #f3ecff;
    --muted: #a694cc;
  }
  * { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
  body {
    margin: 0;
    padding: 16px;
    background: radial-gradient(circle at top, var(--bg-glow) 0%, var(--bg) 65%);
    color: var(--text);
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Rounded", "Segoe UI", Roboto, sans-serif;
    min-height: 100vh;
    transition: background-color 180ms ease;
  }
  .wrap { max-width: 480px; margin: 0 auto; }
  header {
    display: flex;
    align-items: center;
    justify-content: space-between;
    margin-bottom: 12px;
  }
  .brand { font-weight: 800; letter-spacing: 0.08em; font-size: 1.15rem; color: var(--accent-hi); }
  .pill {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    padding: 4px 10px;
    border-radius: 999px;
    font-size: 0.76rem;
    font-weight: 700;
    background: rgba(92, 224, 136, 0.14);
    border: 1px solid rgba(92, 224, 136, 0.45);
    color: var(--ok);
  }
  .dot { width: 7px; height: 7px; border-radius: 50%; background: var(--ok); }
  .card {
    background: var(--card);
    border: 1px solid var(--border);
    border-radius: 14px;
    padding: 14px;
    margin-bottom: 12px;
    box-shadow: 0 8px 24px rgba(0, 0, 0, 0.35);
  }
  .card h2 {
    margin: 0 0 10px 0;
    font-size: 0.8rem;
    text-transform: uppercase;
    letter-spacing: 0.09em;
    color: var(--muted);
    display: flex;
    justify-content: space-between;
    align-items: center;
  }
  .stats { display: grid; grid-template-columns: 1fr 1fr; gap: 8px; }
  .stat {
    background: rgba(255, 255, 255, 0.04);
    border: 1px solid rgba(168, 110, 255, 0.2);
    border-radius: 10px;
    padding: 9px 10px;
  }
  .stat .k { font-size: 0.72rem; color: var(--muted); }
  .stat .v { font-size: 0.98rem; font-weight: 700; margin-top: 2px; }
  .row { display: flex; gap: 8px; flex-wrap: wrap; align-items: center; }
  .field { margin-bottom: 10px; }
  .field label { display: flex; justify-content: space-between; font-size: 0.82rem; color: var(--muted); margin-bottom: 4px; }
  input[type=text], input[type=password], input[type=number], input[type=time], select {
    width: 100%;
    padding: 9px 10px;
    border-radius: 9px;
    border: 1px solid var(--border);
    background: var(--input-bg);
    color: var(--text);
    font-size: 0.92rem;
  }
  input[type=range] { width: 100%; accent-color: var(--accent); }
  .chk { display: flex; align-items: center; gap: 8px; font-size: 0.88rem; cursor: pointer; }
  .chk input { width: 18px; height: 18px; accent-color: var(--accent); }
  button, .btn-link {
    flex: 1 1 auto;
    min-height: 42px;
    border-radius: 10px;
    border: 1px solid var(--border);
    background: var(--btn-bg);
    color: var(--text);
    font-weight: 700;
    font-size: 0.88rem;
    padding: 9px 12px;
    cursor: pointer;
    text-align: center;
    text-decoration: none;
    display: inline-flex;
    align-items: center;
    justify-content: center;
  }
  button:active { transform: scale(0.98); background: var(--btn-active); }
  button.primary {
    background: linear-gradient(135deg, var(--pri-a), var(--pri-b));
    border-color: var(--accent-hi);
    color: #fff;
  }
  button.danger {
    background: rgba(242, 86, 116, 0.16);
    border-color: rgba(242, 86, 116, 0.55);
    color: #ff99ad;
  }
  .swatches { display: grid; grid-template-columns: repeat(5, 1fr); gap: 6px; }
  .swatch { font-size: 0.74rem; padding: 9px 3px; }
  .swatch.active { outline: 2px solid var(--ok); background: var(--btn-active); }
  .title-row {
    background: rgba(255,255,255,0.03);
    border: 1px solid rgba(168,110,255,0.22);
    border-radius: 10px;
    padding: 10px;
    margin-bottom: 8px;
  }
  .title-top { display: flex; justify-content: space-between; align-items: center; margin-bottom: 6px; }
  .title-name { font-weight: 700; font-size: 0.92rem; }
  .cart-row { display: flex; gap: 10px; align-items: center; background: rgba(255,255,255,0.03); border: 1px solid rgba(168,110,255,0.22); border-radius: 10px; padding: 9px; margin-bottom: 8px; }
  .cart-cover { width: 64px; height: 48px; border-radius: 6px; border: 1px solid var(--border); image-rendering: pixelated; background: #090414; flex: 0 0 auto; }
  .cart-info { flex: 1 1 auto; min-width: 0; }
  .cart-meta { font-size: 0.74rem; color: var(--muted); margin-top: 2px; }
  .esrb-tag { display: inline-block; font-size: 0.68rem; font-weight: 900; padding: 1px 5px; border-radius: 4px; background: var(--text); color: var(--bg); margin-left: 5px; vertical-align: middle; }
  .pub-row { background: rgba(255,255,255,0.03); border: 1px solid rgba(168,110,255,0.22); border-radius: 10px; padding: 9px; margin-bottom: 8px; font-size: 0.8rem; }
  .pub-key { font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 0.7rem; color: var(--muted); word-break: break-all; margin: 4px 0; }
  .btn-sm { min-height: 32px; padding: 5px 10px; font-size: 0.76rem; flex: 0 0 auto; }
  .grid2 { display: grid; grid-template-columns: 1fr 1fr; gap: 8px; }
  #toast {
    min-height: 22px;
    font-size: 0.85rem;
    font-weight: 600;
    color: var(--ok);
    text-align: center;
    margin: 2px 0 10px;
  }
  .sub { font-size: 0.78rem; color: var(--muted); margin-top: 6px; }
  pre {
    background: #0a0416;
    border: 1px solid rgba(168,110,255,0.25);
    border-radius: 9px;
    padding: 10px;
    font-size: 0.72rem;
    overflow-x: auto;
    color: #cbb8f5;
    max-height: 220px;
  }
</style>
</head>
<body>
<div class="wrap">
  <header>
    <div class="brand">GAYMBOIII OS</div>
    <div class="pill" id="connPill"><span class="dot"></span>CONNECTED</div>
  </header>

  <div id="toast">Checking parent access...</div>

  <div class="card" id="lockCard" style="display:none">
    <h2>Parent Passcode Required <span id="lockBadge">LOCKED</span></h2>
    <p class="sub" style="margin:0 0 12px 0">Enter your parent passcode to manage GAYMBOIII settings and cartridges. Your phone's password manager (Face ID / Touch ID) can autofill this field.</p>
    <form id="unlockForm" onsubmit="unlockPortal(event)" autocomplete="on">
      <input type="text" name="username" value="gaymboiii-parent" autocomplete="username" style="position:absolute;left:-9999px;width:1px;height:1px;opacity:0" tabindex="-1" aria-hidden="true">
      <div class="field">
        <label for="inUnlockPass">Parent Passcode</label>
        <input type="password" id="inUnlockPass" name="password" autocomplete="current-password" placeholder="Enter passcode" required>
      </div>
      <div class="row">
        <button type="submit" class="primary" id="btnUnlock">Unlock Portal</button>
      </div>
      <div class="sub" id="lockMsg" style="color:#ff99ad"></div>
    </form>
  </div>

  <div id="portalBody" style="display:none">
  <div class="card">
    <h2>Console Status <span><span id="stSha"></span> &middot; <span id="stRev">REV 0</span></span></h2>
    <div class="stats">
      <div class="stat"><div class="k">Battery</div><div class="v" id="stBatt">--</div></div>
      <div class="stat"><div class="k">Session Timer</div><div class="v" id="stTimer">OFF</div></div>
      <div class="stat"><div class="k">Console Clock</div><div class="v" id="stClock">--</div></div>
      <div class="stat"><div class="k">Colorway</div><div class="v" id="stTheme">--</div></div>
    </div>
    <div class="row" style="margin-top:10px">
      <button class="primary" onclick="syncTime()">Sync Phone Clock</button>
      <button onclick="pingConsole()">Ping Chime</button>
    </div>
  </div>

  <div class="card">
    <h2>Display &amp; Audio <span>LIVE</span></h2>
    <div class="swatches" style="margin-bottom:12px">
      <button class="swatch" data-theme="COLOR_THEME_PURPLE" onclick="pickTheme('COLOR_THEME_PURPLE', true)">Purple</button>
      <button class="swatch" data-theme="COLOR_THEME_RUBY" onclick="pickTheme('COLOR_THEME_RUBY', true)">Ruby</button>
      <button class="swatch" data-theme="COLOR_THEME_TEAL" onclick="pickTheme('COLOR_THEME_TEAL', true)">Teal</button>
      <button class="swatch" data-theme="COLOR_THEME_STEALTH" onclick="pickTheme('COLOR_THEME_STEALTH', true)">Stealth</button>
      <button class="swatch" data-theme="COLOR_THEME_FOREST" onclick="pickTheme('COLOR_THEME_FOREST', true)">Forest</button>
    </div>
    <div class="field">
      <label><span>Brightness</span><span id="lblBri">80%</span></label>
      <input type="range" id="inBri" min="10" max="100" step="5" value="80" oninput="document.getElementById('lblBri').textContent=this.value+'%';scheduleSave(150,'Brightness -> '+this.value+'%')" onchange="scheduleSave(0,'Brightness -> '+this.value+'%')">
    </div>
    <div class="field">
      <label><span>Volume</span><span id="lblVol">50%</span></label>
      <input type="range" id="inVol" min="0" max="100" step="5" value="50" oninput="document.getElementById('lblVol').textContent=this.value+'%';scheduleSave(150,'Volume -> '+this.value+'%')" onchange="scheduleSave(0,'Volume -> '+this.value+'%')">
    </div>
    <label class="chk"><input type="checkbox" id="inMute" onchange="scheduleSave(0,this.checked?'Speaker muted':'Speaker unmuted')"> Mute speaker</label>
  </div>

  <div class="card">
    <h2>Play Time &amp; Schedule</h2>
    <div class="row" style="margin-bottom:10px">
      <button onclick="addSession(15)">+15m</button>
      <button onclick="addSession(30)">+30m</button>
      <button onclick="addSession(60)">+60m</button>
      <button onclick="clearSession()">Clear</button>
    </div>
    <div class="grid2 field">
      <div>
        <label>Weekday Limit (min)</label>
        <input type="number" id="inWeekday" min="0" max="1440" value="0" oninput="scheduleSave(450,'Weekday limit updated')" onchange="scheduleSave(0,'Weekday limit updated')">
      </div>
      <div>
        <label>Weekend Limit (min)</label>
        <input type="number" id="inWeekend" min="0" max="1440" value="0" oninput="scheduleSave(450,'Weekend limit updated')" onchange="scheduleSave(0,'Weekend limit updated')">
      </div>
    </div>
    <label class="chk field"><input type="checkbox" id="inBedEn" onchange="scheduleSave(0,this.checked?'Bedtime enabled':'Bedtime disabled')"> Enable Bedtime Quiet Hours</label>
    <div class="grid2 field">
      <div><label>Bedtime Start</label><input type="time" id="inBedStart" value="20:00" onchange="scheduleSave(0,'Bedtime schedule updated')"></div>
      <div><label>Bedtime End</label><input type="time" id="inBedEnd" value="07:00" onchange="scheduleSave(0,'Bedtime schedule updated')"></div>
    </div>
  </div>

  <div class="card">
    <h2>Network &amp; Update Policy</h2>
    <div class="field">
      <label>Network Mode</label>
      <select id="inNetMode" onchange="scheduleSave(0,'Network mode updated')">
        <option value="NETWORK_MODE_OFFLINE_ONLY">Offline Only (Default)</option>
        <option value="NETWORK_MODE_LAN_COOP">LAN Co-op Only (Zero Internet)</option>
        <option value="NETWORK_MODE_PARENT_OTA">Parent OTA Updates (Pinned Host)</option>
      </select>
    </div>
    <label class="chk field"><input type="checkbox" id="inBT" onchange="scheduleSave(0,this.checked?'Bluetooth enabled':'Bluetooth disabled')"> Allow Bluetooth Gamepads</label>
    <div class="grid2 field">
      <div><label>Home Wi-Fi SSID</label><input type="text" id="inWifiSsid" placeholder="Optional" oninput="scheduleSave(650,'Home Wi-Fi SSID updated')" onchange="scheduleSave(0,'Home Wi-Fi SSID updated')"></div>
      <div><label>Wi-Fi Password <span id="lblPsk"></span></label><input type="password" id="inWifiPsk" placeholder="Leave blank to keep" onchange="scheduleSave(0,'Wi-Fi password updated')"></div>
    </div>
    <div class="field">
      <label>Pinned Catalog URL</label>
      <input type="text" id="inCatalogUrl" placeholder="https://..." oninput="scheduleSave(650,'Catalog URL updated')" onchange="scheduleSave(0,'Catalog URL updated')">
    </div>
  </div>

  <div class="card">
    <h2>Discover &amp; Load Remote Cartridges</h2>
    <div class="row" style="margin-bottom:8px">
      <input type="text" id="inDiscoverUrl" placeholder="Catalog URL (blank = all trusted publishers)" style="flex:1 1 200px">
      <button class="primary btn-sm" onclick="discoverCartridges()">Check Catalog</button>
    </div>
    <div id="discoverList" class="sub">Tap <strong>Check Catalog</strong> to discover signed cartridges from your remote host (requires Parent OTA Home Wi-Fi or local dev LAN).</div>
  </div>

  <div class="card">
    <h2>Installed Cartridges <span id="cartCount">0</span></h2>
    <div id="cartList" class="sub">Loading installed cartridges...</div>
    <div class="row" style="margin-top:8px">
      <button class="primary" onclick="document.getElementById('upCartFile').click()">Install .gbcart.tar.gz</button>
      <input type="file" id="upCartFile" accept=".gz,.tgz,.gbcart.tar.gz,application/gzip,application/octet-stream" style="display:none" onchange="uploadCartridge(this)">
    </div>
    <div class="sub">Sent as Connect binary protobuf (<code>InstallCartridge</code>), verified via Ed25519 keyring, and hot-loaded live.</div>
  </div>

  <div class="card">
    <h2>Trusted Publishers Keyring</h2>
    <div id="pubList" class="sub">Loading publishers...</div>
    <details style="margin-top:8px">
      <summary class="sub" style="cursor:pointer">+ Add trusted publisher key</summary>
      <div style="margin-top:8px">
        <div class="grid2 field">
          <div><label>Publisher ID</label><input type="text" id="newPubId" placeholder="friend-studio"></div>
          <div><label>Name</label><input type="text" id="newPubName" placeholder="Friend Studio"></div>
        </div>
        <div class="field"><label>Ed25519 Public Key (64 hex chars)</label><input type="text" id="newPubKey" placeholder="64 lowercase hex chars"></div>
        <div class="field"><label>Catalog URL (optional)</label><input type="text" id="newPubCat" placeholder="https://..."></div>
        <button onclick="addPublisher()">Add Publisher &amp; Save</button>
      </div>
    </details>
  </div>

  <div class="card">
    <h2>Titles &amp; Per-Game Limits</h2>
    <div id="titlesList" class="sub">Loading installed titles...</div>
    <div class="sub">Every change syncs live to <code>MUOS/gaymboiii/config/settings.pb</code> and applies immediately.</div>
  </div>

  <div class="card">
    <h2>Protobuf Backup &amp; Schema</h2>
    <div class="row" style="margin-bottom:8px">
      <a class="btn-link" id="dlPbLink" href="#">Download .pb</a>
      <button onclick="document.getElementById('upPbFile').click()">Upload .pb</button>
      <input type="file" id="upPbFile" accept=".pb,application/x-protobuf" style="display:none" onchange="uploadPB(this)">
    </div>
    <details>
      <summary class="sub" style="cursor:pointer">Inspect live ProtoJSON payload</summary>
      <pre id="protoPreview">{}</pre>
    </details>
  </div>

  <div class="card">
    <h2>Parent Passcode Security <span id="passStatusBadge">NOT SET</span></h2>
    <p class="sub" style="margin:0 0 10px 0">Require a parent passcode after scanning the QR code so kids cannot change limits or load games. Save it in iCloud Keychain / Google Password Manager for 1-tap Face ID unlock.</p>
    <form id="passForm" onsubmit="savePasscode(event)" autocomplete="on">
      <input type="text" name="username" value="gaymboiii-parent" autocomplete="username" style="position:absolute;left:-9999px;width:1px;height:1px;opacity:0" tabindex="-1" aria-hidden="true">
      <div class="field" id="curPassWrap" style="display:none">
        <label for="inCurPass">Current Passcode</label>
        <input type="password" id="inCurPass" name="current-password" autocomplete="current-password" placeholder="Required to change or remove">
      </div>
      <div class="grid2 field">
        <div>
          <label for="inNewPass">New Passcode (4+ chars)</label>
          <input type="password" id="inNewPass" name="new-password" autocomplete="new-password" placeholder="4+ characters">
        </div>
        <div>
          <label for="inConfPass">Confirm Passcode</label>
          <input type="password" id="inConfPass" name="confirm-password" autocomplete="new-password" placeholder="Repeat passcode">
        </div>
      </div>
      <div class="row">
        <button type="submit" class="primary" id="btnSavePass">Enable Parent Passcode</button>
        <button type="button" class="danger" id="btnRemovePass" style="display:none" onclick="removePasscode()">Remove Lock</button>
      </div>
    </form>
  </div>

  <div class="card">
    <div class="row">
      <button class="danger" onclick="disconnect()">Disconnect &amp; Turn Off Wi-Fi</button>
    </div>
    <div class="sub">Unloads 8821cs Wi-Fi driver immediately and returns console to 100% offline.</div>
  </div>
  </div>
</div>

<script>
const TOKEN = "__TOKEN__";
const RPC_BASE = "/gaymboiii.v1.ParentService/";
let currentSettings = null;
let selectedTheme = "COLOR_THEME_PURPLE";
let unlockToken = "";
let passcodeConfigured = false;
let portalUnlocked = false;
let statusTimer = null;
let saveTimer = null;
let saveInFlight = false;
let saveQueued = false;
let queuedReason = "";
let lastKnownRevision = 0;

const THEME_PALETTES = {
  COLOR_THEME_PURPLE: { label: "PURPLE", bg: "#0c061a", glow: "#211044", card: "#170d2e", border: "#4a2a8c", accent: "#a86eff", hi: "#d0b2ff", input: "#100822", btn: "#27154d", active: "#37206b", priA: "#7c3aed", priB: "#a855f7", muted: "#a694cc" },
  COLOR_THEME_RUBY:   { label: "RUBY",   bg: "#1a060c", glow: "#441022", card: "#2b0c16", border: "#8c2a48", accent: "#ff5c8a", hi: "#ffb2c8", input: "#18060c", btn: "#461425", active: "#631c35", priA: "#be123c", priB: "#f43f5e", muted: "#d498ab" },
  COLOR_THEME_TEAL:   { label: "TEAL",   bg: "#04181a", glow: "#0c3c42", card: "#09272b", border: "#1f7480", accent: "#3ad6e8", hi: "#a8f1fa", input: "#05191c", btn: "#113f47", active: "#185963", priA: "#0d9488", priB: "#06b6d4", muted: "#8ec4cc" },
  COLOR_THEME_STEALTH:{ label: "STEALTH",bg: "#090b0f", glow: "#1e2430", card: "#131720", border: "#3b4559", accent: "#94a3b8", hi: "#e2e8f0", input: "#0c0f15", btn: "#1e2533", active: "#2f394d", priA: "#334155", priB: "#64748b", muted: "#94a3b8" },
  COLOR_THEME_FOREST: { label: "FOREST", bg: "#042312", glow: "#0b4a28", card: "#082f1a", border: "#1c6b3d", accent: "#34d399", hi: "#a7f3d0", input: "#041c0e", btn: "#0e4727", active: "#166338", priA: "#15803d", priB: "#10b981", muted: "#8ec9a7" }
};

function applyPortalTheme(t) {
  const p = THEME_PALETTES[t] || THEME_PALETTES.COLOR_THEME_PURPLE;
  const r = document.documentElement.style;
  r.setProperty("--bg", p.bg);
  r.setProperty("--bg-glow", p.glow);
  r.setProperty("--card", p.card);
  r.setProperty("--border", p.border);
  r.setProperty("--accent", p.accent);
  r.setProperty("--accent-hi", p.hi);
  r.setProperty("--input-bg", p.input);
  r.setProperty("--btn-bg", p.btn);
  r.setProperty("--btn-active", p.active);
  r.setProperty("--pri-a", p.priA);
  r.setProperty("--pri-b", p.priB);
  r.setProperty("--muted", p.muted);
  return p.label;
}

function themeProtoFromName(name) {
  const key = "COLOR_THEME_" + String(name || "").toUpperCase();
  return THEME_PALETTES[key] ? key : "COLOR_THEME_PURPLE";
}

function updateDownloadLink() {
  let href = "/api/v1/settings.pb?t=" + encodeURIComponent(TOKEN);
  if (unlockToken) href += "&u=" + encodeURIComponent(unlockToken);
  document.getElementById("dlPbLink").href = href;
}
updateDownloadLink();

function toast(msg, isErr) {
  const el = document.getElementById("toast");
  el.textContent = msg;
  el.style.color = isErr ? "#ff99ad" : "#5ce088";
}

function fmtTimer(sec) {
  if (!sec || sec <= 0) return "OFF";
  const m = Math.floor(sec / 60), s = sec % 60;
  return m + "m " + String(s).padStart(2, "0") + "s";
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
      showLockedView("Session locked — enter parent passcode.");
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
      showLockedView("Session locked — enter parent passcode.");
    }
    throw new Error(err.message);
  }
  return r.arrayBuffer();
}

function pickTheme(t, liveSave) {
  selectedTheme = t;
  const label = applyPortalTheme(t);
  document.querySelectorAll(".swatch").forEach(b => b.classList.toggle("active", b.dataset.theme === t));
  document.getElementById("stTheme").textContent = label;
  if (liveSave) scheduleSave(0, "Colorway -> " + label);
}

function escHtml(s) {
  return String(s || "").replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
}

function fmtCategory(c) {
  return String(c || "arcade").replace(/^CARTRIDGE_CATEGORY_/, "").toLowerCase();
}

function fmtESRB(r) {
  const m = { AGE_RATING_E: "E", AGE_RATING_E10: "E10+", AGE_RATING_T: "T", AGE_RATING_M: "M", AGE_RATING_RP: "RP" };
  return m[r] || "RP";
}

function renderTitles(titles) {
  const box = document.getElementById("titlesList");
  if (!titles || titles.length === 0) {
    box.textContent = "No titles discovered yet.";
    return;
  }
  box.innerHTML = "";
  titles.forEach((tp, idx) => {
    const div = document.createElement("div");
    div.className = "title-row";
    div.innerHTML =
      '<div class="title-top">' +
        '<span class="title-name">' + escHtml(tp.title || tp.id) + '</span>' +
        '<label class="chk"><input type="checkbox" data-ti="' + idx + '" data-f="enabled"' + (tp.enabled ? ' checked' : '') + ' onchange="scheduleSave(0,\'Title rule updated\')"> Enabled</label>' +
      '</div>' +
      '<div class="grid2">' +
        '<div><label class="sub">Daily Cap (min, 0=global)</label><input type="number" min="0" max="1440" data-ti="' + idx + '" data-f="dailyLimitMinutes" value="' + (tp.dailyLimitMinutes || 0) + '" oninput="scheduleSave(450,\'Title limit updated\')" onchange="scheduleSave(0,\'Title limit updated\')"></div>' +
        '<div style="display:flex;align-items:flex-end;padding-bottom:6px"><label class="chk"><input type="checkbox" data-ti="' + idx + '" data-f="exemptFromDailyLimit"' + (tp.exemptFromDailyLimit ? ' checked' : '') + ' onchange="scheduleSave(0,\'Title rule updated\')"> Educational / Exempt</label></div>' +
      '</div>';
    box.appendChild(div);
  });
}

function renderPublishers(pubs) {
  const box = document.getElementById("pubList");
  if (!pubs || pubs.length === 0) {
    box.textContent = "Built-in official publisher key active.";
    return;
  }
  box.innerHTML = "";
  pubs.forEach((p, idx) => {
    const div = document.createElement("div");
    div.className = "pub-row";
    const rmBtn = p.builtin ? "" : '<button class="danger btn-sm" onclick="removePublisher(' + idx + ')">Remove</button>';
    div.innerHTML =
      '<div class="title-top">' +
        '<span class="title-name">' + escHtml(p.name || p.id) + (p.builtin ? ' <span class="sub">(Built-in)</span>' : '') + '</span>' +
        '<div class="row" style="gap:6px">' +
          '<label class="chk"><input type="checkbox" data-pi="' + idx + '"' + (p.enabled ? ' checked' : '') + ' onchange="scheduleSave(0,\'Publisher keyring updated\')"> Trusted</label>' +
          rmBtn +
        '</div>' +
      '</div>' +
      '<div class="pub-key">' + escHtml(p.ed25519PubkeyHex) + '</div>';
    box.appendChild(div);
  });
}

function populateForm(ds) {
  ds = ds || {};
  currentSettings = ds;
  lastKnownRevision = Number(ds.revision || 0);
  document.getElementById("stRev").textContent = "REV " + lastKnownRevision;
  pickTheme((ds.display && ds.display.theme) || "COLOR_THEME_PURPLE", false);
  const bri = (ds.display && ds.display.brightnessPct) || 80;
  document.getElementById("inBri").value = bri;
  document.getElementById("lblBri").textContent = bri + "%";
  const vol = (ds.audio && ds.audio.volumePct != null) ? ds.audio.volumePct : 50;
  document.getElementById("inVol").value = vol;
  document.getElementById("lblVol").textContent = vol + "%";
  document.getElementById("inMute").checked = !!(ds.audio && ds.audio.muted);

  const pt = ds.playTime || {};
  document.getElementById("inWeekday").value = pt.dailyLimitWeekdayMinutes || 0;
  document.getElementById("inWeekend").value = pt.dailyLimitWeekendMinutes || 0;
  const bed = pt.bedtime || {};
  document.getElementById("inBedEn").checked = !!bed.enabled;
  document.getElementById("inBedStart").value = minToTime(bed.startMinuteOfDay != null ? bed.startMinuteOfDay : 1200);
  document.getElementById("inBedEnd").value = minToTime(bed.endMinuteOfDay != null ? bed.endMinuteOfDay : 420);

  const net = ds.network || {};
  document.getElementById("inNetMode").value = net.mode || "NETWORK_MODE_OFFLINE_ONLY";
  document.getElementById("inBT").checked = !!net.bluetoothControllersEnabled;
  const wifi = net.homeWifi || {};
  document.getElementById("inWifiSsid").value = wifi.ssid || "";
  document.getElementById("inWifiPsk").value = "";
  document.getElementById("lblPsk").textContent = wifi.hasPsk ? "(Saved)" : "";
  document.getElementById("inCatalogUrl").value = (net.updatePolicy && net.updatePolicy.catalogUrl) || "";

  renderTitles(ds.titles || []);
  renderPublishers((net.updatePolicy && net.updatePolicy.publishers) || []);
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
  ds.network.mode = document.getElementById("inNetMode").value;
  ds.network.bluetoothControllersEnabled = document.getElementById("inBT").checked;
  const newPsk = document.getElementById("inWifiPsk").value;
  ds.network.homeWifi = {
    ssid: document.getElementById("inWifiSsid").value.trim(),
    psk: newPsk,
    hasPsk: !!(newPsk || (currentSettings && currentSettings.network && currentSettings.network.homeWifi && currentSettings.network.homeWifi.hasPsk))
  };
  ds.network.updatePolicy = ds.network.updatePolicy || {};
  ds.network.updatePolicy.catalogUrl = document.getElementById("inCatalogUrl").value.trim();
  if (Array.isArray(ds.network.updatePolicy.publishers)) {
    document.querySelectorAll("[data-pi]").forEach(el => {
      const idx = parseInt(el.dataset.pi, 10);
      if (ds.network.updatePolicy.publishers[idx]) {
        ds.network.updatePolicy.publishers[idx].enabled = el.checked;
      }
    });
  }
  if (Array.isArray(ds.titles)) {
    document.querySelectorAll("[data-ti]").forEach(el => {
      const idx = parseInt(el.dataset.ti, 10);
      const field = el.dataset.f;
      if (!ds.titles[idx]) return;
      if (el.type === "checkbox") ds.titles[idx][field] = el.checked;
      else ds.titles[idx][field] = parseInt(el.value, 10) || 0;
    });
  }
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
  queuedReason = reason || "Settings synced";
  if (saveTimer) { clearTimeout(saveTimer); saveTimer = null; }
  toast("Syncing...");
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
  const reason = queuedReason || "Synced";
  const hadNewPsk = document.getElementById("inWifiPsk").value.length > 0;
  try {
    const res = await rpc("UpdateSettings", { settings: collectSettings() });
    const saved = res.settings || {};
    currentSettings = saved;
    lastKnownRevision = Number(saved.revision || 0);
    document.getElementById("stRev").textContent = "REV " + lastKnownRevision;
    document.getElementById("protoPreview").textContent = JSON.stringify(saved, null, 2);
    const hasPsk = !!(saved.network && saved.network.homeWifi && saved.network.homeWifi.hasPsk);
    document.getElementById("lblPsk").textContent = hasPsk ? "(Saved)" : "";
    if (hadNewPsk && !saveQueued) {
      document.getElementById("inWifiPsk").value = "";
    }
    toast(reason + " (REV " + lastKnownRevision + ")");
  } catch (e) {
    toast("Sync failed: " + e.message, true);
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
    toast("Enter a publisher ID and valid 64-char hex Ed25519 public key.", true);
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
    toast("Added trusted publisher " + name + "!");
  } catch (e) { toast("Add publisher failed: " + e.message, true); }
}

async function removePublisher(idx) {
  const ds = collectSettings();
  if (!ds.network || !ds.network.updatePolicy || !Array.isArray(ds.network.updatePolicy.publishers)) return;
  if (ds.network.updatePolicy.publishers[idx] && ds.network.updatePolicy.publishers[idx].builtin) return;
  ds.network.updatePolicy.publishers.splice(idx, 1);
  try {
    const res = await rpc("UpdateSettings", { settings: ds });
    populateForm(res.settings);
    toast("Removed publisher from keyring.");
  } catch (e) { toast("Remove failed: " + e.message, true); }
}

async function loadCartridges() {
  const box = document.getElementById("cartList");
  try {
    const res = await rpc("ListCartridges", {});
    const items = res.cartridges || [];
    document.getElementById("cartCount").textContent = String(items.length);
    if (items.length === 0) {
      box.textContent = "No cartridges installed yet. Upload a signed .gbcart.tar.gz below.";
      return;
    }
    box.innerHTML = "";
    items.forEach(c => {
      const m = c.manifest || {};
      const kb = Math.ceil((parseInt(c.totalBytes, 10) || 0) / 1024);
      const desc = Array.isArray(m.contentDescriptors) && m.contentDescriptors.length ? " &middot; " + escHtml(m.contentDescriptors.join(", ")) : "";
      const div = document.createElement("div");
      div.className = "cart-row";
      div.innerHTML =
        '<img class="cart-cover" src="' + escHtml(c.coverUrl) + '" alt="' + escHtml(m.title) + '">' +
        '<div class="cart-info">' +
          '<div class="title-name">' + escHtml(m.title) + ' <span class="esrb-tag">ESRB ' + escHtml(fmtESRB(m.esrbRating)) + '</span> <span class="sub">v' + escHtml(m.version) + '</span></div>' +
          '<div class="cart-meta">' + escHtml(fmtCategory(m.category)) + ' &middot; ' + kb + ' KB &middot; ' + escHtml(m.publisherId) + desc + '</div>' +
        '</div>' +
        '<button class="danger btn-sm" onclick="uninstallCartridge(\'' + escHtml(m.id) + '\', \'' + escHtml(m.title) + '\')">Remove</button>';
      box.appendChild(div);
    });
  } catch (e) {
    box.textContent = "Cartridge store not available.";
  }
}

async function uploadCartridge(input) {
  if (!input.files || !input.files[0]) return;
  const file = input.files[0];
  toast("Uploading & verifying " + file.name + " via Connect binary protobuf...");
  try {
    const buf = await file.arrayBuffer();
    await rpcBinary("InstallCartridge", encodeBytesProto(buf, file.name));
    toast("Installed " + file.name + "!");
    await Promise.all([loadCartridges(), loadSettings()]);
  } catch (e) { toast("Install rejected: " + e.message, true); }
  input.value = "";
}

async function uninstallCartridge(id, title) {
  if (!confirm("Remove " + title + " from GAYMBOIII? (Save data will be kept.)")) return;
  try {
    await rpc("UninstallCartridge", { id: id, deleteSaves: false });
    toast("Removed " + title + " (saves preserved).");
    await Promise.all([loadCartridges(), loadSettings()]);
  } catch (e) { toast("Remove failed: " + e.message, true); }
}

async function discoverCartridges() {
  const box = document.getElementById("discoverList");
  const urlOverride = document.getElementById("inDiscoverUrl").value.trim();
  box.textContent = "Fetching & verifying signed catalog...";
  toast("Checking remote cartridge catalog...");
  try {
    const res = await rpc("DiscoverCartridges", { catalogUrl: urlOverride });
    const items = res.cartridges || [];
    const errs = res.errors || [];
    box.innerHTML = "";
    errs.forEach(er => {
      const p = document.createElement("div");
      p.className = "sub";
      p.style.color = "#ff99ad";
      p.textContent = "Catalog error (" + (er.catalogUrl || er.publisherId) + "): " + er.error;
      box.appendChild(p);
    });
    if (items.length === 0) {
      if (errs.length === 0) box.textContent = "No remote catalogs configured. Set Pinned Catalog URL (or enter one above) and tap Check Catalog.";
      return;
    }
    items.forEach(item => {
      const e = item.entry || {};
      const m = e.manifest || {};
      const kb = Math.ceil((parseInt(e.archiveSizeBytes, 10) || 0) / 1024);
      const st = item.status || "";
      let actionHtml = '<span class="pill" style="font-size:0.7rem">INSTALLED</span>';
      if (st === "REMOTE_CARTRIDGE_STATUS_AVAILABLE") {
        actionHtml = '<button class="primary btn-sm" onclick="installRemote(\'' + escHtml(item.catalogUrl) + '\', \'' + escHtml(m.id) + '\', \'' + escHtml(m.title) + '\')">Load</button>';
      } else if (st === "REMOTE_CARTRIDGE_STATUS_UPDATE_AVAILABLE") {
        actionHtml = '<button class="primary btn-sm" onclick="installRemote(\'' + escHtml(item.catalogUrl) + '\', \'' + escHtml(m.id) + '\', \'' + escHtml(m.title) + '\')">Update</button>';
      }
      const div = document.createElement("div");
      const desc = Array.isArray(m.contentDescriptors) && m.contentDescriptors.length ? " &middot; " + escHtml(m.contentDescriptors.join(", ")) : "";
      div.className = "cart-row";
      div.innerHTML =
        '<img class="cart-cover" src="' + escHtml(e.coverUrl) + '" alt="' + escHtml(m.title) + '">' +
        '<div class="cart-info">' +
          '<div class="title-name">' + escHtml(m.title) + ' <span class="esrb-tag">ESRB ' + escHtml(fmtESRB(m.esrbRating)) + '</span> <span class="sub">v' + escHtml(m.version) + '</span></div>' +
          '<div class="cart-meta">' + escHtml(fmtCategory(m.category)) + ' &middot; ' + kb + ' KB &middot; ' + escHtml(item.publisherName || item.publisherId) + desc + '</div>' +
        '</div>' +
        actionHtml;
      box.appendChild(div);
    });
    toast("Discovered " + items.length + " verified remote cartridge(s).");
  } catch (e) {
    box.textContent = "Discovery failed: " + e.message;
    toast("Discovery failed: " + e.message, true);
  }
}

async function installRemote(catalogUrl, id, title) {
  toast("Downloading & verifying " + title + " on handheld...");
  try {
    const res = await rpc("InstallRemoteCartridge", { catalogUrl: catalogUrl, cartridgeId: id });
    toast("Loaded " + (res.cartridge.manifest.title || title) + " (" + res.verifiedPublisherName + ")!");
    await Promise.all([loadCartridges(), loadSettings(), discoverCartridges()]);
  } catch (e) { toast("Remote install failed: " + e.message, true); }
}

async function uploadPB(input) {
  if (!input.files || !input.files[0]) return;
  try {
    const buf = await input.files[0].arrayBuffer();
    await rpcBinary("ImportSettingsBinary", encodeBytesProto(buf));
    await loadSettings();
    toast("Imported binary .pb via Connect RPC!");
  } catch (e) { toast("Upload failed: " + e.message, true); }
  input.value = "";
}

async function refreshStatus() {
  if (!portalUnlocked) return;
  try {
    const s = await rpc("GetStatus", {});
    const batt = s.batteryPct != null ? s.batteryPct : -1;
    document.getElementById("stBatt").textContent =
      batt >= 0 ? (s.charging ? "+" : "") + batt + "%" : "N/A";
    document.getElementById("stTimer").textContent = fmtTimer(s.sessionRemainingSec);
    document.getElementById("stClock").textContent = s.consoleTime || "--";
    document.getElementById("stTheme").textContent = (s.theme || "--").toUpperCase();
    document.getElementById("stSha").textContent = s.buildSha ? ("BUILD " + s.buildSha) : "DEV";
    const remoteRev = Number(s.revision || 0);
    if (remoteRev > lastKnownRevision && !saveInFlight && !saveTimer && !isEditingInput()) {
      await loadSettings();
    } else if (s.theme && !saveInFlight && !saveTimer) {
      const tp = themeProtoFromName(s.theme);
      if (tp !== selectedTheme) pickTheme(tp, false);
    }
  } catch (e) {
    document.getElementById("connPill").textContent = "OFFLINE";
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
    toast("Clock synced: " + (r.consoleTime || "OK"));
    await loadSettings();
    refreshStatus();
  } catch (e) { toast("Sync failed: " + e.message, true); }
}

async function pingConsole() {
  try {
    await rpc("Ping", {});
    toast("Ping sent — listen for chime on GAYMBOIII!");
  } catch (e) { toast("Ping failed: " + e.message, true); }
}

async function addSession(mins) {
  try {
    const r = await rpc("AdjustSession", { addMinutes: mins, clear: false });
    toast("Added +" + mins + " min (" + fmtTimer(r.sessionRemainingSec) + " left)");
    await loadSettings();
    refreshStatus();
  } catch (e) { toast("Timer update failed: " + e.message, true); }
}

async function clearSession() {
  try {
    await rpc("AdjustSession", { clear: true });
    toast("Session timer cleared");
    await loadSettings();
    refreshStatus();
  } catch (e) { toast("Clear failed: " + e.message, true); }
}

async function disconnect() {
  try {
    await rpc("Disconnect", {});
    document.getElementById("connPill").textContent = "DISCONNECTED";
    toast("Wi-Fi turned off. You can close this window.");
  } catch (e) { toast("Disconnect sent."); }
}

function updatePasscodeUI() {
  document.getElementById("passStatusBadge").textContent = passcodeConfigured ? "ENABLED" : "NOT SET";
  document.getElementById("curPassWrap").style.display = passcodeConfigured ? "block" : "none";
  document.getElementById("btnRemovePass").style.display = passcodeConfigured ? "inline-flex" : "none";
  document.getElementById("btnSavePass").textContent = passcodeConfigured ? "Update Passcode" : "Enable Parent Passcode";
}

function showLockedView(msg) {
  portalUnlocked = false;
  if (statusTimer) { clearInterval(statusTimer); statusTimer = null; }
  document.getElementById("portalBody").style.display = "none";
  document.getElementById("lockCard").style.display = "block";
  document.getElementById("connPill").textContent = "LOCKED";
  document.getElementById("lockMsg").textContent = msg || "";
  toast("Enter parent passcode to unlock.", !!msg);
  setTimeout(() => {
    const el = document.getElementById("inUnlockPass");
    if (el) el.focus();
  }, 60);
}

function showUnlockedView() {
  portalUnlocked = true;
  document.getElementById("lockCard").style.display = "none";
  document.getElementById("portalBody").style.display = "block";
  document.getElementById("connPill").innerHTML = '<span class="dot"></span>CONNECTED';
  updatePasscodeUI();
  updateDownloadLink();
  toast("Connect RPC (gaymboiii.v1.ParentService) active");
  loadSettings().then(() => { refreshStatus(); loadCartridges(); });
  if (!statusTimer) statusTimer = setInterval(refreshStatus, 2500);
}

async function unlockPortal(ev) {
  ev.preventDefault();
  const passEl = document.getElementById("inUnlockPass");
  const pass = passEl.value;
  if (!pass) return;
  document.getElementById("lockMsg").textContent = "Verifying...";
  try {
    const res = await rpc("UnlockParent", { passcode: pass });
    unlockToken = res.unlockToken || "";
    passEl.value = "";
    document.getElementById("lockMsg").textContent = "";
    showUnlockedView();
    toast("Parent portal unlocked!");
  } catch (e) {
    document.getElementById("lockMsg").textContent = e.message;
    toast("Unlock failed: " + e.message, true);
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
    toast("New passcode and confirmation do not match.", true);
    return;
  }
  if (passcodeConfigured && !cur) {
    toast("Enter your current passcode to update it.", true);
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
    toast("Parent passcode enabled & saved!");
  } catch (e) { toast("Passcode update failed: " + e.message, true); }
}

async function removePasscode() {
  const cur = document.getElementById("inCurPass").value;
  if (!cur) {
    toast("Enter your current passcode first to remove the lock.", true);
    return;
  }
  if (!confirm("Remove the Parent Passcode lock? Anyone who scans the QR code will be able to access Parent Connect.")) return;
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
    toast("Parent passcode removed.");
  } catch (e) { toast("Remove failed: " + e.message, true); }
}

async function boot() {
  try {
    const st = await rpc("GetAuthStatus", {});
    passcodeConfigured = !!st.passcodeConfigured;
    if (st.passcodeConfigured && !st.unlocked) {
      const msg = st.lockoutRemainingSec > 0 ? ("Too many failed attempts. Retry in " + st.lockoutRemainingSec + "s.") : "";
      showLockedView(msg);
    } else {
      showUnlockedView();
    }
  } catch (e) {
    toast("Unable to reach console: " + e.message, true);
  }
}

boot();
</script>
</body>
</html>
`
