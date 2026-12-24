// Package builder fetches and compiles configured Elm games into playable bundles.
package builder

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"

	"github.com/aren55555/rg35xx-pro/internal/cartridge"
	"github.com/aren55555/rg35xx-pro/internal/config"
)

// Runner executes external commands inside a specific working directory.
type Runner interface {
	RunInDir(ctx context.Context, dir, name string, args ...string) ([]byte, error)
}

// ExecRunner invokes real OS commands via os/exec.
type ExecRunner struct{}

// RunInDir executes name with args inside dir and returns combined output on error.
func (ExecRunner) RunInDir(ctx context.Context, dir, name string, args ...string) ([]byte, error) {
	cmd := exec.CommandContext(ctx, name, args...)
	if dir != "" {
		cmd.Dir = dir
	}
	out, err := cmd.CombinedOutput()
	if err != nil {
		return out, fmt.Errorf("run %s %v (dir=%s): %w\n%s", name, args, dir, err, strings.TrimSpace(string(out)))
	}
	return out, nil
}

// Options configures repository syncing and game output paths.
type Options struct {
	ReposDir string
	OutDir   string
	Offline  bool
}

// Manifest is emitted alongside each built game bundle under .build/games/<id>/manifest.json.
type Manifest struct {
	ID         string `json:"id"`
	Title      string `json:"title"`
	Repo       string `json:"repo"`
	Ref        string `json:"ref"`
	Commit     string `json:"commit"`
	Runtime    string `json:"runtime"`
	Entrypoint string `json:"entrypoint"`
	SHA256     string `json:"sha256"`
	SizeBytes  int64  `json:"size_bytes"`
}

// Builder fetches and builds games declared in config/games.toml.
type Builder struct {
	Runner Runner
	Out    io.Writer
}

// BuildAll builds every enabled game in cfg and writes manifests to opts.OutDir.
func (b *Builder) BuildAll(ctx context.Context, cfg config.GamesConfig, opts Options) ([]Manifest, error) {
	if opts.ReposDir == "" {
		opts.ReposDir = filepath.Join(".build", "repos")
	}
	if opts.OutDir == "" {
		opts.OutDir = filepath.Join(".build", "games")
	}

	runner := b.Runner
	if runner == nil {
		runner = ExecRunner{}
	}
	out := b.Out
	if out == nil {
		out = io.Discard
	}

	enabled := cfg.EnabledGames()
	if len(enabled) == 0 {
		return nil, fmt.Errorf("no enabled games in config")
	}

	manifests := make([]Manifest, 0, len(enabled))
	for _, game := range enabled {
		m, err := b.buildOne(ctx, runner, out, game, opts)
		if err != nil {
			return nil, fmt.Errorf("build game %s: %w", game.ID, err)
		}
		manifests = append(manifests, m)
	}
	return manifests, nil
}

