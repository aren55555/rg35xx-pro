package parentconn

import (
	"compress/gzip"
	"context"
	"encoding/binary"
	"encoding/json"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/types/descriptorpb"

	"github.com/aren55555/rg35xx-pro/internal/cartridge"
	"github.com/aren55555/rg35xx-pro/internal/settings"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
	"github.com/aren55555/rg35xx-pro/internal/settingspb/settingspbconnect"
)

func buildTestDNSQuery(txID uint16, name string, qtype uint16) []byte {
	buf := make([]byte, 0, 64)
	buf = binary.BigEndian.AppendUint16(buf, txID)
	buf = binary.BigEndian.AppendUint16(buf, 0x0100) // RD=1
	buf = binary.BigEndian.AppendUint16(buf, 1)      // QDCOUNT=1
	buf = binary.BigEndian.AppendUint16(buf, 0)
	buf = binary.BigEndian.AppendUint16(buf, 0)
	buf = binary.BigEndian.AppendUint16(buf, 0)
	for lbl := range strings.SplitSeq(name, ".") {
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

	qAAAA := buildTestDNSQuery(0x5678, "captive.apple.com", 28)
	resp, _, ok = buildDNSResponse(qAAAA, target)
	if !ok {
		t.Fatal("buildDNSResponse returned ok=false for valid AAAA query")
	}
	if anCount := binary.BigEndian.Uint16(resp[6:8]); anCount != 0 {
		t.Fatalf("AAAA ANCOUNT = %d, want 0", anCount)
	}

	if _, _, ok := buildDNSResponse([]byte{1, 2, 3}, target); ok {
		t.Fatal("expected truncated packet to return ok=false")
	}
}

func authTokenInterceptor(tok string) connect.UnaryInterceptorFunc {
	return func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			if tok != "" {
				req.Header().Set("X-Parent-Token", tok)
			}
			return next(ctx, req)
		}
	}
}

func TestParentPortalConnectRPCFlow(t *testing.T) {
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

	ts := httptest.NewServer(s.newHTTPHandler())
	defer ts.Close()

	// 1. Captive portal probe redirects cleanly to /p/<token>.
	noRedir := &http.Client{CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	resp, err := noRedir.Get(ts.URL + "/hotspot-detect.html")
	if err != nil {
		t.Fatal(err)
	}
	_ = resp.Body.Close()
	wantLoc := "http://10.42.0.1/p/" + s.Token()
	if resp.StatusCode != http.StatusFound || resp.Header.Get("Location") != wantLoc {
		t.Fatalf("captive redirect status=%d loc=%q, want 302 %q", resp.StatusCode, resp.Header.Get("Location"), wantLoc)
	}

	// 2. RFC 8910 /capport returns application/captive+json.
	resp, err = ts.Client().Get(ts.URL + "/capport")
	if err != nil {
		t.Fatal(err)
	}
	var capBody map[string]any
	if err := json.NewDecoder(resp.Body).Decode(&capBody); err != nil {
		t.Fatal(err)
	}
	_ = resp.Body.Close()
	if capBody["captive"] != true || capBody["user-portal-url"] != wantLoc {
		t.Fatalf("unexpected capport body: %#v", capBody)
	}

	// 3. Loading /p/<token> activates the Parent Portal and references Connect RPC.
	resp, err = ts.Client().Get(ts.URL + "/p/" + s.Token())
	if err != nil {
		t.Fatal(err)
	}
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("portal status = %d, want 200", resp.StatusCode)
	}

	// 4. Unauthorized Connect RPC call is rejected with CodePermissionDenied.
	badClient := settingspbconnect.NewParentServiceClient(ts.Client(), ts.URL, connect.WithInterceptors(authTokenInterceptor("wrong")))
	if _, err := badClient.GetStatus(context.Background(), connect.NewRequest(&settingspb.GetStatusRequest{})); connect.CodeOf(err) != connect.CodePermissionDenied {
		t.Fatalf("expected CodePermissionDenied for bad token, got %v", err)
	}

	// 5. Typed Connect RPC client (Connect JSON mode) exercises Ping, SetTheme, SyncClock, AdjustSession, GetStatus.
	client := settingspbconnect.NewParentServiceClient(
		ts.Client(),
		ts.URL,
		connect.WithProtoJSON(),
		connect.WithInterceptors(authTokenInterceptor(s.Token())),
	)
	ctx := context.Background()

	if _, err := client.Ping(ctx, connect.NewRequest(&settingspb.PingRequest{})); err != nil || pings.Load() < 1 {
		t.Fatalf("Ping RPC failed: err=%v pings=%d", err, pings.Load())
	}

	if _, err := client.SetTheme(ctx, connect.NewRequest(&settingspb.SetThemeRequest{
		Theme: settingspb.ColorTheme_COLOR_THEME_TEAL,
	})); err != nil {
		t.Fatalf("SetTheme RPC failed: %v", err)
	}
	if gotTheme, _ := curTheme.Load().(string); gotTheme != "teal" {
		t.Fatalf("theme = %q, want teal", gotTheme)
	}

	clockRes, err := client.SyncClock(ctx, connect.NewRequest(&settingspb.SyncClockRequest{
		UnixSec:         1797800000,
		TzOffsetMinutes: 480,
		Timezone:        "America/Los_Angeles",
	}))
	if err != nil || !clockRes.Msg.Ok || syncedUnix.Load() != 1797800000 {
		t.Fatalf("SyncClock RPC failed: err=%v resp=%+v unix=%d", err, clockRes, syncedUnix.Load())
	}

	sessRes, err := client.AdjustSession(ctx, connect.NewRequest(&settingspb.AdjustSessionRequest{AddMinutes: 15}))
	if err != nil || sessRes.Msg.SessionRemainingSec < 890 || sessSecs.Load() < 890 {
		t.Fatalf("AdjustSession RPC failed: err=%v resp=%+v secs=%d", err, sessRes, sessSecs.Load())
	}

	stRes, err := client.GetStatus(ctx, connect.NewRequest(&settingspb.GetStatusRequest{}))
	if err != nil || stRes.Msg.BatteryPct != 88 || !stRes.Msg.Charging || stRes.Msg.LastEvent != "+15 MIN ADDED" {
		t.Fatalf("GetStatus RPC failed: err=%v msg=%+v", err, stRes)
	}
}

