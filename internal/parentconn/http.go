package parentconn

import (
	"encoding/json"
	"fmt"
	"html"
	"io"
	"net"
	"net/http"
	"strings"
	"time"

	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/reflect/protodesc"

	"github.com/aren55555/rg35xx-pro/internal/artwork"
	"github.com/aren55555/rg35xx-pro/internal/settings"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

const contentTypeProtobuf = "application/x-protobuf"

func (s *Session) newHTTPHandler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/capport", s.handleCapport)
	mux.HandleFunc("/api/v1/settings", s.handleAPIV1Settings)
	mux.HandleFunc("/api/v1/settings.pb", s.handleAPIV1SettingsDownload)
	mux.HandleFunc("/api/v1/descriptor.pb", s.handleAPIV1Descriptor)
	mux.HandleFunc("/api/status", s.handleAPIStatus)
	mux.HandleFunc("/api/sync-time", s.handleAPISyncTime)
	mux.HandleFunc("/api/ping", s.handleAPIPing)
	mux.HandleFunc("/api/theme", s.handleAPITheme)
	mux.HandleFunc("/api/session", s.handleAPISession)
	mux.HandleFunc("/api/disconnect", s.handleAPIDisconnect)
	mux.HandleFunc("/", s.handleRootOrPortal)
	return mux
}

func clientIPFromReq(r *http.Request) string {
	if host, _, err := net.SplitHostPort(r.RemoteAddr); err == nil {
		return host
	}
	return r.RemoteAddr
}

func wantsProtobuf(r *http.Request) bool {
	if strings.EqualFold(r.URL.Query().Get("format"), "pb") {
		return true
	}
	return strings.Contains(strings.ToLower(r.Header.Get("Accept")), contentTypeProtobuf)
}

func isProtobufBody(r *http.Request) bool {
	ct := strings.ToLower(r.Header.Get("Content-Type"))
	return strings.Contains(ct, contentTypeProtobuf) || strings.Contains(ct, "application/octet-stream")
}

func (s *Session) writeSettingsResponse(w http.ResponseWriter, r *http.Request, ds *settingspb.DeviceSettings) {
	redacted := settings.Redacted(ds)
	w.Header().Set("Cache-Control", "no-store")
	if wantsProtobuf(r) {
		raw, err := settings.MarshalBinary(redacted)
		if err != nil {
			http.Error(w, err.Error(), http.StatusInternalServerError)
			return
		}
		w.Header().Set("Content-Type", contentTypeProtobuf)
		_, _ = w.Write(raw)
		return
	}
	raw, err := settings.MarshalJSON(redacted)
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	_, _ = w.Write(raw)
}

// handleAPIV1Settings serves GET/PUT/POST for canonical gaymboiii.v1.DeviceSettings
// in either binary protobuf (application/x-protobuf) or canonical ProtoJSON (application/json).
func (s *Session) handleAPIV1Settings(w http.ResponseWriter, r *http.Request) {
	if !s.authorizeToken(r) {
		http.Error(w, "invalid token", http.StatusForbidden)
		return
	}
	switch r.Method {
	case http.MethodGet:
		s.noteClientContact(clientIPFromReq(r), true, "")
		s.writeSettingsResponse(w, r, s.hooks.Settings.RedactedSnapshot())
	case http.MethodPut, http.MethodPost:
		raw, err := io.ReadAll(io.LimitReader(r.Body, 256*1024))
		if err != nil {
			http.Error(w, "read body failed", http.StatusBadRequest)
			return
		}
		var incoming *settingspb.DeviceSettings
		if isProtobufBody(r) {
			incoming, err = settings.UnmarshalBinary(raw)
		} else {
			incoming, err = settings.UnmarshalJSON(raw)
		}
		if err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		updated, err := s.hooks.Settings.Replace(incoming)
		if err != nil {
			http.Error(w, err.Error(), http.StatusInternalServerError)
			return
		}
		s.applySettingsSideEffects(updated, clientIPFromReq(r), fmt.Sprintf("SAVED REV %d", updated.Revision))
		s.writeSettingsResponse(w, r, updated)
	default:
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
	}
}