func (b *Builder) buildOne(ctx context.Context, runner Runner, out io.Writer, game config.GameSpec, opts Options) (Manifest, error) {
	outGameDir, err := filepath.Abs(filepath.Join(opts.OutDir, game.ID))
	if err != nil {
		return Manifest{}, err
	}
	if err := os.MkdirAll(outGameDir, 0o755); err != nil {
		return Manifest{}, fmt.Errorf("create game output dir: %w", err)
	}

	var (
		srcDir    string
		commitSHA string
	)
	if strings.TrimSpace(game.Path) != "" {
		srcDir, err = filepath.Abs(game.Path)
		if err != nil {
			return Manifest{}, err
		}
		if info, statErr := os.Stat(srcDir); statErr != nil || !info.IsDir() {
			return Manifest{}, fmt.Errorf("local game path %s not found", srcDir)
		}
		_, _ = fmt.Fprintf(out, "Using local game source %s\n", srcDir)
		if commitOut, gitErr := runner.RunInDir(ctx, srcDir, "git", "rev-parse", "HEAD"); gitErr == nil {
			commitSHA = strings.TrimSpace(string(commitOut))
		}
		if commitSHA == "" {
			commitSHA = "local"
		}
	} else {
		srcDir, err = filepath.Abs(filepath.Join(opts.ReposDir, game.ID))
		if err != nil {
			return Manifest{}, err
		}
		if err := os.MkdirAll(filepath.Dir(srcDir), 0o755); err != nil {
			return Manifest{}, fmt.Errorf("create repos dir: %w", err)
		}
		if err := syncRepo(ctx, runner, out, game, srcDir, opts.Offline); err != nil {
			return Manifest{}, err
		}
		commitOut, err := runner.RunInDir(ctx, srcDir, "git", "rev-parse", "HEAD")
		if err != nil {
			return Manifest{}, fmt.Errorf("read HEAD commit: %w", err)
		}
		commitSHA = strings.TrimSpace(string(commitOut))
	}

	entryOut := filepath.Join(outGameDir, game.Entrypoint)
	if err := os.MkdirAll(filepath.Dir(entryOut), 0o755); err != nil {
		return Manifest{}, fmt.Errorf("create entrypoint dir: %w", err)
	}

	switch game.Runtime {
	case "elm-canvas-v1":
		_, _ = fmt.Fprintf(out, "Compiling %s (Elm --optimize) -> %s\n", game.ID, entryOut)
		elmBin := resolveElmBinary()
		if _, err := runner.RunInDir(ctx, srcDir, elmBin, "make", "src/Main.elm", "--optimize", "--output="+entryOut); err != nil {
			return Manifest{}, err
		}
	case "wasm-canvas-v1":
		_, _ = fmt.Fprintf(out, "Compiling %s (Roc wasm32 --opt=speed) -> %s\n", game.ID, entryOut)
		rocBin := resolveRocBinary()
		if _, err := runner.RunInDir(ctx, srcDir, rocBin, "build", "--target=wasm32", "--opt=speed", "--wasm-stack-size=262144", "src/main.roc", "--output="+entryOut); err != nil {
			return Manifest{}, err
		}
	default:
		return Manifest{}, fmt.Errorf("unsupported game runtime %q", game.Runtime)
	}

	sum, size, err := hashFile(entryOut)
	if err != nil {
		return Manifest{}, err
	}

	repoLabel := game.Repo
	if repoLabel == "" {
		repoLabel = game.Path
	}
	m := Manifest{
		ID:         game.ID,
		Title:      game.Title,
		Repo:       repoLabel,
		Ref:        game.Ref,
		Commit:     commitSHA,
		Runtime:    game.Runtime,
		Entrypoint: game.Entrypoint,
		SHA256:     sum,
		SizeBytes:  size,
	}

	manifestBytes, err := json.MarshalIndent(m, "", "  ")
	if err != nil {
		return Manifest{}, err
	}
	manifestBytes = append(manifestBytes, '\n')
	manifestPath := filepath.Join(outGameDir, "manifest.json")
	if err := os.WriteFile(manifestPath, manifestBytes, 0o644); err != nil {
		return Manifest{}, fmt.Errorf("write manifest %s: %w", manifestPath, err)
	}

	// Copy cover.png alongside built output if present in game source or config/overrides/<id>/.
	if coverSrc := firstExistingFile(
		filepath.Join(srcDir, "cover.png"),
		filepath.Join("config", "overrides", game.ID, "cover.png"),
	); coverSrc != "" {
		if raw, err := os.ReadFile(coverSrc); err == nil {
			_ = os.WriteFile(filepath.Join(outGameDir, "cover.png"), raw, 0o644)
		}
	}

	// Copy any declared [build].assets from cartridge.toml into .build/games/<id>/ for local runs & tests.
	if spec, err := cartridge.LoadSpec(filepath.Join(srcDir, "cartridge.toml")); err == nil {
		for _, pattern := range spec.Build.Assets {
			matches, globErr := filepath.Glob(filepath.Join(srcDir, filepath.FromSlash(pattern)))
			if globErr != nil {
				continue
			}
			for _, m := range matches {
				info, statErr := os.Stat(m)
				if statErr != nil || info.IsDir() {
					continue
				}
				rel, relErr := filepath.Rel(srcDir, m)
				if relErr != nil {
					continue
				}
				dst := filepath.Join(outGameDir, rel)
				if mkErr := os.MkdirAll(filepath.Dir(dst), 0o755); mkErr != nil {
					continue
				}
				if raw, readErr := os.ReadFile(m); readErr == nil {
					_ = os.WriteFile(dst, raw, 0o644)
				}
			}
		}
	}

	_, _ = fmt.Fprintf(out, "Built %s (%s, %d bytes, sha256=%s...)\n", game.ID, commitSHA[:min(8, len(commitSHA))], size, sum[:12])
	return m, nil
}