func TestSettingsAndDescriptorConnectBinaryProtobuf(t *testing.T) {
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

	ts := httptest.NewServer(s.newHTTPHandler())
	defer ts.Close()

	// Default Connect client uses binary protobuf (application/proto)!
	client := settingspbconnect.NewParentServiceClient(
		ts.Client(),
		ts.URL,
		connect.WithInterceptors(authTokenInterceptor(s.Token())),
	)
	ctx := context.Background()

	getRes, err := client.GetSettings(ctx, connect.NewRequest(&settingspb.GetSettingsRequest{}))
	if err != nil {
		t.Fatalf("GetSettings: %v", err)
	}
	ds := getRes.Msg.Settings
	if len(ds.Titles) != 2 {
		t.Fatalf("expected 2 titles, got %d", len(ds.Titles))
	}

	ds.Display.Theme = settingspb.ColorTheme_COLOR_THEME_RUBY
	ds.Display.BrightnessPct = 70
	ds.Audio.VolumePct = 40
	ds.PlayTime.DailyLimitWeekdayMinutes = 45
	ds.PlayTime.Bedtime.Enabled = true
	ds.Network.Mode = settingspb.NetworkMode_NETWORK_MODE_LAN_COOP
	ds.Network.HomeWifi.Ssid = "MyHomeNet"
	ds.Network.HomeWifi.Psk = "secret-pass"
	ds.Titles[1].ExemptFromDailyLimit = true

	updRes, err := client.UpdateSettings(ctx, connect.NewRequest(&settingspb.UpdateSettingsRequest{Settings: ds}))
	if err != nil {
		t.Fatalf("UpdateSettings: %v", err)
	}
	got := updRes.Msg.Settings
	if got.Display.Theme != settingspb.ColorTheme_COLOR_THEME_RUBY ||
		got.PlayTime.DailyLimitWeekdayMinutes != 45 ||
		!got.Titles[1].ExemptFromDailyLimit ||
		got.Network.HomeWifi.Psk != "" ||
		!got.Network.HomeWifi.HasPsk {
		t.Fatalf("unexpected UpdateSettings response: %+v", got)
	}
	if appliedRev.Load() != got.Revision {
		t.Fatalf("OnSettingsApplied rev = %d, want %d", appliedRev.Load(), got.Revision)
	}

	// Export .pb download + re-import via ImportSettingsBinary RPC!
	resp, err := ts.Client().Get(ts.URL + "/api/v1/settings.pb?t=" + s.Token())
	if err != nil || resp.StatusCode != http.StatusOK {
		t.Fatalf("settings.pb download failed: err=%v status=%d", err, resp.StatusCode)
	}
	var pbBuf []byte
	if raw, err := settings.MarshalBinary(got); err == nil {
		pbBuf = raw
	}
	_ = resp.Body.Close()

	impRes, err := client.ImportSettingsBinary(ctx, connect.NewRequest(&settingspb.ImportSettingsBinaryRequest{SettingsPb: pbBuf}))
	if err != nil || impRes.Msg.Settings.Revision != got.Revision+1 {
		t.Fatalf("ImportSettingsBinary failed: err=%v resp=%+v", err, impRes)
	}

	// GET /api/v1/descriptor.pb returns FileDescriptorSet containing settings, cartridge, and parent protos.
	resp, err = ts.Client().Get(ts.URL + "/api/v1/descriptor.pb?t=" + s.Token())
	if err != nil || resp.StatusCode != http.StatusOK {
		t.Fatalf("descriptor.pb failed: err=%v status=%d", err, resp.StatusCode)
	}
	var rawFDS []byte
	rawFDS = make([]byte, 0, 8192)
	buf := make([]byte, 4096)
	for {
		n, rerr := resp.Body.Read(buf)
		if n > 0 {
			rawFDS = append(rawFDS, buf[:n]...)
		}
		if rerr != nil {
			break
		}
	}
	_ = resp.Body.Close()
	fds := &descriptorpb.FileDescriptorSet{}
	if err := proto.Unmarshal(rawFDS, fds); err != nil {
		t.Fatalf("unmarshal FileDescriptorSet: %v", err)
	}
	if len(fds.File) != 3 {
		t.Fatalf("expected 3 proto files in descriptor set, got %d", len(fds.File))
	}
}

