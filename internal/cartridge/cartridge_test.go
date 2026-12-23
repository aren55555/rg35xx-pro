package cartridge

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"crypto/ed25519"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

func makeTestFixtureFiles(t *testing.T, dir string, elmBody string) (entryPath, coverPath, assetPath string) {
	t.Helper()
	entryPath = filepath.Join(dir, "elm.js")
	coverPath = filepath.Join(dir, "cover.png")
	assetPath = filepath.Join(dir, "assets", "level1.json")
	if err := os.MkdirAll(filepath.Dir(assetPath), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(entryPath, []byte(elmBody), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(coverPath, []byte("\x89PNG\r\n\x1a\nfake-png-cover"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(assetPath, []byte(`{"level":1}`), 0o644); err != nil {
		t.Fatal(err)
	}
	return entryPath, coverPath, assetPath
}

func testKeyring(pubID string, pub ed25519.PublicKey, enabled bool) Keyring {
	return Keyring{
		Publishers: []*settingspb.TrustedPublisher{
			{
				Id:               pubID,
				Name:             "Test Publisher",
				Ed25519PubkeyHex: PublicKeyHex(pub),
				Enabled:          enabled,
			},
		},
	}
}

func TestKeygenSaveLoadRoundTrip(t *testing.T) {
	pub, priv, err := GenerateKeypair()
	if err != nil {
		t.Fatalf("GenerateKeypair: %v", err)
	}
	keyPath := filepath.Join(t.TempDir(), "keys", "publisher.ed25519")
	if err := SavePrivateKey(keyPath, priv); err != nil {
		t.Fatalf("SavePrivateKey: %v", err)
	}
	loaded, err := LoadPrivateKey(keyPath)
	if err != nil {
		t.Fatalf("LoadPrivateKey: %v", err)
	}
	gotPub, err := PublicKeyFromPrivate(loaded)
	if err != nil {
		t.Fatalf("PublicKeyFromPrivate: %v", err)
	}
	if !bytes.Equal(gotPub, pub) {
		t.Fatal("loaded public key mismatch")
	}
}

func TestPackInstallUpgradeUninstallAndCatalog(t *testing.T) {
	pub, priv, err := GenerateKeypair()
	if err != nil {
		t.Fatal(err)
	}
	kr := testKeyring("test-pub", pub, true)

	srcDir := t.TempDir()
	entryPath, coverPath, assetPath := makeTestFixtureFiles(t, srcDir, "console.log('v1');")

	spec := Spec{
		ID:          "astro-math",
		Title:       "Astro Math",
		Version:     "1.0.0",
		VersionCode: 1,
		Summary:     "Space arithmetic trainer.",
		Author:      "Test Studio",
		Category:    "educational",
		ESRBRating:  "E",
		Tags:        []string{"math", "space"},
		Runtime:     "elm-canvas-v1",
		Entrypoint:  "elm.js",
		Cover:       "cover.png",
		SortWeight:  -10,
		PolicyDefaults: PolicyDefaultsSpec{
			ExemptFromDailyLimit: true,
			EarnBonusRatioPct:    50,
		},
	}

	arcV1 := filepath.Join(t.TempDir(), "astro-math-1.0.0.gbcart.tar.gz")
	manifest, digest, err := Pack(PackOptions{
		Spec: spec,
		Files: []PayloadFile{
			{RelPath: "elm.js", DiskPath: entryPath},
			{RelPath: "cover.png", DiskPath: coverPath},
			{RelPath: "assets/level1.json", DiskPath: assetPath},
		},
		PublisherID:  "test-pub",
		PrivateKey:   priv,
		SourceRepo:   "games/astro-math",
		SourceCommit: "abc1234",
		BuiltAt:      time.Unix(1766400000, 0),
	}, arcV1)
	if err != nil {
		t.Fatalf("Pack v1: %v", err)
	}
	if manifest.Id != "astro-math" || len(manifest.Files) != 3 || digest.SizeBytes == 0 {
		t.Fatalf("unexpected manifest/digest: %+v %+v", manifest, digest)
	}

	store := OpenStore(filepath.Join(t.TempDir(), "gaymboiii"))
	inst, verifiedPub, err := store.InstallArchiveFile(arcV1, kr, VerifyOptions{})
	if err != nil {
		t.Fatalf("InstallArchiveFile v1: %v", err)
	}
	if verifiedPub.Id != "test-pub" || inst.Manifest.Version != "1.0.0" {
		t.Fatalf("unexpected install result: pub=%v manifest=%v", verifiedPub, inst.Manifest)
	}

	// Verify installed directory integrity on disk.
	if _, _, err := VerifyInstalledDir(inst.Dir, kr); err != nil {
		t.Fatalf("VerifyInstalledDir: %v", err)
	}

	// Write a persistent save file and verify upgrade preserves it.
	if err := os.MkdirAll(inst.SaveDir, 0o755); err != nil {
		t.Fatal(err)
	}
	saveFile := filepath.Join(inst.SaveDir, "progress.json")
	if err := os.WriteFile(saveFile, []byte(`{"stars":42}`), 0o644); err != nil {
		t.Fatal(err)
	}

	// Pack & install v2.
	spec.Version = "1.1.0"
	spec.VersionCode = 2
	if err := os.WriteFile(entryPath, []byte("console.log('v2-faster');"), 0o644); err != nil {
		t.Fatal(err)
	}
	arcV2 := filepath.Join(t.TempDir(), "astro-math-1.1.0.gbcart.tar.gz")
	if _, _, err := Pack(PackOptions{
		Spec: spec,
		Files: []PayloadFile{
			{RelPath: "elm.js", DiskPath: entryPath},
			{RelPath: "cover.png", DiskPath: coverPath},
			{RelPath: "assets/level1.json", DiskPath: assetPath},
		},
		PublisherID: "test-pub",
		PrivateKey:  priv,
	}, arcV2); err != nil {
		t.Fatalf("Pack v2: %v", err)
	}
	instV2, _, err := store.InstallArchiveFile(arcV2, kr, VerifyOptions{})
	if err != nil {
		t.Fatalf("InstallArchiveFile v2: %v", err)
	}
	if instV2.Manifest.Version != "1.1.0" || instV2.Manifest.VersionCode != 2 {
		t.Fatalf("expected v2 installed, got %s (%d)", instV2.Manifest.Version, instV2.Manifest.VersionCode)
	}
	rawSave, err := os.ReadFile(saveFile)
	if err != nil || string(rawSave) != `{"stars":42}` {
		t.Fatalf("upgrade clobbered save file: err=%v data=%q", err, string(rawSave))
	}

	// Verify RSS 2.0 feed generation and Ed25519 signature.
	catOut := filepath.Join(t.TempDir(), "catalog")
	cat, err := BuildCatalog(CatalogOptions{
		ArchivePaths:  []string{arcV2},
		BaseURL:       "https://github.com/aren55555/rg35xx-pro/releases/download/v1",
		PublisherID:   "test-pub",
		PublisherName: "Test Studio",
		PrivateKey:    priv,
		OutDir:        catOut,
	})
	if err != nil {
		t.Fatalf("BuildCatalog: %v", err)
	}
	if len(cat.Entries) != 1 || !strings.HasSuffix(cat.Entries[0].DownloadUrl, "astro-math-1.1.0.gbcart.tar.gz") {
		t.Fatalf("unexpected catalog entries: %+v", cat.Entries)
	}
	feedXML, err := os.ReadFile(filepath.Join(catOut, RSSFeedFilename))
	if err != nil {
		t.Fatal(err)
	}
	parsedCat, feedSig, err := ParseRSSCatalog(feedXML)
	if err != nil {
		t.Fatalf("ParseRSSCatalog: %v", err)
	}
	if !VerifyRSSCatalog(parsedCat, feedSig, pub) {
		t.Fatal("feed.xml gb:signature failed verification")
	}

	// Uninstall preserving saves by default.
	if err := store.Uninstall("astro-math", false); err != nil {
		t.Fatalf("Uninstall keep saves: %v", err)
	}
	if _, err := os.Stat(saveFile); err != nil {
		t.Fatalf("save file should survive Uninstall(deleteSaves=false): %v", err)
	}

	// Reinstall then uninstall deleting saves.
	if _, _, err := store.InstallArchiveFile(arcV2, kr, VerifyOptions{}); err != nil {
		t.Fatal(err)
	}
	if err := store.Uninstall("astro-math", true); err != nil {
		t.Fatalf("Uninstall delete saves: %v", err)
	}
	if _, err := os.Stat(saveFile); !os.IsNotExist(err) {
		t.Fatalf("save file should be removed when deleteSaves=true")
	}
}

func TestSecurityRejections(t *testing.T) {
	pubA, privA, _ := GenerateKeypair()
	pubB, _, _ := GenerateKeypair()

	srcDir := t.TempDir()
	entryPath, coverPath, _ := makeTestFixtureFiles(t, srcDir, "console.log('ok');")
	spec := Spec{
		ID:          "secure-game",
		Title:       "Secure Game",
		Version:     "1.0.0",
		VersionCode: 1,
		ESRBRating:  "E10+",
		Runtime:     "native-arm64",
		Entrypoint:  "bin/game",
		Cover:       "cover.png",
	}
	arcPath := filepath.Join(t.TempDir(), "secure.gbcart.tar.gz")
	if _, _, err := Pack(PackOptions{
		Spec: spec,
		Files: []PayloadFile{
			{RelPath: "bin/game", DiskPath: entryPath, Executable: true},
			{RelPath: "cover.png", DiskPath: coverPath},
		},
		PublisherID: "pub-a",
		PrivateKey:  privA,
	}, arcPath); err != nil {
		t.Fatalf("Pack: %v", err)
	}

	store := OpenStore(filepath.Join(t.TempDir(), "gaymboiii"))

	// 1. Untrusted publisher key must fail.
	if _, _, err := store.InstallArchiveFile(arcPath, testKeyring("pub-b", pubB, true), VerifyOptions{}); err == nil {
		t.Fatal("expected error for untrusted publisher key")
	}

	// 2. Disabled publisher key must fail.
	if _, _, err := store.InstallArchiveFile(arcPath, testKeyring("pub-a", pubA, false), VerifyOptions{}); err == nil {
		t.Fatal("expected error for disabled publisher key")
	}

	// 3. Trusted third-party key with native-arm64 must succeed (equal permissions).
	inst, _, err := store.InstallArchiveFile(arcPath, testKeyring("pub-a", pubA, true), VerifyOptions{})
	if err != nil {
		t.Fatalf("expected trusted native-arm64 cartridge to install: %v", err)
	}
	info, err := os.Stat(inst.EntrypointPath)
	if err != nil || info.Mode()&0o100 == 0 {
		t.Fatalf("expected executable mode on native-arm64 entrypoint, got err=%v mode=%v", err, info.Mode())
	}

	// 4. Tampered archive payload (valid signature over original manifest, mutated file content) must fail.
	tampered := mutateTarEntry(t, arcPath, "bin/game", []byte("EVIL_BINARY"))
	if _, _, err := store.InstallArchive(bytes.NewReader(tampered), testKeyring("pub-a", pubA, true), VerifyOptions{}); err == nil {
		t.Fatal("expected sha256 mismatch error on tampered payload")
	}

	// 5. Extra unverified file injected into archive must fail.
	withExtra := addTarEntry(t, arcPath, &tar.Header{
		Name:     "sneaky.sh",
		Mode:     0o755,
		Size:     4,
		Typeflag: tar.TypeReg,
	}, []byte("evil"))
	if _, _, err := store.InstallArchive(bytes.NewReader(withExtra), testKeyring("pub-a", pubA, true), VerifyOptions{}); err == nil {
		t.Fatal("expected error when extra unverified file is present")
	}

	// 6. Path traversal tar entry must fail.
	withTraversal := addTarEntry(t, arcPath, &tar.Header{
		Name:     "../escape.txt",
		Mode:     0o644,
		Size:     4,
		Typeflag: tar.TypeReg,
	}, []byte("nope"))
	if _, _, err := store.InstallArchive(bytes.NewReader(withTraversal), testKeyring("pub-a", pubA, true), VerifyOptions{}); err == nil {
		t.Fatal("expected error on path traversal entry")
	}

	// 7. Symlink tar entry must fail.
	withSymlink := addTarEntry(t, arcPath, &tar.Header{
		Name:     "link",
		Linkname: "/etc/passwd",
		Typeflag: tar.TypeSymlink,
	}, nil)
	if _, _, err := store.InstallArchive(bytes.NewReader(withSymlink), testKeyring("pub-a", pubA, true), VerifyOptions{}); err == nil {
		t.Fatal("expected error on symlink entry")
	}
}

func mutateTarEntry(t *testing.T, arcPath, targetName string, newData []byte) []byte {
	t.Helper()
	f, err := os.Open(arcPath)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = f.Close() }()
	gzr, err := gzip.NewReader(f)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = gzr.Close() }()
	tr := tar.NewReader(gzr)

	var out bytes.Buffer
	gzw := gzip.NewWriter(&out)
	tw := tar.NewWriter(gzw)
	for {
		hdr, err := tr.Next()
		if err != nil {
			break
		}
		var body bytes.Buffer
		_, _ = body.ReadFrom(tr)
		data := body.Bytes()
		if hdr.Name == targetName {
			data = newData
			hdr.Size = int64(len(data))
		}
		if err := tw.WriteHeader(hdr); err != nil {
			t.Fatal(err)
		}
		if _, err := tw.Write(data); err != nil {
			t.Fatal(err)
		}
	}
	_ = tw.Close()
	_ = gzw.Close()
	return out.Bytes()
}

func addTarEntry(t *testing.T, arcPath string, extraHdr *tar.Header, extraData []byte) []byte {
	t.Helper()
	f, err := os.Open(arcPath)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = f.Close() }()
	gzr, err := gzip.NewReader(f)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = gzr.Close() }()
	tr := tar.NewReader(gzr)

	var out bytes.Buffer
	gzw := gzip.NewWriter(&out)
	tw := tar.NewWriter(gzw)
	for {
		hdr, err := tr.Next()
		if err != nil {
			break
		}
		var body bytes.Buffer
		_, _ = body.ReadFrom(tr)
		if err := tw.WriteHeader(hdr); err != nil {
			t.Fatal(err)
		}
		if _, err := tw.Write(body.Bytes()); err != nil {
			t.Fatal(err)
		}
	}
	if err := tw.WriteHeader(extraHdr); err != nil {
		t.Fatal(err)
	}
	if len(extraData) > 0 {
		if _, err := tw.Write(extraData); err != nil {
			t.Fatal(err)
		}
	}
	_ = tw.Close()
	_ = gzw.Close()
	return out.Bytes()
}

