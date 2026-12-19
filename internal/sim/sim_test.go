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

	if err := DeployToVirtualSD(repoRoot, sdRoot, "Hello Pixels"); err != nil {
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