func TestCartridgeConnectRPCUploadKeyringAndUninstall(t *testing.T) {
	pub, priv, err := cartridge.GenerateKeypair()
	if err != nil {
		t.Fatal(err)
	}
	srcDir := t.TempDir()
	entryFile := filepath.Join(srcDir, "elm.js")
	coverFile := filepath.Join(srcDir, "cover.png")
	_ = os.WriteFile(entryFile, []byte("console.log('hi');"), 0o644)
	_ = os.WriteFile(coverFile, []byte("\x89PNG\r\n\x1a\ncoverdata"), 0o644)

	arcPath := filepath.Join(t.TempDir(), "math-blaster-1.0.0.gbcart.tar.gz")
	if _, _, err := cartridge.Pack(cartridge.PackOptions{
		Spec: cartridge.Spec{
			ID:          "math-blaster",
			Title:       "Math Blaster",
			Version:     "1.0.0",
			VersionCode: 1,
			Summary:     "Arcade math drills",
			Category:    "educational",
			ESRBRating:  "E",
			Runtime:     "elm-canvas-v1",
			Entrypoint:  "elm.js",
			Cover:       "cover.png",
			PolicyDefaults: cartridge.PolicyDefaultsSpec{
				ExemptFromDailyLimit: true,
				EarnBonusRatioPct:    50,
			},
		},
		Files: []cartridge.PayloadFile{
			{RelPath: "elm.js", DiskPath: entryFile},
			{RelPath: "cover.png", DiskPath: coverFile},
		},
		PublisherID: "friend-studio",
		PrivateKey:  priv,
	}, arcPath); err != nil {
		t.Fatalf("Pack: %v", err)
	}
	arcBytes, err := os.ReadFile(arcPath)
	if err != nil {
		t.Fatal(err)
	}

	dataDir := filepath.Join(t.TempDir(), "gaymboiii")
	cartStore := cartridge.OpenStore(dataDir)
	settingsStore := settings.NewStoreForDataDir(dataDir)

	var changes atomic.Int32
	s := NewSession(Hooks{
		Settings:            settingsStore,
		Cartridges:          cartStore,
		OnCartridgesChanged: func() { changes.Add(1) },
	})
	s.mu.Lock()
	s.state = StateWaitingPhone
	s.portalURL = "http://10.42.0.1/p/" + s.token
	s.mu.Unlock()
	defer s.Stop()

	ts := httptest.NewServer(s.newHTTPHandler())
	defer ts.Close()

	client := settingspbconnect.NewParentServiceClient(
		ts.Client(),
		ts.URL,
		connect.WithInterceptors(authTokenInterceptor(s.Token())),
	)
	ctx := context.Background()

	// 1. Before adding friend-studio to the keyring, InstallCartridge returns CodePermissionDenied.
	if _, err := client.InstallCartridge(ctx, connect.NewRequest(&settingspb.InstallCartridgeRequest{
		ArchiveGz: arcBytes,
		Filename:  "math-blaster-1.0.0.gbcart.tar.gz",
	})); connect.CodeOf(err) != connect.CodePermissionDenied {
		t.Fatalf("expected CodePermissionDenied for untrusted publisher, got %v", err)
	}

	// 2. Add friend-studio via UpdateSettings Connect RPC.
	cur, err := client.GetSettings(ctx, connect.NewRequest(&settingspb.GetSettingsRequest{}))
	if err != nil {
		t.Fatal(err)
	}
	cur.Msg.Settings.Network.UpdatePolicy.Publishers = append(cur.Msg.Settings.Network.UpdatePolicy.Publishers, &settingspb.TrustedPublisher{
		Id:               "friend-studio",
		Name:             "Friend Studio",
		Ed25519PubkeyHex: cartridge.PublicKeyHex(pub),
		Enabled:          true,
	})
	if _, err := client.UpdateSettings(ctx, connect.NewRequest(&settingspb.UpdateSettingsRequest{Settings: cur.Msg.Settings})); err != nil {
		t.Fatalf("UpdateSettings add publisher: %v", err)
	}

	// 3. InstallCartridge over Connect binary protobuf now succeeds, seeds TitlePolicy defaults, and triggers hot-reload!
	instRes, err := client.InstallCartridge(ctx, connect.NewRequest(&settingspb.InstallCartridgeRequest{
		ArchiveGz: arcBytes,
		Filename:  "math-blaster-1.0.0.gbcart.tar.gz",
	}))
	if err != nil {
		t.Fatalf("InstallCartridge: %v", err)
	}
	if instRes.Msg.VerifiedPublisherName != "Friend Studio" || instRes.Msg.Cartridge.Manifest.Id != "math-blaster" {
		t.Fatalf("unexpected InstallCartridge response: %+v", instRes.Msg)
	}
	if changes.Load() != 1 {
		t.Fatalf("OnCartridgesChanged = %d, want 1", changes.Load())
	}
	ds := settingsStore.Snapshot()
	if len(ds.Titles) != 1 || !ds.Titles[0].ExemptFromDailyLimit || ds.Titles[0].EarnBonusRatioPct != 50 {
		t.Fatalf("expected seeded TitlePolicy defaults, got %+v", ds.Titles)
	}

	// 4. ListCartridges RPC returns the installed cartridge, and cover.png serves cleanly.
	listRes, err := client.ListCartridges(ctx, connect.NewRequest(&settingspb.ListCartridgesRequest{}))
	if err != nil || len(listRes.Msg.Cartridges) != 1 {
		t.Fatalf("ListCartridges failed: err=%v resp=%+v", err, listRes)
	}
	covResp, err := ts.Client().Get(ts.URL + listRes.Msg.Cartridges[0].CoverUrl)
	if err != nil || covResp.StatusCode != http.StatusOK || covResp.Header.Get("Content-Type") != "image/png" {
		t.Fatalf("cover.png fetch failed: err=%v status=%d", err, covResp.StatusCode)
	}
	_ = covResp.Body.Close()

	// 5. UninstallCartridge RPC removes it and triggers hot-reload.
	uninstRes, err := client.UninstallCartridge(ctx, connect.NewRequest(&settingspb.UninstallCartridgeRequest{
		Id:          "math-blaster",
		DeleteSaves: false,
	}))
	if err != nil || uninstRes.Msg.Id != "math-blaster" || uninstRes.Msg.DeletedSaves || changes.Load() != 2 {
		t.Fatalf("UninstallCartridge failed: err=%v resp=%+v changes=%d", err, uninstRes, changes.Load())
	}

	// 6. Remote catalog discovery + one-tap InstallRemoteCartridge over Connect RPC!
	hostDir := t.TempDir()
	hostedArc := filepath.Join(hostDir, "math-blaster-1.0.0.gbcart.tar.gz")
	if err := os.WriteFile(hostedArc, arcBytes, 0o644); err != nil {
		t.Fatal(err)
	}
	if _, err := cartridge.BuildCatalog(cartridge.CatalogOptions{
		ArchivePaths:  []string{hostedArc},
		PublisherID:   "friend-studio",
		PublisherName: "Friend Studio",
		PrivateKey:    priv,
		OutDir:        hostDir,
	}); err != nil {
		t.Fatalf("BuildCatalog: %v", err)
	}
	catSrv := httptest.NewServer(http.FileServer(http.Dir(hostDir)))
	defer catSrv.Close()

	discRes, err := client.DiscoverCartridges(ctx, connect.NewRequest(&settingspb.DiscoverCartridgesRequest{
		CatalogUrl: catSrv.URL,
	}))
	if err != nil || len(discRes.Msg.Errors) != 0 || len(discRes.Msg.Cartridges) != 1 {
		t.Fatalf("DiscoverCartridges failed: err=%v resp=%+v", err, discRes)
	}
	if discRes.Msg.Cartridges[0].Status != settingspb.RemoteCartridgeStatus_REMOTE_CARTRIDGE_STATUS_AVAILABLE {
		t.Fatalf("expected AVAILABLE status, got %v", discRes.Msg.Cartridges[0].Status)
	}

	remInst, err := client.InstallRemoteCartridge(ctx, connect.NewRequest(&settingspb.InstallRemoteCartridgeRequest{
		CatalogUrl:  catSrv.URL,
		CartridgeId: "math-blaster",
	}))
	if err != nil || remInst.Msg.VerifiedPublisherName != "Friend Studio" || changes.Load() != 3 {
		t.Fatalf("InstallRemoteCartridge failed: err=%v resp=%+v changes=%d", err, remInst, changes.Load())
	}
}