func TestRepoAndTemplateCartridgeSpecsValid(t *testing.T) {
	globs := []string{
		"../../games/*/cartridge.toml",
		"../../config/overrides/*/cartridge.toml",
		"../../templates/*/cartridge.toml",
	}
	total := 0
	for _, pat := range globs {
		matches, err := filepath.Glob(pat)
		if err != nil {
			t.Fatal(err)
		}
		for _, specPath := range matches {
			spec, err := LoadSpec(specPath)
			if err != nil {
				t.Errorf("LoadSpec(%s): %v", specPath, err)
				continue
			}
			coverPath := filepath.Join(filepath.Dir(specPath), filepath.FromSlash(spec.Cover))
			if info, err := os.Stat(coverPath); err != nil || info.IsDir() {
				t.Errorf("%s references missing cover %s", specPath, coverPath)
			}
			total++
		}
	}
	if total < 6 {
		t.Fatalf("expected at least 6 cartridge.toml files (4 games + 2 templates), found %d", total)
	}
	// Missing esrb_rating must fail validation.
	bad := Spec{ID: "no-rating", Title: "No Rating", Version: "1.0.0", VersionCode: 1, Runtime: "elm-canvas-v1", Entrypoint: "elm.js", Cover: "cover.png"}
	if err := bad.Validate(); err == nil {
		t.Fatal("expected error when esrb_rating is omitted")
	}
}
