package parentconn

import (
	"bytes"
	"encoding/binary"
	"encoding/json"
	"net"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/types/descriptorpb"

	"github.com/aren55555/rg35xx-pro/internal/settings"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

func buildTestDNSQuery(txID uint16, name string, qtype uint16) []byte {
	buf := make([]byte, 0, 64)
	buf = binary.BigEndian.AppendUint16(buf, txID)
	buf = binary.BigEndian.AppendUint16(buf, 0x0100) // RD=1
	buf = binary.BigEndian.AppendUint16(buf, 1)      // QDCOUNT=1
	buf = binary.BigEndian.AppendUint16(buf, 0)
	buf = binary.BigEndian.AppendUint16(buf, 0)
	buf = binary.BigEndian.AppendUint16(buf, 0)
	for _, lbl := range strings.Split(name, ".") {
		buf = append(buf, byte(len(lbl)))
		buf = append(buf, lbl...)
	}
	buf = append(buf, 0)
	buf = binary.BigEndian.AppendUint16(buf, qtype)
	buf = binary.BigEndian.AppendUint16(buf, 1) // IN
	return buf
}

func TestWildcardDNSResponseBuilder(t *testing.T) {
	target := [4]byte{10, 42, 0, 1}

	// A query for captive.apple.com -> must return 10.42.0.1.
	qA := buildTestDNSQuery(0x1234, "captive.apple.com", 1)
	resp, qname, ok := buildDNSResponse(qA, target)
	if !ok {
		t.Fatal("buildDNSResponse returned ok=false for valid A query")
	}
	if qname != "captive.apple.com" {
		t.Fatalf("qname = %q, want captive.apple.com", qname)
	}
	if gotID := binary.BigEndian.Uint16(resp[0:2]); gotID != 0x1234 {
		t.Fatalf("txID = 0x%04X, want 0x1234", gotID)
	}
	if anCount := binary.BigEndian.Uint16(resp[6:8]); anCount != 1 {
		t.Fatalf("ANCOUNT = %d, want 1", anCount)
	}
	n := len(resp)
	gotIP := net.IPv4(resp[n-4], resp[n-3], resp[n-2], resp[n-1])
	if gotIP.String() != "10.42.0.1" {
		t.Fatalf("resolved IP = %s, want 10.42.0.1", gotIP)
	}

	// AAAA query -> NOERROR with ANCOUNT=0 (never stall IPv6 phones).
	qAAAA := buildTestDNSQuery(0x5678, "captive.apple.com", 28)
	resp, _, ok = buildDNSResponse(qAAAA, target)
	if !ok {
		t.Fatal("buildDNSResponse returned ok=false for valid AAAA query")
	}
	if anCount := binary.BigEndian.Uint16(resp[6:8]); anCount != 0 {
		t.Fatalf("AAAA ANCOUNT = %d, want 0", anCount)
	}

	// Truncated packet is ignored cleanly.
	if _, _, ok := buildDNSResponse([]byte{1, 2, 3}, target); ok {
		t.Fatal("expected truncated packet to return ok=false")
	}
}

func TestParentPortalHTTPFlow(t *testing.T) {
	var (
		pings      atomic.Int32
		curTheme   atomic.Value
		syncedUnix atomic.Int64
		sessSecs   atomic.Int64
	)
	curTheme.Store("purple")

	s := NewSession(Hooks{
		Battery: func() (int, bool) { return 88, true },
		Theme: func() string {
			v, _ := curTheme.Load().(string)
			return v
		},
		SetTheme: func(id string) { curTheme.Store(id) },
		OnPing:   func() { pings.Add(1) },
		OnClockSync: func(u int64, _ string) error {
			syncedUnix.Store(u)
			return nil
		},
		OnSessionUpdate: func(rem time.Duration) {
			sessSecs.Store(int64(rem.Seconds()))
		},
	})
	s.mu.Lock()
	s.state = StateWaitingPhone
	s.portalURL = "http://10.42.0.1/p/" + s.token
	s.mu.Unlock()
	defer s.Stop()

	handler := s.newHTTPHandler()
	doReq := func(method, target string, body any) *httptest.ResponseRecorder {
		var rdr *bytes.Reader
		if body != nil {
			b, _ := json.Marshal(body)
			rdr = bytes.NewReader(b)
		} else {
			rdr = bytes.NewReader(nil)
		}
		req := httptest.NewRequest(method, target, rdr)
		req.RemoteAddr = "10.42.0.21:54321"
		if body != nil {
			req.Header.Set("Content-Type", "application/json")
		}
		rec := httptest.NewRecorder()
		handler.ServeHTTP(rec, req)
		return rec
	}

	// 1. Apple/Android captive portal probe redirects cleanly to /p/<token>.
	rec := doReq(http.MethodGet, "http://captive.apple.com/hotspot-detect.html", nil)
	if rec.Code != http.StatusFound {
		t.Fatalf("captive probe status = %d, want 302", rec.Code)
	}
	wantLoc := "http://10.42.0.1/p/" + s.Token()
	if gotLoc := rec.Header().Get("Location"); gotLoc != wantLoc {
		t.Fatalf("Location = %q, want %q", gotLoc, wantLoc)
	}
	if snap := s.Snapshot(); snap.State != StatePhoneJoined || snap.ClientIP != "10.42.0.21" {
		t.Fatalf("snapshot after captive probe = %+v, want StatePhoneJoined & 10.42.0.21", snap)
	}

	// 2. RFC 8910 /capport returns application/captive+json.
	rec = doReq(http.MethodGet, "http://10.42.0.1/capport", nil)
	var capBody map[string]any
	if err := json.Unmarshal(rec.Body.Bytes(), &capBody); err != nil {
		t.Fatal(err)
	}
	if capBody["captive"] != true || capBody["user-portal-url"] != wantLoc {
		t.Fatalf("unexpected capport body: %#v", capBody)
	}

	// 3. Loading /p/<token> activates the Parent Portal.
	rec = doReq(http.MethodGet, wantLoc, nil)
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), "GAYMBOIII OS") {
		t.Fatalf("portal status=%d bodyLen=%d", rec.Code, rec.Body.Len())
	}
	if snap := s.Snapshot(); snap.State != StatePortalActive {
		t.Fatalf("state after portal load = %v, want StatePortalActive", snap.State)
	}

	// 4. Unauthorized API call is rejected with 403.
	rec = doReq(http.MethodGet, "http://10.42.0.1/api/status?t=wrong", nil)
	if rec.Code != http.StatusForbidden {
		t.Fatalf("bad token status = %d, want 403", rec.Code)
	}

	// 5. Ping, Theme switch, Clock Sync, and Session Timer all work end-to-end.
	rec = doReq(http.MethodPost, "http://10.42.0.1/api/ping?t="+s.Token(), map[string]any{})
	if rec.Code != http.StatusOK || pings.Load() < 1 {
		t.Fatalf("ping failed: status=%d pings=%d", rec.Code, pings.Load())
	}

	rec = doReq(http.MethodPost, "http://10.42.0.1/api/theme?t="+s.Token(), map[string]any{"theme": "teal"})
	gotTheme, _ := curTheme.Load().(string)
	if rec.Code != http.StatusOK || gotTheme != "teal" {
		t.Fatalf("theme switch failed: status=%d theme=%v", rec.Code, gotTheme)
	}

	rec = doReq(http.MethodPost, "http://10.42.0.1/api/sync-time?t="+s.Token(), map[string]any{
		"unix_sec":      int64(1797800000),
		"tz_offset_min": 480,
		"timezone":      "America/Los_Angeles",
	})
	if rec.Code != http.StatusOK || syncedUnix.Load() != 1797800000 {
		t.Fatalf("clock sync failed: status=%d unix=%d", rec.Code, syncedUnix.Load())
	}

	rec = doReq(http.MethodPost, "http://10.42.0.1/api/session?t="+s.Token(), map[string]any{"add_minutes": 15})
	if rec.Code != http.StatusOK || sessSecs.Load() < 890 {
		t.Fatalf("session add failed: status=%d secs=%d", rec.Code, sessSecs.Load())
	}
	if snap := s.Snapshot(); snap.LastEvent != "+15 MIN ADDED" || !snap.ClockSynced {
		t.Fatalf("unexpected snapshot after actions: %+v", snap)
	}
}