// handleAPIV1SettingsDownload downloads the raw deterministic binary protobuf file (.pb).
func (s *Session) handleAPIV1SettingsDownload(w http.ResponseWriter, r *http.Request) {
	if !s.authorizeToken(r) {
		http.Error(w, "invalid token", http.StatusForbidden)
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

// handleAPIV1Descriptor serves the compiled FileDescriptorProto for gaymboiii.v1.DeviceSettings.
func (s *Session) handleAPIV1Descriptor(w http.ResponseWriter, r *http.Request) {
	if !s.authorizeToken(r) {
		http.Error(w, "invalid token", http.StatusForbidden)
		return
	}
	fdp := protodesc.ToFileDescriptorProto(settingspb.File_gaymboiii_v1_settings_proto)
	raw, err := proto.Marshal(fdp)
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", contentTypeProtobuf)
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

func (s *Session) handleAPIStatus(w http.ResponseWriter, r *http.Request) {
	if !s.authorizeToken(r) {
		http.Error(w, "invalid token", http.StatusForbidden)
		return
	}
	s.noteClientContact(clientIPFromReq(r), true, "")
	snap := s.Snapshot()
	ds := s.hooks.Settings.RedactedSnapshot()
	battPct, charging := -1, false
	if s.hooks.Battery != nil {
		battPct, charging = s.hooks.Battery()
	}
	theme := string(settings.ThemeIDFromProto(ds.Display.Theme))
	if s.hooks.Theme != nil {
		if t := s.hooks.Theme(); t != "" {
			theme = t
		}
	}
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Cache-Control", "no-store")
	_ = json.NewEncoder(w).Encode(map[string]any{
		"device":            "RG35XX Pro (GAYMBOIII)",
		"state":             snap.State.String(),
		"ssid":              snap.SSID,
		"client_ip":         snap.ClientIP,
		"battery_pct":       battPct,
		"charging":          charging,
		"theme":             theme,
		"revision":          ds.Revision,
		"console_unix":      time.Now().Unix(),
		"console_time":      s.formattedConsoleTime(),
		"console_tz":        snap.Timezone,
		"session_remaining": int(snap.SessionRemaining.Seconds()),
		"last_event":        snap.LastEvent,
		"idle_remaining":    int(s.idleRemaining().Seconds()),
	})
}

func (s *Session) handleAPISyncTime(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	if !s.authorizeToken(r) {
		http.Error(w, "invalid token", http.StatusForbidden)
		return
	}
	var body struct {
		UnixSec      int64  `json:"unix_sec"`
		TZOffsetMin  int    `json:"tz_offset_min"` // JS getTimezoneOffset(): minutes behind UTC (e.g. PST = 480)
		TimezoneName string `json:"timezone"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 4096)).Decode(&body); err != nil {
		http.Error(w, "bad json", http.StatusBadRequest)
		return
	}
	if body.UnixSec < 1700000000 || body.UnixSec > 4102444800 {
		http.Error(w, "unix_sec out of range", http.StatusBadRequest)
		return
	}

	var syncErr error
	if s.hooks.OnClockSync != nil {
		syncErr = s.hooks.OnClockSync(body.UnixSec, body.TimezoneName)
	} else {
		syncErr = applySystemClock(body.UnixSec)
	}

	_, _ = s.hooks.Settings.Update(func(ds *settingspb.DeviceSettings) {
		ds.Clock.Timezone = strings.TrimSpace(body.TimezoneName)
		ds.Clock.TzOffsetMinutes = int32(body.TZOffsetMin)
		ds.Clock.LastSyncedUnixSec = body.UnixSec
	})

	s.mu.Lock()
	s.clockSynced = true
	s.clockOffsetSec = body.UnixSec - time.Now().Unix()
	s.tzOffsetMin = body.TZOffsetMin
	if tz := strings.TrimSpace(body.TimezoneName); tz != "" {
		s.timezone = tz
	}
	s.lastEvent = "CLOCK SYNCED!"
	s.lastActivity = time.Now()
	s.mu.Unlock()

	if s.hooks.OnPing != nil {
		s.hooks.OnPing()
	}

	w.Header().Set("Content-Type", "application/json")
	resp := map[string]any{
		"ok":           syncErr == nil,
		"console_time": s.formattedConsoleTime(),
		"console_tz":   s.Snapshot().Timezone,
	}
	if syncErr != nil {
		resp["note"] = syncErr.Error()
	}
	_ = json.NewEncoder(w).Encode(resp)
}

func (s *Session) handleAPIPing(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	if !s.authorizeToken(r) {
		http.Error(w, "invalid token", http.StatusForbidden)
		return
	}
	s.noteClientContact(clientIPFromReq(r), true, "PING FROM PHONE!")
	if s.hooks.OnPing != nil {
		s.hooks.OnPing()
	}
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(map[string]any{"ok": true})
}

func (s *Session) handleAPITheme(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	if !s.authorizeToken(r) {
		http.Error(w, "invalid token", http.StatusForbidden)
		return
	}
	var body struct {
		Theme string `json:"theme"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 1024)).Decode(&body); err != nil {
		http.Error(w, "bad json", http.StatusBadRequest)
		return
	}
	theme := strings.ToLower(strings.TrimSpace(body.Theme))
	switch theme {
	case "purple", "ruby", "teal", "stealth":
	default:
		http.Error(w, "unknown theme", http.StatusBadRequest)
		return
	}
	updated, _ := s.hooks.Settings.Update(func(ds *settingspb.DeviceSettings) {
		ds.Display.Theme = settings.ThemeProtoFromID(artwork.ThemeID(theme))
	})
	if updated != nil {
		s.applySettingsSideEffects(updated, clientIPFromReq(r), "COLOR -> "+strings.ToUpper(theme))
	}
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(map[string]any{"ok": true, "theme": theme})
}

func (s *Session) handleAPISession(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	if !s.authorizeToken(r) {
		http.Error(w, "invalid token", http.StatusForbidden)
		return
	}
	var body struct {
		AddMinutes int  `json:"add_minutes"`
		Clear      bool `json:"clear"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 1024)).Decode(&body); err != nil {
		http.Error(w, "bad json", http.StatusBadRequest)
		return
	}

	var rem time.Duration
	var expUnix int64
	var evt string
	s.mu.Lock()
	now := time.Now()
	if body.Clear {
		s.sessionEnd = time.Time{}
		rem = 0
		expUnix = 0
		evt = "TIMER CLEARED"
	} else {
		if body.AddMinutes < 1 || body.AddMinutes > 240 {
			s.mu.Unlock()
			http.Error(w, "add_minutes must be 1..240", http.StatusBadRequest)
			return
		}
		base := now
		if s.sessionEnd.After(now) {
			base = s.sessionEnd
		}
		s.sessionEnd = base.Add(time.Duration(body.AddMinutes) * time.Minute)
		rem = s.sessionEnd.Sub(now)
		expUnix = s.sessionEnd.Unix()
		evt = fmt.Sprintf("+%d MIN ADDED", body.AddMinutes)
	}
	s.lastEvent = evt
	s.lastActivity = now
	s.state = StatePortalActive
	s.mu.Unlock()

	_, _ = s.hooks.Settings.Update(func(ds *settingspb.DeviceSettings) {
		ds.PlayTime.ActiveSession.ExpiresUnixSec = expUnix
		if body.Clear {
			ds.PlayTime.ActiveSession.UnlimitedToday = false
			ds.PlayTime.ActiveSession.LockedNow = false
		}
	})

	if s.hooks.OnSessionUpdate != nil {
		s.hooks.OnSessionUpdate(rem)
	}
	if s.hooks.OnPing != nil {
		s.hooks.OnPing()
	}

	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(map[string]any{
		"ok":                true,
		"session_remaining": int(rem.Seconds()),
	})
}

func (s *Session) handleAPIDisconnect(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	if !s.authorizeToken(r) {
		http.Error(w, "invalid token", http.StatusForbidden)
		return
	}
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(map[string]any{"ok": true})

	// Flush HTTP response cleanly before tearing down SoftAP/Wi-Fi.
	go func() {
		time.Sleep(350 * time.Millisecond)
		s.Stop()
		if s.hooks.OnDisconnect != nil {
			s.hooks.OnDisconnect()
		}
	}()
}

func (s *Session) authorizeToken(r *http.Request) bool {
	tok := r.URL.Query().Get("t")
	if tok == "" {
		tok = r.Header.Get("X-Parent-Token")
	}
	return tok == s.token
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
    --card: #170d2e;
    --border: #4a2a8c;
    --accent: #a86eff;
    --accent-hi: #d0b2ff;
    --ok: #5ce088;
    --danger: #f25674;
    --text: #f3ecff;
    --muted: #a694cc;
  }
  * { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
  body {
    margin: 0;
    padding: 16px;
    background: radial-gradient(circle at top, #211044 0%, var(--bg) 65%);
    color: var(--text);
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Rounded", "Segoe UI", Roboto, sans-serif;
    min-height: 100vh;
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
    background: #100822;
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
    background: #27154d;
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
  button:active { transform: scale(0.98); background: #37206b; }
  button.primary {
    background: linear-gradient(135deg, #7c3aed, #a855f7);
    border-color: var(--accent-hi);
    color: #fff;
  }
  button.danger {
    background: rgba(242, 86, 116, 0.16);
    border-color: rgba(242, 86, 116, 0.55);
    color: #ff99ad;
  }
  .swatches { display: grid; grid-template-columns: repeat(4, 1fr); gap: 8px; }
  .swatch { font-size: 0.78rem; padding: 9px 4px; }
  .swatch.active { outline: 2px solid var(--ok); background: #3a2072; }
  .title-row {
    background: rgba(255,255,255,0.03);
    border: 1px solid rgba(168,110,255,0.22);
    border-radius: 10px;
    padding: 10px;
    margin-bottom: 8px;
  }
  .title-top { display: flex; justify-content: space-between; align-items: center; margin-bottom: 6px; }
  .title-name { font-weight: 700; font-size: 0.92rem; }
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

  <div id="toast">Protobuf DeviceSettings link active</div>

  <div class="card">
    <h2>Console Status <span id="stRev">REV 0</span></h2>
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
    <h2>Display &amp; Audio</h2>
    <div class="swatches" style="margin-bottom:12px">
      <button class="swatch" data-theme="COLOR_THEME_PURPLE" onclick="pickTheme('COLOR_THEME_PURPLE')">Purple</button>
      <button class="swatch" data-theme="COLOR_THEME_RUBY" onclick="pickTheme('COLOR_THEME_RUBY')">Ruby</button>
      <button class="swatch" data-theme="COLOR_THEME_TEAL" onclick="pickTheme('COLOR_THEME_TEAL')">Teal</button>
      <button class="swatch" data-theme="COLOR_THEME_STEALTH" onclick="pickTheme('COLOR_THEME_STEALTH')">Stealth</button>
    </div>
    <div class="field">
      <label><span>Brightness</span><span id="lblBri">80%</span></label>
      <input type="range" id="inBri" min="10" max="100" step="5" value="80" oninput="document.getElementById('lblBri').textContent=this.value+'%'">
    </div>
    <div class="field">
      <label><span>Volume</span><span id="lblVol">50%</span></label>
      <input type="range" id="inVol" min="0" max="100" step="5" value="50" oninput="document.getElementById('lblVol').textContent=this.value+'%'">
    </div>
    <label class="chk"><input type="checkbox" id="inMute"> Mute speaker</label>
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
        <input type="number" id="inWeekday" min="0" max="1440" value="0">
      </div>
      <div>
        <label>Weekend Limit (min)</label>
        <input type="number" id="inWeekend" min="0" max="1440" value="0">
      </div>
    </div>
    <label class="chk field"><input type="checkbox" id="inBedEn"> Enable Bedtime Quiet Hours</label>
    <div class="grid2 field">
      <div><label>Bedtime Start</label><input type="time" id="inBedStart" value="20:00"></div>
      <div><label>Bedtime End</label><input type="time" id="inBedEnd" value="07:00"></div>
    </div>
  </div>

  <div class="card">
    <h2>Network &amp; Update Policy</h2>
    <div class="field">
      <label>Network Mode</label>
      <select id="inNetMode">
        <option value="NETWORK_MODE_OFFLINE_ONLY">Offline Only (Default)</option>
        <option value="NETWORK_MODE_LAN_COOP">LAN Co-op Only (Zero Internet)</option>
        <option value="NETWORK_MODE_PARENT_OTA">Parent OTA Updates (Pinned Host)</option>
      </select>
    </div>
    <label class="chk field"><input type="checkbox" id="inBT"> Allow Bluetooth Gamepads</label>
    <div class="grid2 field">
      <div><label>Home Wi-Fi SSID</label><input type="text" id="inWifiSsid" placeholder="Optional"></div>
      <div><label>Wi-Fi Password <span id="lblPsk"></span></label><input type="password" id="inWifiPsk" placeholder="Leave blank to keep"></div>
    </div>
    <div class="field">
      <label>Pinned Catalog URL</label>
      <input type="text" id="inCatalogUrl" placeholder="https://...">
    </div>
  </div>

  <div class="card">
    <h2>Titles &amp; Per-Game Limits</h2>
    <div id="titlesList" class="sub">Loading installed titles...</div>
  </div>

  <div class="card">
    <div class="row">
      <button class="primary" onclick="saveSettings()">Save Settings (Protobuf)</button>
    </div>
    <div class="sub">Saves atomically to <code>gaymboiii-settings.pb</code> and applies live.</div>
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
    <div class="row">
      <button class="danger" onclick="disconnect()">Disconnect &amp; Turn Off Wi-Fi</button>
    </div>
    <div class="sub">Unloads 8821cs Wi-Fi driver immediately and returns console to 100% offline.</div>
  </div>
</div>

<script>
const TOKEN = "__TOKEN__";
const q = "?t=" + encodeURIComponent(TOKEN);
let currentSettings = null;
let selectedTheme = "COLOR_THEME_PURPLE";

document.getElementById("dlPbLink").href = "/api/v1/settings.pb" + q;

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

async function api(path, method, body) {
  const opts = { method: method || "GET" };
  if (body !== undefined) {
    opts.headers = { "Content-Type": "application/json" };
    opts.body = JSON.stringify(body);
  }
  const r = await fetch(path + q, opts);
  if (!r.ok) throw new Error(await r.text());
  return r.json();
}

function pickTheme(t) {
  selectedTheme = t;
  document.querySelectorAll(".swatch").forEach(b => b.classList.toggle("active", b.dataset.theme === t));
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
        '<span class="title-name">' + (tp.title || tp.id) + '</span>' +
        '<label class="chk"><input type="checkbox" data-ti="' + idx + '" data-f="enabled"' + (tp.enabled ? ' checked' : '') + '> Enabled</label>' +
      '</div>' +
      '<div class="grid2">' +
        '<div><label class="sub">Daily Cap (min, 0=global)</label><input type="number" min="0" max="1440" data-ti="' + idx + '" data-f="dailyLimitMinutes" value="' + (tp.dailyLimitMinutes || 0) + '"></div>' +
        '<div style="display:flex;align-items:flex-end;padding-bottom:6px"><label class="chk"><input type="checkbox" data-ti="' + idx + '" data-f="exemptFromDailyLimit"' + (tp.exemptFromDailyLimit ? ' checked' : '') + '> Educational / Exempt</label></div>' +
      '</div>';
    box.appendChild(div);
  });
}

function populateForm(ds) {
  currentSettings = ds;
  document.getElementById("stRev").textContent = "REV " + (ds.revision || 0);
  pickTheme((ds.display && ds.display.theme) || "COLOR_THEME_PURPLE");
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
  document.getElementById("protoPreview").textContent = JSON.stringify(ds, null, 2);
}

async function loadSettings() {
  const ds = await api("/api/v1/settings", "GET");
  populateForm(ds);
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

async function saveSettings() {
  try {
    const saved = await api("/api/v1/settings", "PUT", collectSettings());
    populateForm(saved);
    toast("Saved DeviceSettings protobuf (rev " + saved.revision + ")!");
  } catch (e) { toast("Save failed: " + e.message, true); }
}

async function uploadPB(input) {
  if (!input.files || !input.files[0]) return;
  try {
    const buf = await input.files[0].arrayBuffer();
    const r = await fetch("/api/v1/settings" + q, {
      method: "PUT",
      headers: { "Content-Type": "application/x-protobuf" },
      body: buf
    });
    if (!r.ok) throw new Error(await r.text());
    const saved = await r.json();
    populateForm(saved);
    toast("Uploaded binary .pb (rev " + saved.revision + ")!");
  } catch (e) { toast("Upload failed: " + e.message, true); }
  input.value = "";
}

async function refreshStatus() {
  try {
    const s = await api("/api/status", "GET");
    document.getElementById("stBatt").textContent =
      s.battery_pct >= 0 ? (s.charging ? "+" : "") + s.battery_pct + "%" : "N/A";
    document.getElementById("stTimer").textContent = fmtTimer(s.session_remaining);
    document.getElementById("stClock").textContent = s.console_time || "--";
    document.getElementById("stTheme").textContent = (s.theme || "--").toUpperCase();
  } catch (e) {
    document.getElementById("connPill").textContent = "OFFLINE";
  }
}

async function syncTime() {
  const d = new Date();
  const tz = Intl.DateTimeFormat().resolvedOptions().timeZone || "";
  try {
    const r = await api("/api/sync-time", "POST", {
      unix_sec: Math.floor(d.getTime() / 1000),
      tz_offset_min: d.getTimezoneOffset(),
      timezone: tz
    });
    toast("Clock synced: " + (r.console_time || "OK"));
    await loadSettings();
    refreshStatus();
  } catch (e) { toast("Sync failed: " + e.message, true); }
}

async function pingConsole() {
  try {
    await api("/api/ping", "POST", {});
    toast("Ping sent — listen for chime on GAYMBOIII!");
  } catch (e) { toast("Ping failed: " + e.message, true); }
}

async function addSession(mins) {
  try {
    const r = await api("/api/session", "POST", { add_minutes: mins });
    toast("Added +" + mins + " min (" + fmtTimer(r.session_remaining) + " left)");
    await loadSettings();
    refreshStatus();
  } catch (e) { toast("Timer update failed: " + e.message, true); }
}

async function clearSession() {
  try {
    await api("/api/session", "POST", { clear: true });
    toast("Session timer cleared");
    await loadSettings();
    refreshStatus();
  } catch (e) { toast("Clear failed: " + e.message, true); }
}

async function disconnect() {
  try {
    await api("/api/disconnect", "POST", {});
    document.getElementById("connPill").textContent = "DISCONNECTED";
    toast("Wi-Fi turned off. You can close this window.");
  } catch (e) { toast("Disconnect sent."); }
}

loadSettings().then(refreshStatus);
setInterval(refreshStatus, 2500);
</script>
</body>
</html>
`
