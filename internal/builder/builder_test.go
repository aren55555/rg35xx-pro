package builder

import (
	"bytes"
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/aren55555/rg35xx-pro/internal/config"
)

type fakeBuildRunner struct {
	calls []string
}

func (f *fakeBuildRunner) RunInDir(_ context.Context, _ string, name string, args ...string) ([]byte, error) {
	f.calls = append(f.calls, name+" "+strings.Join(args, " "))
	switch name {
	case "git":
		if len(args) > 0 && args[0] == "rev-parse" {
			return []byte("deadbeef1234567890abcdef1234567890abcdef\n"), nil
		}
		return nil, nil
	case "elm":
		for _, a := range args {
			if outPath, ok := strings.CutPrefix(a, "--output="); ok {
				if err := os.WriteFile(outPath, []byte("var Elm = {};"), 0o644); err != nil {
					return nil, err
				}
			}
		}
		return []byte("Success! Compiled 1 module.\n"), nil
	default:
		return nil, nil
	}
}

func TestBuildAllEmitsBundleAndManifest(t *testing.T) {
	tmp := t.TempDir()
	reposDir := filepath.Join(tmp, "repos")
	outDir := filepath.Join(tmp, "games")

	// Pretend repo is already cloned.
	if err := os.MkdirAll(filepath.Join(reposDir, "mount-diablo", ".git"), 0o755); err != nil {
		t.Fatal(err)
	}

	runner := &fakeBuildRunner{}
	b := &Builder{Runner: runner, Out: &bytes.Buffer{}}
	cfg := config.GamesConfig{
		Games: []config.GameSpec{
			{
				ID:         "mount-diablo",
				Title:      "Mount Diablo",
				Repo:       "https://github.com/aren55555/diablo-game.git",
				Ref:        "main",
				Runtime:    "elm-canvas-v1",
				Entrypoint: "elm.js",
				Enabled:    true,
			},
			{
				ID:         "disabled-game",
				Title:      "Disabled",
				Repo:       "https://github.com/aren55555/other.git",
				Ref:        "main",
				Runtime:    "elm-canvas-v1",
				Entrypoint: "elm.js",
				Enabled:    false,
			},
		},
	}

	manifests, err := b.BuildAll(context.Background(), cfg, Options{
		ReposDir: reposDir,
		OutDir:   outDir,
		Offline:  true,
	})
	if err != nil {
		t.Fatalf("BuildAll failed: %v", err)
	}
	if len(manifests) != 1 {
		t.Fatalf("got %d manifests, want 1", len(manifests))
	}
	m := manifests[0]
	if m.ID != "mount-diablo" || m.Commit != "deadbeef1234567890abcdef1234567890abcdef" || len(m.SHA256) != 64 {
		t.Errorf("unexpected manifest: %+v", m)
	}

	raw, err := os.ReadFile(filepath.Join(outDir, "mount-diablo", "manifest.json"))
	if err != nil {
		t.Fatalf("read manifest.json: %v", err)
	}
	var decoded Manifest
	if err := json.Unmarshal(raw, &decoded); err != nil {
		t.Fatalf("unmarshal manifest.json: %v", err)
	}
	if decoded != m {
		t.Errorf("decoded manifest %+v != returned %+v", decoded, m)
	}
}