func TestSettingsV1ProtobufAndProtoJSONEndpoints(t *testing.T) {
	store := settings.Open("")
	store.SyncTitles([]settings.TitleSummary{
		{ID: "mount-diablo", Title: "Mt. Diablo"},
		{ID: "times-table", Title: "Times Table"},
	})

	var appliedRev atomic.Uint64
	s := NewSession(Hooks{
		Settings: store,
		OnSettingsApplied: func(ds *settingspb.DeviceSettings) {
			appliedRev.Store(ds.Revision)
		},
	})
	s.mu.Lock()
	s.state = StateWaitingPhone
	s.portalURL = "http://10.42.0.1/p/" + s.token
	s.mu.Unlock()
	defer s.Stop()

	handler := s.newHTTPHandler()
	tok := s.Token()

	// 1. GET /api/v1/settings as canonical ProtoJSON.
	req := httptest.NewRequest(http.MethodGet, "http://10.42.0.1/api/v1/settings?t="+tok, nil)
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("GET protojson status = %d", rec.Code)
	}
	ds, err := settings.UnmarshalJSON(rec.Body.Bytes())
	if err != nil {
		t.Fatalf("UnmarshalJSON: %v", err)
	}
	if len(ds.Titles) != 2 {
		t.Fatalf("expected 2 titles in protojson response, got %d", len(ds.Titles))
	}

	// 2. PUT /api/v1/settings with raw binary application/x-protobuf and Accept: application/x-protobuf.
	ds.Display.Theme = settingspb.ColorTheme_COLOR_THEME_RUBY
	ds.Display.BrightnessPct = 70
	ds.Audio.VolumePct = 40
	ds.PlayTime.DailyLimitWeekdayMinutes = 45
	ds.PlayTime.Bedtime.Enabled = true
	ds.Network.Mode = settingspb.NetworkMode_NETWORK_MODE_LAN_COOP
	ds.Network.HomeWifi.Ssid = "MyHomeNet"
	ds.Network.HomeWifi.Psk = "secret-pass"
	ds.Titles[1].ExemptFromDailyLimit = true

	rawBin, err := settings.MarshalBinary(ds)
	if err != nil {
		t.Fatalf("MarshalBinary: %v", err)
	}
	req = httptest.NewRequest(http.MethodPut, "http://10.42.0.1/api/v1/settings?t="+tok, bytes.NewReader(rawBin))
	req.Header.Set("Content-Type", contentTypeProtobuf)
	req.Header.Set("Accept", contentTypeProtobuf)
	rec = httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("PUT binary protobuf status = %d: %s", rec.Code, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != contentTypeProtobuf {
		t.Fatalf("Content-Type = %q, want %q", ct, contentTypeProtobuf)
	}
	gotPB, err := settings.UnmarshalBinary(rec.Body.Bytes())
	if err != nil {
		t.Fatalf("UnmarshalBinary response: %v", err)
	}
	if gotPB.Display.Theme != settingspb.ColorTheme_COLOR_THEME_RUBY ||
		gotPB.PlayTime.DailyLimitWeekdayMinutes != 45 ||
		!gotPB.Titles[1].ExemptFromDailyLimit ||
		gotPB.Network.HomeWifi.Psk != "" ||
		!gotPB.Network.HomeWifi.HasPsk {
		t.Fatalf("unexpected binary protobuf response: %+v", gotPB)
	}
	if appliedRev.Load() != gotPB.Revision {
		t.Fatalf("OnSettingsApplied rev = %d, want %d", appliedRev.Load(), gotPB.Revision)
	}

	// 3. GET /api/v1/settings.pb downloads deterministic binary protobuf.
	req = httptest.NewRequest(http.MethodGet, "http://10.42.0.1/api/v1/settings.pb?t="+tok, nil)
	rec = httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK || !strings.Contains(rec.Header().Get("Content-Disposition"), "gaymboiii-settings.pb") {
		t.Fatalf("settings.pb download failed: status=%d cd=%q", rec.Code, rec.Header().Get("Content-Disposition"))
	}
	if _, err := settings.UnmarshalBinary(rec.Body.Bytes()); err != nil {
		t.Fatalf("downloaded .pb invalid: %v", err)
	}

	// 4. GET /api/v1/descriptor.pb returns valid FileDescriptorProto for gaymboiii.v1.
	req = httptest.NewRequest(http.MethodGet, "http://10.42.0.1/api/v1/descriptor.pb?t="+tok, nil)
	rec = httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("descriptor.pb status = %d", rec.Code)
	}
	fdp := &descriptorpb.FileDescriptorProto{}
	if err := proto.Unmarshal(rec.Body.Bytes(), fdp); err != nil {
		t.Fatalf("unmarshal FileDescriptorProto: %v", err)
	}
	if fdp.GetPackage() != "gaymboiii.v1" {
		t.Fatalf("descriptor package = %q, want gaymboiii.v1", fdp.GetPackage())
	}
}