func syncRepo(ctx context.Context, runner Runner, out io.Writer, game config.GameSpec, repoDir string, offline bool) error {
	if _, err := os.Stat(filepath.Join(repoDir, ".git")); os.IsNotExist(err) {
		if offline {
			return fmt.Errorf("repo not present at %s and --offline is set", repoDir)
		}
		_, _ = fmt.Fprintf(out, "Cloning %s (%s) -> %s\n", game.Repo, game.Ref, repoDir)
		if _, err := runner.RunInDir(ctx, "", "git", "clone", "--depth", "1", "--branch", game.Ref, game.Repo, repoDir); err != nil {
			// Fallback when ref is a commit SHA rather than a branch/tag.
			if _, err2 := runner.RunInDir(ctx, "", "git", "clone", game.Repo, repoDir); err2 != nil {
				return err2
			}
			if _, err3 := runner.RunInDir(ctx, repoDir, "git", "checkout", "--detach", game.Ref); err3 != nil {
				return err3
			}
		}
		return nil
	}

	if offline {
		_, _ = fmt.Fprintf(out, "Using cached repo %s (offline)\n", repoDir)
		return nil
	}

	_, _ = fmt.Fprintf(out, "Updating %s to %s\n", game.ID, game.Ref)
	if _, err := runner.RunInDir(ctx, repoDir, "git", "fetch", "--depth", "1", "origin", game.Ref); err != nil {
		return err
	}
	if _, err := runner.RunInDir(ctx, repoDir, "git", "checkout", "--detach", "FETCH_HEAD"); err != nil {
		return err
	}
	return nil
}

func hashFile(p string) (string, int64, error) {
	f, err := os.Open(p)
	if err != nil {
		return "", 0, fmt.Errorf("open built artifact %s: %w", p, err)
	}
	defer func() { _ = f.Close() }()

	h := sha256.New()
	n, err := io.Copy(h, f)
	if err != nil {
		return "", 0, fmt.Errorf("hash built artifact %s: %w", p, err)
	}
	return hex.EncodeToString(h.Sum(nil)), n, nil
}

// resolveElmBinary works around a @lydell/elm + mise npm-shim issue on Linux where
// @lydell/elm replaces its JS launcher with the native static ELF binary on first run,
// causing npm's `node bin/elm` shim to fail on subsequent invocations.
func resolveElmBinary() string {
	elmPath, err := exec.LookPath("elm")
	if err != nil {
		return "elm"
	}
	binDir := filepath.Dir(elmPath)
	patterns := []string{
		filepath.Join(binDir, "..", ".mise", "@lydell+elm*", "node_modules", "@lydell", "elm", "bin", "elm"),
		filepath.Join(binDir, "..", "@lydell", "elm", "bin", "elm"),
	}
	for _, pat := range patterns {
		matches, err := filepath.Glob(pat)
		if err != nil {
			continue
		}
		for _, cand := range matches {
			if isELFBinary(cand) {
				return cand
			}
		}
	}
	return "elm"
}

func resolveRocBinary() string {
	if env := strings.TrimSpace(os.Getenv("ROC_BIN")); env != "" {
		return env
	}
	if p, err := exec.LookPath("roc"); err == nil {
		return p
	}
	for _, pat := range []string{
		filepath.Join(".build", "tools", "roc-*", "*", "roc"),
		filepath.Join(".build", "tools", "roc-*", "roc"),
	} {
		if matches, err := filepath.Glob(pat); err == nil && len(matches) > 0 {
			if abs, absErr := filepath.Abs(matches[len(matches)-1]); absErr == nil {
				return abs
			}
			return matches[len(matches)-1]
		}
	}
	return "roc"
}

func isELFBinary(p string) bool {
	f, err := os.Open(p)
	if err != nil {
		return false
	}
	defer func() { _ = f.Close() }()
	var magic [4]byte
	n, err := f.Read(magic[:])
	return err == nil && n == 4 && magic == [4]byte{0x7f, 'E', 'L', 'F'}
}
