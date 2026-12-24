package wasmhost

import (
	"strings"
	"testing"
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
