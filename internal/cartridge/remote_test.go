package cartridge

import (
	"bytes"
	"context"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"testing"

	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

func TestRemoteCatalogDiscoverAndInstall(t *testing.T) {
	pub, priv, err := GenerateKeypair()
	if err != nil {
		t.Fatal(err)
	}
	otherPub, _, err := GenerateKeypair()
	if err != nil {
		t.Fatal(err)
	}

	// Pack v1 and v2 of a sample game into a hosted directory.
	hostDir := t.TempDir()
	srcDir := t.TempDir()
	entryPath, coverPath, _ := makeTestFixtureFiles(t, srcDir, "console.log('v1');")
	spec := Spec{
		ID:          "star-runner",
		Title:       "Star Runner",
		Version:     "1.0.0",
		VersionCode: 1,
		Summary:     "Retro space dodge.",
		Category:    "arcade",
		ESRBRating:  "E",
		Runtime:     "elm-canvas-v1",
		Entrypoint:  "elm.js",
		Cover:       "cover.png",
	}

	arcV1 := filepath.Join(hostDir, "star-runner-1.0.0.gbcart.tar.gz")
	if _, _, err := Pack(PackOptions{
		Spec: spec,
		Files: []PayloadFile{
			{RelPath: "elm.js", DiskPath: entryPath},
			{RelPath: "cover.png", DiskPath: coverPath},
		},
		PublisherID: "remote-pub",
		PrivateKey:  priv,
	}, arcV1); err != nil {
		t.Fatal(err)
	}

	// Build catalog with relative download/cover URLs directly inside hostDir,
	// including distinct tool and library source commit SHAs.
	const (
		wantToolSHA   = "149d048deadbeef0000000000000000000000001"
		wantSourceSHA = "abcdef1234567890000000000000000000000002"
	)
	if _, err := BuildCatalog(CatalogOptions{
		ArchivePaths:  []string{arcV1},
		PublisherID:   "remote-pub",
		PublisherName: "Remote Studio",
		ToolCommit:    wantToolSHA,
		SourceCommit:  wantSourceSHA,
		PrivateKey:    priv,
		OutDir:        hostDir,
	}); err != nil {
		t.Fatal(err)
	}
	feedRaw, err := os.ReadFile(filepath.Join(hostDir, RSSFeedFilename))
	if err != nil {
		t.Fatal(err)
	}
	_, _, meta, err := ParseRSSCatalogWithMeta(feedRaw)
	if err != nil {
		t.Fatalf("ParseRSSCatalogWithMeta: %v", err)
	}
	if meta.ToolCommit != wantToolSHA || meta.SourceCommit != wantSourceSHA {
		t.Fatalf("provenance mismatch: got tool=%q source=%q, want tool=%q source=%q",
			meta.ToolCommit, meta.SourceCommit, wantToolSHA, wantSourceSHA)
	}
	if !bytes.Contains(feedRaw, []byte("<generator>gaymboiii-tool (149d048)</generator>")) {
		t.Fatalf("expected <generator> with short tool SHA in feed.xml:\n%s", string(feedRaw))
	}
	if _, err := os.Stat(filepath.Join(hostDir, "cartridges", "star-runner"+ArchiveExtension)); err != nil {
		t.Fatalf("expected mirrored playable cartridge archive in catalog: %v", err)
	}
	if _, err := os.Stat(filepath.Join(hostDir, "sim", "rg35xx-pro-sim.js")); err != nil {
		t.Fatalf("expected reusable browser simulator bundle in catalog: %v", err)
	}

	srv := httptest.NewServer(http.FileServer(http.Dir(hostDir)))
	defer srv.Close()

	kr := Keyring{
		Publishers: []*settingspb.TrustedPublisher{
			{
				Id:               "remote-pub",
				Name:             "Remote Studio",
				Ed25519PubkeyHex: PublicKeyHex(pub),
				CatalogUrl:       srv.URL,
				Enabled:          true,
			},
		},
	}
	store := OpenStore(filepath.Join(t.TempDir(), "gaymboiii"))
	ctx := context.Background()

	// 1. Untrusted keyring must reject catalog.
	badKR := testKeyring("other", otherPub, true)
	if _, _, err := FetchCatalog(ctx, srv.Client(), srv.URL, badKR); err == nil {
		t.Fatal("expected untrusted catalog signature error")
	}

	// 2. Discover against empty store -> AVAILABLE.
	found, errs := Discover(ctx, srv.Client(), kr, store, "", "")
	if len(errs) != 0 || len(found) != 1 {
		t.Fatalf("Discover expected 1 available, got found=%d errs=%v", len(found), errs)
	}
	if found[0].Status != settingspb.RemoteCartridgeStatus_REMOTE_CARTRIDGE_STATUS_AVAILABLE {
		t.Fatalf("status = %v, want AVAILABLE", found[0].Status)
	}

	// 3. InstallFromCatalog downloads, verifies outer archive_sha256 + inner cartridge.sig, and installs.
	inst, verifiedPub, err := InstallFromCatalog(ctx, srv.Client(), srv.URL, "star-runner", kr, store, VerifyOptions{})
	if err != nil {
		t.Fatalf("InstallFromCatalog: %v", err)
	}
	if verifiedPub.Id != "remote-pub" || inst.Manifest.Version != "1.0.0" {
		t.Fatalf("unexpected remote install: pub=%v manifest=%v", verifiedPub, inst.Manifest)
	}

	// 4. Re-discover -> INSTALLED.
	found, errs = Discover(ctx, srv.Client(), kr, store, "", "")
	if len(errs) != 0 || len(found) != 1 || found[0].Status != settingspb.RemoteCartridgeStatus_REMOTE_CARTRIDGE_STATUS_INSTALLED {
		t.Fatalf("expected INSTALLED after install, got found=%+v errs=%v", found, errs)
	}

	// 5. Publish v2 on remote host -> Discover reports UPDATE_AVAILABLE.
	spec.Version = "2.0.0"
	spec.VersionCode = 2
	_ = os.WriteFile(entryPath, []byte("console.log('v2');"), 0o644)
	arcV2 := filepath.Join(hostDir, "star-runner-2.0.0.gbcart.tar.gz")
	if _, _, err := Pack(PackOptions{
		Spec: spec,
		Files: []PayloadFile{
			{RelPath: "elm.js", DiskPath: entryPath},
			{RelPath: "cover.png", DiskPath: coverPath},
		},
		PublisherID: "remote-pub",
		PrivateKey:  priv,
	}, arcV2); err != nil {
		t.Fatal(err)
	}
	if _, err := BuildCatalog(CatalogOptions{
		ArchivePaths:  []string{arcV2},
		PublisherID:   "remote-pub",
		PublisherName: "Remote Studio",
		PrivateKey:    priv,
		OutDir:        hostDir,
	}); err != nil {
		t.Fatal(err)
	}

	found, errs = Discover(ctx, srv.Client(), kr, store, "", "")
	if len(errs) != 0 || len(found) != 1 || found[0].Status != settingspb.RemoteCartridgeStatus_REMOTE_CARTRIDGE_STATUS_UPDATE_AVAILABLE {
		t.Fatalf("expected UPDATE_AVAILABLE for v2, got found=%+v errs=%v", found, errs)
	}

	// 6. Tampering with feed.xml (e.g. changing ESRB rating) breaks Ed25519 signature immediately!
	feedPath := filepath.Join(hostDir, RSSFeedFilename)
	origFeed, err := os.ReadFile(feedPath)
	if err != nil {
		t.Fatal(err)
	}
	tamperedFeed := []byte(string(origFeed))
	if replaced := bytes.Replace(tamperedFeed, []byte("<gb:esrb>E</gb:esrb>"), []byte("<gb:esrb>M</gb:esrb>"), 1); bytes.Equal(replaced, origFeed) {
		t.Fatal("expected <gb:esrb>E</gb:esrb> in generated feed.xml")
	} else {
		_ = os.WriteFile(feedPath, replaced, 0o644)
	}
	if _, _, err := FetchCatalog(ctx, srv.Client(), srv.URL+"/feed.xml", kr); err == nil {
		t.Fatal("expected signature verification failure on tampered RSS feed.xml")
	}
	_ = os.WriteFile(feedPath, origFeed, 0o644)

	// Explicit /feed.xml URL works directly!
	if gotCat, _, err := FetchCatalog(ctx, srv.Client(), srv.URL+"/feed.xml", kr); err != nil || len(gotCat.Entries) != 1 {
		t.Fatalf("FetchCatalog(/feed.xml) failed: err=%v cat=%+v", err, gotCat)
	}

	// 7. Tampering with the hosted .gbcart.tar.gz breaks archive_sha256 before extraction!
	_ = os.WriteFile(arcV2, []byte("corrupted-bytes"), 0o644)
	if _, _, err := InstallFromCatalog(ctx, srv.Client(), srv.URL+"/feed.xml", "star-runner", kr, store, VerifyOptions{}); err == nil {
		t.Fatal("expected archive_sha256 mismatch error on tampered remote download")
	}
}
