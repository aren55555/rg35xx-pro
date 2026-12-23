package parentconn

import (
	"compress/gzip"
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
		http.Error(w, "setup passcode required", http.StatusUnauthorized)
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
		http.Error(w, "setup passcode required", http.StatusUnauthorized)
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
		s.noteClientContact(ip, true, "SETUP OPENED")
		s.servePortalHTML(w, r)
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
	_, _ = fmt.Fprintf(w, `<!doctype html><html><head><meta http-equiv="refresh" content="0;url=%s"><title>GAYMBOIII Console Setup</title></head><body><a href="%s">Open GAYMBOIII Setup</a></body></html>`, escaped, escaped)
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

func (s *Session) servePortalHTML(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	w.Header().Add("Vary", "Accept-Encoding")
	initTheme := "COLOR_THEME_PURPLE"
	if ds := s.hooks.Settings.Snapshot(); ds != nil && ds.Display != nil && ds.Display.Theme != settingspb.ColorTheme_COLOR_THEME_UNSPECIFIED {
		initTheme = ds.Display.Theme.String()
	}
	page := strings.ReplaceAll(portalHTMLTemplate, "__TOKEN__", s.token)
	page = strings.ReplaceAll(page, "__INITIAL_THEME__", initTheme)
	if r != nil && strings.Contains(r.Header.Get("Accept-Encoding"), "gzip") {
		w.Header().Set("Content-Encoding", "gzip")
		gz := gzip.NewWriter(w)
		_, _ = gz.Write([]byte(page))
		_ = gz.Close()
		return
	}
	_, _ = w.Write([]byte(page))
}
