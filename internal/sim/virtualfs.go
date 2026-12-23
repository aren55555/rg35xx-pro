package sim

import (
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"sort"

	"github.com/aren55555/rg35xx-pro/internal/simproto"
)

// EnsureVirtualSD initializes the virtual /mnt/mmc directory layout mirroring muOS MustardOS.
func EnsureVirtualSD(sdRoot string) error {
	dirs := []string{
		filepath.Join(sdRoot, "MUOS", "application"),
		filepath.Join(sdRoot, "MUOS", "init"),
		filepath.Join(sdRoot, "MUOS", "log"),
		filepath.Join(sdRoot, "MUOS", "save"),
		filepath.Join(sdRoot, "MUOS", "bios"),
		filepath.Join(sdRoot, "MUOS", "music"),
		filepath.Join(sdRoot, "MUOS", "theme"),
		filepath.Join(sdRoot, "ROMS"),
	}
	for _, d := range dirs {
		if err := os.MkdirAll(d, 0o755); err != nil {
			return fmt.Errorf("create virtual SD dir %s: %w", d, err)
		}
	}
	return nil
}

// DefaultGameRelPath is the default compiled Elm game bundle relative to the repo root.
const DefaultGameRelPath = ".build/games/mount-diablo/elm.js"

// VirtualGameRelPath is the game-agnostic Elm bundle path inside a virtual SD application directory.
const VirtualGameRelPath = "game/elm.js"

// DeployToVirtualSD installs the linux/arm64 runtime binary, mux_launch.sh, and compiled Elm bundle
// (plus optional sibling manifest.json) onto the virtual SD card while never deleting /MUOS/save.
// When gamePath is empty, DeployToVirtualSD falls back to DefaultGameRelPath if present.
func DeployToVirtualSD(repoRoot, sdRoot, appName, gamePath string) error {
	if err := EnsureVirtualSD(sdRoot); err != nil {
		return err
	}
	appDir := filepath.Join(sdRoot, "MUOS", "application", appName)
	if err := os.MkdirAll(appDir, 0o755); err != nil {
		return fmt.Errorf("create virtual app dir: %w", err)
	}

	binSrc := filepath.Join(repoRoot, ".build", "bin", "rg-runtime-linux-arm64")
	binDst := filepath.Join(appDir, "rg-runtime")
	if err := copyFile(binSrc, binDst, 0o755); err != nil {
		return fmt.Errorf("copy rg-runtime-linux-arm64 to virtual SD: %w", err)
	}

	launchSrc := filepath.Join(repoRoot, "runtime", "mux_launch.sh")
	launchDst := filepath.Join(appDir, "mux_launch.sh")
	if err := copyFile(launchSrc, launchDst, 0o755); err != nil {
		return fmt.Errorf("copy mux_launch.sh to virtual SD: %w", err)
	}

	// Copy linux/arm64 Node.js V8 JIT runtime if built so --mode=elm executes at full speed.
	nodeSrc := filepath.Join(repoRoot, ".build", "bin", "node-linux-arm64")
	if _, err := os.Stat(nodeSrc); err == nil {
		nodeDir := filepath.Join(appDir, "bin")
		if err := os.MkdirAll(nodeDir, 0o755); err != nil {
			return fmt.Errorf("create virtual bin dir: %w", err)
		}
		if err := copyFile(nodeSrc, filepath.Join(nodeDir, "node"), 0o755); err != nil {
			return fmt.Errorf("copy node-linux-arm64 to virtual SD: %w", err)
		}
	}

	explicitGame := gamePath != ""
	elmSrc := resolveGamePath(repoRoot, gamePath)
	info, err := os.Stat(elmSrc)
	if err != nil {
		if explicitGame {
			return fmt.Errorf("game bundle %s not found: %w", elmSrc, err)
		}
		return nil
	}
	if info.IsDir() {
		if explicitGame {
			return fmt.Errorf("game bundle %s is a directory, expected elm.js file", elmSrc)
		}
		return nil
	}

	gameDstDir := filepath.Join(appDir, "game")
	if err := os.MkdirAll(gameDstDir, 0o755); err != nil {
		return fmt.Errorf("create virtual game dir: %w", err)
	}
	if err := copyFile(elmSrc, filepath.Join(gameDstDir, "elm.js"), 0o644); err != nil {
		return fmt.Errorf("copy elm.js to virtual SD: %w", err)
	}

	manifestSrc := filepath.Join(filepath.Dir(elmSrc), "manifest.json")
	manifestDst := filepath.Join(gameDstDir, "manifest.json")
	if mInfo, statErr := os.Stat(manifestSrc); statErr == nil && !mInfo.IsDir() {
		if err := copyFile(manifestSrc, manifestDst, 0o644); err != nil {
			return fmt.Errorf("copy manifest.json to virtual SD: %w", err)
		}
	} else {
		_ = os.Remove(manifestDst)
	}
	return nil
}

