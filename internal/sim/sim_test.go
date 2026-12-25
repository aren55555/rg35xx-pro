package sim

import (
	"bytes"
	"image/png"
	"os"
	"path/filepath"
	"testing"

	"github.com/aren55555/rg35xx-pro/internal/simproto"
)

func TestVirtualSDAndSysfs(t *testing.T) {
	tmp := t.TempDir()
	repoRoot := filepath.Join(tmp, "repo")
	sdRoot := filepath.Join(tmp, "sim-sd")
	sysfsRoot := filepath.Join(tmp, "sim-sysfs")

	// Seed fake built binary and mux_launch.sh in repoRoot.
	if err := os.MkdirAll(filepath.Join(repoRoot, ".build", "bin"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(filepath.Join(repoRoot, "runtime"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(repoRoot, ".build", "bin", "rg-runtime-linux-arm64"), []byte("ELF-MOCK"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(repoRoot, "runtime", "mux_launch.sh"), []byte("#!/bin/sh\necho hi\n"), 0o755); err != nil {
		t.Fatal(err)
	}

	// Pre-populate a save file and verify DeployToVirtualSD preserves it.
	saveFile := filepath.Join(sdRoot, "MUOS", "save", "mount-diablo.sav")
	if err := os.MkdirAll(filepath.Dir(saveFile), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(saveFile, []byte("niko-high-score"), 0o644); err != nil {
		t.Fatal(err)
	}

	if err := DeployToVirtualSD(repoRoot, sdRoot, "Hello Pixels", ""); err != nil {
		t.Fatalf("DeployToVirtualSD: %v", err)
	}

	// Ensure save was preserved.
	gotSave, err := os.ReadFile(saveFile)
	if err != nil || string(gotSave) != "niko-high-score" {
		t.Fatalf("save file lost or corrupted: %q err=%v", string(gotSave), err)
	}

	entries, err := ListVirtualSD(sdRoot)
	if err != nil {
		t.Fatalf("ListVirtualSD: %v", err)
	}
	foundRuntime := false
	for _, e := range entries {
		if e.Path == "MUOS/application/Hello Pixels/rg-runtime" && !e.IsDir && e.Size == 8 {
			foundRuntime = true
		}
	}
	if !foundRuntime {
		t.Fatalf("deployed rg-runtime not found in virtual SD listing: %+v", entries)
	}

	// Verify virtual sysfs writes.
	hw := simproto.HardwareState{
		HDMIConnected: true,
		Charging:      false,
		BatteryPct:    12,
		Brightness:    199,
		VolumePct:     60,
	}
	if err := WriteVirtualSysfs(sysfsRoot, hw); err != nil {
		t.Fatalf("WriteVirtualSysfs: %v", err)
	}
	capBytes, err := os.ReadFile(filepath.Join(sysfsRoot, "axp2202-battery", "capacity"))
	if err != nil || string(capBytes) != "12\n" {
		t.Fatalf("unexpected capacity sysfs: %q err=%v", string(capBytes), err)
	}
	lowPwr, err := os.ReadFile(filepath.Join(sysfsRoot, "axp2202-battery", "lowpwr_led"))
	if err != nil || string(lowPwr) != "1\n" {
		t.Fatalf("expected lowpwr_led=1 at 12%% battery, got %q err=%v", string(lowPwr), err)
	}
	hdmi, err := os.ReadFile(filepath.Join(sysfsRoot, "hdmi", "state"))
	if err != nil || string(hdmi) != "1\n" {
		t.Fatalf("expected hdmi state=1, got %q err=%v", string(hdmi), err)
	}
}

func TestSaveScreenshotPNG(t *testing.T) {
	tmp := t.TempDir()
	rgba := make([]byte, 4*3*4)
	for i := 0; i < len(rgba); i += 4 {
		rgba[i] = 48
		rgba[i+1] = 224
		rgba[i+2] = 144
		rgba[i+3] = 255
	}
	path, pngBytes, err := SaveScreenshot(tmp, 4, 3, rgba)
	if err != nil {
		t.Fatalf("SaveScreenshot: %v", err)
	}
	if _, err := os.Stat(path); err != nil {
		t.Fatalf("screenshot file missing: %v", err)
	}
	img, err := png.Decode(bytes.NewReader(pngBytes))
	if err != nil {
		t.Fatalf("png.Decode: %v", err)
	}
	if img.Bounds().Dx() != 4 || img.Bounds().Dy() != 3 {
		t.Fatalf("unexpected decoded PNG size: %v", img.Bounds())
	}
}

func TestDeployToVirtualSDWithCustomGamePath(t *testing.T) {
	tmp := t.TempDir()
	repoRoot := filepath.Join(tmp, "repo")
	sdRoot := filepath.Join(tmp, "sim-sd")

	if err := os.MkdirAll(filepath.Join(repoRoot, ".build", "bin"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(filepath.Join(repoRoot, "runtime"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(repoRoot, ".build", "bin", "rg-runtime-linux-arm64"), []byte("ELF-MOCK"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(repoRoot, "runtime", "mux_launch.sh"), []byte("#!/bin/sh\necho hi\n"), 0o755); err != nil {
		t.Fatal(err)
	}

	// External game bundle with sibling manifest.json.
	extDir := filepath.Join(tmp, "external-game", "dist")
	if err := os.MkdirAll(extDir, 0o755); err != nil {
		t.Fatal(err)
	}
	extBundle := filepath.Join(extDir, "game.wasm")
	if err := os.WriteFile(extBundle, []byte("\x00asm\x01\x00\x00\x00 // custom"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(extDir, "manifest.json"), []byte(`{"title":"Freight Highway"}`), 0o644); err != nil {
		t.Fatal(err)
	}

	if err := DeployToVirtualSD(repoRoot, sdRoot, "Freight Highway", extBundle); err != nil {
		t.Fatalf("DeployToVirtualSD custom game: %v", err)
	}

	gotWasm, err := os.ReadFile(filepath.Join(sdRoot, "MUOS", "application", "Freight Highway", "game", "game.wasm"))
	if err != nil || string(gotWasm) != "\x00asm\x01\x00\x00\x00 // custom" {
		t.Fatalf("deployed game.wasm mismatch: %q err=%v", string(gotWasm), err)
	}
	gotManifest, err := os.ReadFile(filepath.Join(sdRoot, "MUOS", "application", "Freight Highway", "game", "manifest.json"))
	if err != nil || string(gotManifest) != `{"title":"Freight Highway"}` {
		t.Fatalf("deployed manifest.json mismatch: %q err=%v", string(gotManifest), err)
	}

	// Re-deploying a bundle without manifest.json removes stale manifest.json.
	noManifestDir := filepath.Join(tmp, "no-manifest")
	if err := os.MkdirAll(noManifestDir, 0o755); err != nil {
		t.Fatal(err)
	}
	noManifestBundle := filepath.Join(noManifestDir, "game.wasm")
	if err := os.WriteFile(noManifestBundle, []byte("\x00asm\x01\x00\x00\x00 // second"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := DeployToVirtualSD(repoRoot, sdRoot, "Freight Highway", noManifestBundle); err != nil {
		t.Fatalf("DeployToVirtualSD second game: %v", err)
	}
	if _, err := os.Stat(filepath.Join(sdRoot, "MUOS", "application", "Freight Highway", "game", "manifest.json")); !os.IsNotExist(err) {
		t.Fatalf("expected stale manifest.json to be removed, got err=%v", err)
	}

	// Explicit missing gamePath returns an error.
	if err := DeployToVirtualSD(repoRoot, sdRoot, "Freight Highway", filepath.Join(tmp, "missing", "elm.js")); err == nil {
		t.Fatal("expected error for missing explicit gamePath")
	}
}

func TestSupervisorConfigGamePathAndModeAutoSelect(t *testing.T) {
	tmp := t.TempDir()
	repoRoot := filepath.Join(tmp, "repo")
	if err := os.MkdirAll(repoRoot, 0o755); err != nil {
		t.Fatal(err)
	}

	// 1. Without Mount Diablo or --game, defaults to smoke / Hello Pixels.
	supSmoke, err := NewSupervisor(Config{RepoRoot: repoRoot})
	if err != nil {
		t.Fatalf("NewSupervisor smoke default: %v", err)
	}
	defer supSmoke.Close()
	if st := supSmoke.Status(); st.Mode != "smoke" || st.AppName != "Hello Pixels" || st.GamePath != "" {
		t.Fatalf("unexpected smoke default status: %+v", st)
	}

	// 2. With external --game (and no Mount Diablo built), auto-selects elm mode.
	extDir := filepath.Join(tmp, "freight", "dist")
	if err := os.MkdirAll(extDir, 0o755); err != nil {
		t.Fatal(err)
	}
	extElm := filepath.Join(extDir, "elm.js")
	if err := os.WriteFile(extElm, []byte("var Elm = {};"), 0o644); err != nil {
		t.Fatal(err)
	}
	supExt, err := NewSupervisor(Config{RepoRoot: repoRoot, GamePath: extElm})
	if err != nil {
		t.Fatalf("NewSupervisor external game: %v", err)
	}
	defer supExt.Close()
	if st := supExt.Status(); st.Mode != "elm" || st.GamePath != extElm || st.AppName != "Elm Game" {
		t.Fatalf("unexpected external game status: %+v", st)
	}

	// 3. Sibling manifest.json title sets default AppName.
	if err := os.WriteFile(filepath.Join(extDir, "manifest.json"), []byte(`{"title":"Freight Co Highway"}`), 0o644); err != nil {
		t.Fatal(err)
	}
	supManifest, err := NewSupervisor(Config{RepoRoot: repoRoot, GamePath: extElm})
	if err != nil {
		t.Fatalf("NewSupervisor external game with manifest: %v", err)
	}
	defer supManifest.Close()
	if st := supManifest.Status(); st.AppName != "Freight Co Highway" {
		t.Fatalf("expected AppName from manifest.json, got %q", st.AppName)
	}

	// 4. Explicit nonexistent --game returns an error.
	if _, err := NewSupervisor(Config{RepoRoot: repoRoot, GamePath: filepath.Join(tmp, "nope.js")}); err == nil {
		t.Fatal("expected error when explicit GamePath does not exist")
	}

	// 5. Invalid FlagsJSON returns an error.
	if _, err := NewSupervisor(Config{RepoRoot: repoRoot, GamePath: extElm, FlagsJSON: "{bad"}); err == nil {
		t.Fatal("expected error for invalid FlagsJSON")
	}

	// 6. Default Mount Diablo path auto-selects elm / Mount Diablo when present.
	mdDir := filepath.Join(repoRoot, ".build", "games", "mount-diablo")
	if err := os.MkdirAll(mdDir, 0o755); err != nil {
		t.Fatal(err)
	}
	mdWasm := filepath.Join(mdDir, "game.wasm")
	if err := os.WriteFile(mdWasm, []byte("\x00asm\x01\x00\x00\x00"), 0o644); err != nil {
		t.Fatal(err)
	}
	supMD, err := NewSupervisor(Config{RepoRoot: repoRoot})
	if err != nil {
		t.Fatalf("NewSupervisor default Mount Diablo: %v", err)
	}
	defer supMD.Close()
	if st := supMD.Status(); st.Mode != "elm" || st.AppName != "Mount Diablo" || st.GamePath != mdWasm {
		t.Fatalf("unexpected Mount Diablo default status: %+v", st)
	}
}