func authAndUnlockInterceptor(tok string, unlockTok *atomic.Value) connect.UnaryInterceptorFunc {
	return func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			if tok != "" {
				req.Header().Set("X-Parent-Token", tok)
			}
			if unlockTok != nil {
				if u, _ := unlockTok.Load().(string); u != "" {
					req.Header().Set("X-Parent-Unlock", u)
				}
			}
			return next(ctx, req)
		}
	}
}

func TestParentPasscodeLockUnlockAndBackoff(t *testing.T) {
	store := settings.Open(filepath.Join(t.TempDir(), "settings.pb"))
	s := NewSession(Hooks{Settings: store})
	s.mu.Lock()
	s.state = StateWaitingPhone
	s.portalURL = "http://10.42.0.1/p/" + s.token
	s.mu.Unlock()
	defer s.Stop()

	ts := httptest.NewServer(s.newHTTPHandler())
	defer ts.Close()

	var unlockA atomic.Value
	unlockA.Store("")
	clientA := settingspbconnect.NewParentServiceClient(
		ts.Client(),
		ts.URL,
		connect.WithInterceptors(authAndUnlockInterceptor(s.Token(), &unlockA)),
	)
	clientB := settingspbconnect.NewParentServiceClient(
		ts.Client(),
		ts.URL,
		connect.WithInterceptors(authTokenInterceptor(s.Token())),
	)
	ctx := context.Background()

	// 1. Initially unlocked with no passcode configured.
	stRes, err := clientA.GetAuthStatus(ctx, connect.NewRequest(&settingspb.GetAuthStatusRequest{}))
	if err != nil || stRes.Msg.PasscodeConfigured || !stRes.Msg.Unlocked {
		t.Fatalf("initial GetAuthStatus unexpected: err=%v msg=%+v", err, stRes)
	}

	// 2. Short passcode is rejected.
	if _, err := clientA.SetParentPasscode(ctx, connect.NewRequest(&settingspb.SetParentPasscodeRequest{
		NewPasscode: "123",
	})); connect.CodeOf(err) != connect.CodeInvalidArgument {
		t.Fatalf("expected CodeInvalidArgument for short passcode, got %v", err)
	}

	// 3. First-time SetParentPasscode enables lock, persists salted hash, and returns an unlock token for client A.
	setRes, err := clientA.SetParentPasscode(ctx, connect.NewRequest(&settingspb.SetParentPasscodeRequest{
		NewPasscode: "parent-4242",
	}))
	if err != nil || !setRes.Msg.PasscodeConfigured || setRes.Msg.UnlockToken == "" {
		t.Fatalf("SetParentPasscode failed: err=%v msg=%+v", err, setRes)
	}
	unlockA.Store(setRes.Msg.UnlockToken)

	// Redacted settings never expose PinHash, while PinEnabled is true.
	gsRes, err := clientA.GetSettings(ctx, connect.NewRequest(&settingspb.GetSettingsRequest{}))
	if err != nil || !gsRes.Msg.Settings.ParentSecurity.PinEnabled || gsRes.Msg.Settings.ParentSecurity.PinHash != "" {
		t.Fatalf("GetSettings after passcode set unexpected: err=%v sec=%+v", err, gsRes.Msg.Settings.ParentSecurity)
	}

	// 4. Another client (client B) without X-Parent-Unlock is blocked from RPCs & /api/v1/settings.pb,
	// while GetAuthStatus reports locked!
	stB, err := clientB.GetAuthStatus(ctx, connect.NewRequest(&settingspb.GetAuthStatusRequest{}))
	if err != nil || !stB.Msg.PasscodeConfigured || stB.Msg.Unlocked {
		t.Fatalf("clientB GetAuthStatus expected locked, got err=%v msg=%+v", err, stB)
	}
	if _, err := clientB.GetSettings(ctx, connect.NewRequest(&settingspb.GetSettingsRequest{})); connect.CodeOf(err) != connect.CodeUnauthenticated {
		t.Fatalf("clientB GetSettings expected CodeUnauthenticated, got %v", err)
	}
	if _, err := clientB.Ping(ctx, connect.NewRequest(&settingspb.PingRequest{})); connect.CodeOf(err) != connect.CodeUnauthenticated {
		t.Fatalf("clientB Ping expected CodeUnauthenticated, got %v", err)
	}
	pbResp, err := ts.Client().Get(ts.URL + "/api/v1/settings.pb?t=" + s.Token())
	if err != nil || pbResp.StatusCode != http.StatusUnauthorized {
		t.Fatalf("locked settings.pb expected 401, got err=%v status=%d", err, pbResp.StatusCode)
	}
	_ = pbResp.Body.Close()

	// Client A (with unlock token) can still download settings.pb.
	pbRespA, err := ts.Client().Get(ts.URL + "/api/v1/settings.pb?t=" + s.Token() + "&u=" + setRes.Msg.UnlockToken)
	if err != nil || pbRespA.StatusCode != http.StatusOK {
		t.Fatalf("unlocked settings.pb expected 200, got err=%v status=%d", err, pbRespA.StatusCode)
	}
	_ = pbRespA.Body.Close()

	// 5. Wrong passcodes trigger exponential lockout on the 5th attempt.
	for i := 1; i <= 4; i++ {
		if _, err := clientB.UnlockParent(ctx, connect.NewRequest(&settingspb.UnlockParentRequest{
			Passcode: "wrong-pass",
		})); connect.CodeOf(err) != connect.CodeUnauthenticated {
			t.Fatalf("attempt %d expected CodeUnauthenticated, got %v", i, err)
		}
	}
	if _, err := clientB.UnlockParent(ctx, connect.NewRequest(&settingspb.UnlockParentRequest{
		Passcode: "wrong-pass",
	})); connect.CodeOf(err) != connect.CodeResourceExhausted {
		t.Fatalf("5th failed attempt expected CodeResourceExhausted lockout, got %v", err)
	}
	stLocked, err := clientB.GetAuthStatus(ctx, connect.NewRequest(&settingspb.GetAuthStatusRequest{}))
	if err != nil || stLocked.Msg.LockoutRemainingSec == 0 || stLocked.Msg.FailedAttempts != 5 {
		t.Fatalf("expected lockout status after 5 fails, got err=%v msg=%+v", err, stLocked)
	}
	// Even the right passcode is blocked while lockout is active.
	if _, err := clientB.UnlockParent(ctx, connect.NewRequest(&settingspb.UnlockParentRequest{
		Passcode: "parent-4242",
	})); connect.CodeOf(err) != connect.CodeResourceExhausted {
		t.Fatalf("expected CodeResourceExhausted during active lockout, got %v", err)
	}

	// Fast-forward lockout expiry in test and verify correct passcode unlocks client B.
	s.mu.Lock()
	s.lockoutUntil = time.Now().Add(-time.Second)
	s.mu.Unlock()

	unRes, err := clientB.UnlockParent(ctx, connect.NewRequest(&settingspb.UnlockParentRequest{
		Passcode: "parent-4242",
	}))
	if err != nil || !unRes.Msg.Unlocked || unRes.Msg.UnlockToken == "" {
		t.Fatalf("UnlockParent with valid passcode failed: err=%v msg=%+v", err, unRes)
	}
	var unlockB atomic.Value
	unlockB.Store(unRes.Msg.UnlockToken)
	clientBUnlocked := settingspbconnect.NewParentServiceClient(
		ts.Client(),
		ts.URL,
		connect.WithInterceptors(authAndUnlockInterceptor(s.Token(), &unlockB)),
	)
	if _, err := clientBUnlocked.Ping(ctx, connect.NewRequest(&settingspb.PingRequest{})); err != nil {
		t.Fatalf("unlocked clientB Ping failed: %v", err)
	}

	// 6. Disabling passcode requires valid current passcode.
	if _, err := clientBUnlocked.SetParentPasscode(ctx, connect.NewRequest(&settingspb.SetParentPasscodeRequest{
		CurrentPasscode: "wrong",
		Disable:         true,
	})); connect.CodeOf(err) != connect.CodeUnauthenticated {
		t.Fatalf("disable with wrong current passcode expected CodeUnauthenticated, got %v", err)
	}
	disRes, err := clientBUnlocked.SetParentPasscode(ctx, connect.NewRequest(&settingspb.SetParentPasscodeRequest{
		CurrentPasscode: "parent-4242",
		Disable:         true,
	}))
	if err != nil || disRes.Msg.PasscodeConfigured {
		t.Fatalf("disable passcode failed: err=%v msg=%+v", err, disRes)
	}
	// Now even un-tokened client B can call Ping again.
	if _, err := clientB.Ping(ctx, connect.NewRequest(&settingspb.PingRequest{})); err != nil {
		t.Fatalf("Ping after passcode disabled failed: %v", err)
	}
}

func TestPortalHTMLGzip(t *testing.T) {
	store := settings.NewStoreForDataDir(t.TempDir())
	s := NewSession(Hooks{Settings: store})
	defer s.Stop()

	req := httptest.NewRequest(http.MethodGet, "/p/"+s.Token(), http.NoBody)
	req.Header.Set("Accept-Encoding", "gzip, deflate")
	rec := httptest.NewRecorder()
	s.newHTTPHandler().ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", rec.Code)
	}
	if got := rec.Header().Get("Content-Encoding"); got != "gzip" {
		t.Fatalf("Content-Encoding = %q, want gzip", got)
	}
	gz, err := gzip.NewReader(rec.Body)
	if err != nil {
		t.Fatalf("gzip.NewReader: %v", err)
	}
	defer func() { _ = gz.Close() }()
	body, err := io.ReadAll(gz)
	if err != nil {
		t.Fatalf("read gzipped body: %v", err)
	}
	htmlStr := string(body)
	if !strings.Contains(htmlStr, "GAYMBOIII Console Setup") || !strings.Contains(htmlStr, s.Token()) {
		t.Fatalf("unexpected decoded portal HTML (len=%d)", len(body))
	}
}