func resolveGamePath(repoRoot, gamePath string) string {
	if gamePath == "" {
		return filepath.Join(repoRoot, filepath.FromSlash(DefaultGameRelPath))
	}
	if filepath.IsAbs(gamePath) {
		return filepath.Clean(gamePath)
	}
	return filepath.Join(repoRoot, gamePath)
}

// ListVirtualSD returns a sorted snapshot of files and directories inside the virtual SD card.
func ListVirtualSD(sdRoot string) ([]SDEntry, error) {
	if err := EnsureVirtualSD(sdRoot); err != nil {
		return nil, err
	}
	var entries []SDEntry
	err := filepath.WalkDir(sdRoot, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if path == sdRoot {
			return nil
		}
		rel, err := filepath.Rel(sdRoot, path)
		if err != nil {
			return err
		}
		var sz int64
		if !d.IsDir() {
			if info, statErr := d.Info(); statErr == nil {
				sz = info.Size()
			}
		}
		entries = append(entries, SDEntry{
			Path:  filepath.ToSlash(rel),
			IsDir: d.IsDir(),
			Size:  sz,
		})
		return nil
	})
	if err != nil {
		return nil, err
	}
	sort.Slice(entries, func(i, j int) bool {
		return entries[i].Path < entries[j].Path
	})
	return entries, nil
}

// WriteVirtualSysfs mirrors simulated AXP2202 battery/USB/LED and Mini-HDMI state to files
// mounted at /run/sim-sysfs inside Podman/Colima containers.
func WriteVirtualSysfs(sysfsRoot string, hw simproto.HardwareState) error {
	battDir := filepath.Join(sysfsRoot, "axp2202-battery")
	usbDir := filepath.Join(sysfsRoot, "axp2202-usb")
	hdmiDir := filepath.Join(sysfsRoot, "hdmi")
	for _, d := range []string{battDir, usbDir, hdmiDir} {
		if err := os.MkdirAll(d, 0o755); err != nil {
			return err
		}
	}

	charging := "0\n"
	if hw.Charging {
		charging = "1\n"
	}
	hdmi := "0\n"
	if hw.HDMIConnected {
		hdmi = "1\n"
	}
	lowPwr := "0\n"
	if hw.BatteryPct <= 15 && !hw.Charging {
		lowPwr = "1\n"
	}
	workLED := "1\n"
	if hw.Sleep {
		workLED = "0\n"
	}

	files := map[string]string{
		filepath.Join(battDir, "capacity"):   fmt.Sprintf("%d\n", hw.BatteryPct),
		filepath.Join(battDir, "brightness"): fmt.Sprintf("%d\n", hw.Brightness),
		filepath.Join(battDir, "work_led"):   workLED,
		filepath.Join(battDir, "lowpwr_led"): lowPwr,
		filepath.Join(usbDir, "online"):      charging,
		filepath.Join(hdmiDir, "state"):      hdmi,
	}
	for path, val := range files {
		if err := os.WriteFile(path, []byte(val), 0o644); err != nil {
			return err
		}
	}
	return nil
}

func copyFile(src, dst string, mode os.FileMode) error {
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer func() { _ = in.Close() }()

	tmp := dst + ".tmp"
	out, err := os.OpenFile(tmp, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, mode)
	if err != nil {
		return err
	}
	if _, err := io.Copy(out, in); err != nil {
		_ = out.Close()
		_ = os.Remove(tmp)
		return err
	}
	if err := out.Close(); err != nil {
		_ = os.Remove(tmp)
		return err
	}
	return os.Rename(tmp, dst)
}
