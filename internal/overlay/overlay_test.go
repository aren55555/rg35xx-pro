package overlay

import (
	"bytes"
	"encoding/binary"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"

	"github.com/aren55555/rg35xx-pro/internal/config"
)

func TestGenerateBootLogoBMPFormat(t *testing.T) {
	bmp := GenerateBootLogoBMP("GaymBoiii", "BOOTING...")

	const wantSize = 14 + 40 + BootLogoWidth*BootLogoHeight*3
	if len(bmp) != wantSize {
		t.Fatalf("BMP byte size = %d, want %d", len(bmp), wantSize)
	}
	if string(bmp[:2]) != "BM" {
		t.Fatalf("magic = %q, want BM", string(bmp[:2]))
	}
	width := int32(binary.LittleEndian.Uint32(bmp[18:22]))
	height := int32(binary.LittleEndian.Uint32(bmp[22:26]))
	bpp := binary.LittleEndian.Uint16(bmp[28:30])
	if width != BootLogoWidth || height != BootLogoHeight || bpp != 24 {
		t.Errorf("got %dx%d %dbpp, want %dx%d 24bpp", width, height, bpp, BootLogoWidth, BootLogoHeight)
	}
	other := GenerateBootLogoBMP("ARCADE", "BOOTING...")
	if bytes.Equal(bmp, other) {
		t.Errorf("expected distinct titles to produce distinct bootlogo BMPs")
	}
}

