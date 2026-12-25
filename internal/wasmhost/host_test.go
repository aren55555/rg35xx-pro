package wasmhost

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/aren55555/rg35xx-pro/internal/elmhost"
)

func TestSandboxRejectsUnauthorizedImports(t *testing.T) {
	// Minimal valid WASM module trying to import wasi_snapshot_preview1.fd_write.
	rogueWasm := []byte{
		0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00,
		// Type section: () -> ()
		0x01, 0x04, 0x01, 0x60, 0x00, 0x00,
		// Import section: "wasi_snapshot_preview1"."fd_write" func 0
		0x02, 0x23, 0x01,
		0x16, 'w', 'a', 's', 'i', '_', 's', 'n', 'a', 'p', 's', 'h', 'o', 't', '_', 'p', 'r', 'e', 'v', 'i', 'e', 'w', '1',
		0x08, 'f', 'd', '_', 'w', 'r', 'i', 't', 'e',
		0x00, 0x00,
	}
	_, err := New(rogueWasm, Config{})
	if err == nil {
		t.Fatal("expected wazero sandbox to reject cartridge importing wasi_snapshot_preview1")
	}
	if !strings.Contains(err.Error(), "wasi_snapshot_preview1") {
		t.Fatalf("unexpected error for rogue import: %v", err)
	}
}

func TestThemeIDMapping(t *testing.T) {
	cases := map[string]uint32{
		"purple":  0,
		"":        0,
		"ruby":    1,
		"teal":    2,
		"stealth": 3,
		"forest":  4,
	}
	for name, want := range cases {
		if got := ThemeID(name); got != want {
			t.Errorf("ThemeID(%q) = %d, want %d", name, got, want)
		}
	}
}

func TestSaveStateRoundTripAndSandboxLimits(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "star-catcher", "game.wasm")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("star-catcher game.wasm not found at %s", bundle)
	}

	hasText := func(f elmhost.Frame, needle string) bool {
		for _, d := range f.Draws {
			if d.Kind == elmhost.CmdText && strings.Contains(d.Str, needle) {
				return true
			}
		}
		return false
	}

	// 1. Short save (<= 11 bytes: inline small RocStr path in host.c)
	hShort, err := NewFromFile(bundle, Config{Seed: 1, InitialState: "best=7"})
	if err != nil {
		t.Fatalf("NewFromFile short save: %v", err)
	}
	fShort, err := hShort.Step(16.666)
	if err != nil {
		t.Fatalf("Step short save: %v", err)
	}
	if !hasText(fShort, "BEST 7") {
		t.Fatalf("expected inline short save to restore BEST 7")
	}
	hShort.Close()

	// 2. Long save (>= 12 bytes: heap-allocated RocStr path in host.c) + atomic disk persistence
	saveDir := t.TempDir()
	longPayload := "note=padding_over_11_bytes_for_heap_roc_str\nbest=420\n"
	if err := os.WriteFile(filepath.Join(saveDir, "state.txt"), []byte(longPayload), 0o644); err != nil {
		t.Fatal(err)
	}
	hLong, err := NewFromFile(bundle, Config{Seed: 1, SaveDir: saveDir})
	if err != nil {
		t.Fatalf("NewFromFile long save: %v", err)
	}
	fLong, err := hLong.Step(16.666)
	if err != nil {
		t.Fatalf("Step long save: %v", err)
	}
	if !hasText(fLong, "BEST 420") {
		t.Fatalf("expected heap-allocated save to restore BEST 420")
	}
	// Stepping emits canonical `best=420`, which should overwrite state.txt atomically on Close().
	if hLong.SavedState() != "best=420" {
		t.Fatalf("expected canonical SavedState() = %q, got %q", "best=420", hLong.SavedState())
	}
	// Memory soak over 300 frames with active save callback
	_, _, memBefore := hLong.AllocStats()
	for range 300 {
		if _, err := hLong.Step(16.666); err != nil {
			t.Fatalf("soak step: %v", err)
		}
	}
	_, _, memAfter := hLong.AllocStats()
	if memAfter > memBefore+256*1024 {
		t.Fatalf("WASM memory grew unexpectedly with save_state active: %d -> %d", memBefore, memAfter)
	}
	hLong.Close()

	// Verify atomic file on disk persisted cleanly and no .tmp leftover remains.
	onDisk, err := os.ReadFile(filepath.Join(saveDir, "state.txt"))
	if err != nil {
		t.Fatalf("read persisted state.txt: %v", err)
	}
	if string(onDisk) != "best=420" {
		t.Fatalf("persisted state.txt = %q, want %q", string(onDisk), "best=420")
	}
	if _, err := os.Stat(filepath.Join(saveDir, "state.txt.tmp")); !os.IsNotExist(err) {
		t.Fatalf("expected no stale state.txt.tmp file, got err=%v", err)
	}

	// 3. Reboot a fresh Host from the same SaveDir -> restores BEST 420!
	hReboot, err := NewFromFile(bundle, Config{Seed: 2, SaveDir: saveDir})
	if err != nil {
		t.Fatalf("NewFromFile reboot: %v", err)
	}
	defer hReboot.Close()
	fReboot, err := hReboot.Step(16.666)
	if err != nil {
		t.Fatalf("Step reboot: %v", err)
	}
	if !hasText(fReboot, "BEST 420") {
		t.Fatalf("expected rebooted cartridge to restore BEST 420 from SaveDir")
	}
}