func TestGenerateApplyVerifyAndRevertScripts(t *testing.T) {
	tmp := t.TempDir()
	outDir := filepath.Join(tmp, "overlay")

	dev := config.DeviceConfig{
		Device:  config.DeviceSpec{Name: "rg35xx-pro", Arch: "linux/arm64", ScreenWidth: 640, ScreenHeight: 480},
		OS:      config.OSSpec{Name: "muos"},
		Network: config.NetworkSpec{WifiEnabled: false, BluetoothEnabled: false},
		Safety:  config.SafetySpec{MaxDiskSizeGB: 128, RequireRemovable: true, RequireExternal: true},
	}
	games := config.GamesConfig{
		Games: []config.GameSpec{{ID: "mount-diablo", Title: "Mount Diablo", Enabled: true}},
	}

	art, err := Generate(dev, games, Options{
		OutDir:     outDir,
		DirectBoot: true,
	})
	if err != nil {
		t.Fatalf("Generate failed: %v", err)
	}
	if len(art.BootLogoSHA256) != 64 || art.BootLogoBytes != 921654 {
		t.Errorf("unexpected bootlogo artifact: %+v", art)
	}

	// Build a fake muOS rootfs + boot + mmc tree and execute apply.sh, verify.sh, and revert.sh!
	fakeRoot := filepath.Join(tmp, "root")
	fakeBoot := filepath.Join(tmp, "boot")
	fakeMMC := filepath.Join(tmp, "mmc")

	mustWrite := func(p, body string) {
		t.Helper()
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(p, []byte(body), 0o755); err != nil {
			t.Fatal(err)
		}
	}

	mustWrite(filepath.Join(fakeRoot, "opt/muos/device/config/board/network"), "1\n")
	mustWrite(filepath.Join(fakeRoot, "opt/muos/device/config/board/bluetooth"), "1\n")
	mustWrite(filepath.Join(fakeRoot, "opt/muos/config/settings/network/boot"), "1\n")
	mustWrite(filepath.Join(fakeRoot, "opt/muos/config/settings/network/wake"), "1\n")
	mustWrite(filepath.Join(fakeRoot, "opt/muos/config/settings/overlay/bat_alpha"), "255\n")
	mustWrite(filepath.Join(fakeRoot, "opt/muos/config/settings/advanced/user_init"), "0\n")
	mustWrite(filepath.Join(fakeRoot, "opt/muos/kiosk/enable"), "0\n")
	mustWrite(filepath.Join(fakeRoot, "opt/muos/script/init/async/S02network.sh"), "#!/bin/sh\necho stock-wifi\n")
	mustWrite(filepath.Join(fakeRoot, "opt/muos/script/init/S75bluetooth.sh"), "#!/bin/sh\necho stock-bt\n")
	mustWrite(filepath.Join(fakeRoot, "opt/muos/script/mux/frontend.sh"), "#!/bin/sh\nSAFE_WRITE launcher \"$ACT_GO\"\nwhile :; do\n  echo loop\ndone\n")
	mustWrite(filepath.Join(fakeBoot, "bootlogo.bmp"), "STOCK_BMP")
	if err := os.MkdirAll(filepath.Join(fakeMMC, "MUOS"), 0o755); err != nil {
		t.Fatal(err)
	}

	runSh := func(script string) string {
		t.Helper()
		cmd := exec.Command("sh", script)
		cmd.Env = append(os.Environ(),
			"RG_ROOT_PREFIX="+fakeRoot,
			"RG_BOOT_MOUNT="+fakeBoot,
			"RG_MMC_MOUNT="+fakeMMC,
			"RG_OVERLAY_DIR="+outDir,
		)
		out, err := cmd.CombinedOutput()
		if err != nil {
			t.Fatalf("sh %s failed: %v\n%s", script, err, string(out))
		}
		return string(out)
	}

	// Apply twice to verify idempotency.
	runSh(art.ApplyScript)
	runSh(art.ApplyScript)

	// Verify script must pass cleanly.
	verifyOut := runSh(art.VerifyScript)
	if !strings.Contains(verifyOut, "direct-boot hook present") {
		t.Errorf("unexpected verify output:\n%s", verifyOut)
	}

	// Check direct-boot block was injected exactly once.
	feBytes, err := os.ReadFile(filepath.Join(fakeRoot, "opt/muos/script/mux/frontend.sh"))
	if err != nil {
		t.Fatal(err)
	}
	if count := strings.Count(string(feBytes), "BEGIN RG35XX_PRO_DIRECT_BOOT"); count != 1 {
		t.Errorf("expected exactly 1 direct-boot block after 2 applies, got %d", count)
	}

	// Check bootlogo.bmp replaced and original backed up.
	origLogo, err := os.ReadFile(filepath.Join(fakeBoot, "bootlogo.orig.bmp"))
	if err != nil || string(origLogo) != "STOCK_BMP" {
		t.Errorf("expected stock bootlogo backup, got %q (err=%v)", string(origLogo), err)
	}
	newLogo, err := os.ReadFile(filepath.Join(fakeBoot, "bootlogo.bmp"))
	if err != nil || len(newLogo) != 921654 {
		t.Errorf("expected installed 640x480 bootlogo.bmp, got %d bytes (err=%v)", len(newLogo), err)
	}

	// Check matching dark-purple PNG splashes were installed into MustardOS theme dir.
	for _, role := range []string{"bootlogo", "shutdown", "reboot"} {
		p := filepath.Join(fakeMMC, "MUOS/theme/MustardOS/640x480/image", role+".png")
		data, readErr := os.ReadFile(p)
		if readErr != nil || len(data) < 8 || string(data[1:4]) != "PNG" {
			t.Errorf("expected installed %s.png in theme dir, got %d bytes (err=%v)", role, len(data), readErr)
		}
	}

	// Revert restores stock state cleanly.
	runSh(art.RevertScript)
	restoredLogo, err := os.ReadFile(filepath.Join(fakeBoot, "bootlogo.bmp"))
	if err != nil || string(restoredLogo) != "STOCK_BMP" {
		t.Errorf("expected reverted stock bootlogo.bmp, got %q (err=%v)", string(restoredLogo), err)
	}
	kioskVal, err := os.ReadFile(filepath.Join(fakeRoot, "opt/muos/kiosk/enable"))
	if err != nil || strings.TrimSpace(string(kioskVal)) != "0" {
		t.Errorf("expected kiosk/enable=0 after revert, got %q", string(kioskVal))
	}
	batAlpha, err := os.ReadFile(filepath.Join(fakeRoot, "opt/muos/config/settings/overlay/bat_alpha"))
	if err != nil || strings.TrimSpace(string(batAlpha)) != "255" {
		t.Errorf("expected overlay/bat_alpha=255 after revert, got %q", string(batAlpha))
	}
	usbFn, err := os.ReadFile(filepath.Join(fakeRoot, "opt/muos/config/settings/advanced/usb_function"))
	if err != nil || strings.TrimSpace(string(usbFn)) != "0" {
		t.Errorf("expected advanced/usb_function=0 after revert, got %q", string(usbFn))
	}

	// Verify EnableADB=true sets usb_function=1 and passes verify.sh (dev card mode).
	devOutDir := filepath.Join(tmp, "overlay-dev")
	devArt, err := Generate(dev, games, Options{
		OutDir:     devOutDir,
		DirectBoot: true,
		EnableADB:  true,
	})
	if err != nil {
		t.Fatalf("Generate(EnableADB=true) failed: %v", err)
	}
	cmd := exec.Command("sh", devArt.ApplyScript)
	cmd.Env = append(os.Environ(),
		"RG_ROOT_PREFIX="+fakeRoot,
		"RG_BOOT_MOUNT="+fakeBoot,
		"RG_MMC_MOUNT="+fakeMMC,
		"RG_OVERLAY_DIR="+devOutDir,
	)
	if out, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("dev apply.sh failed: %v\n%s", err, string(out))
	}
	vcmd := exec.Command("sh", devArt.VerifyScript)
	vcmd.Env = cmd.Env
	if out, err := vcmd.CombinedOutput(); err != nil {
		t.Fatalf("dev verify.sh failed: %v\n%s", err, string(out))
	}
	usbFnDev, err := os.ReadFile(filepath.Join(fakeRoot, "opt/muos/config/settings/advanced/usb_function"))
	if err != nil || strings.TrimSpace(string(usbFnDev)) != "1" {
		t.Errorf("expected advanced/usb_function=1 with EnableADB=true, got %q", string(usbFnDev))
	}
}
