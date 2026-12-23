package builder

import (
	"crypto/ed25519"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"

	"github.com/aren55555/rg35xx-pro/internal/cartridge"
	"github.com/aren55555/rg35xx-pro/internal/config"
)

// PackOptions configures packing built games into signed .gbcart.tar.gz cartridges.
type PackOptions struct {
	ConfigDir   string // e.g. "config" (used to locate config/overrides/<id>/)
	GamesDir    string // e.g. ".build/games" (built entrypoints + manifest.json)
	ReposDir    string // e.g. ".build/repos" (cached external repos)
	OutDir      string // e.g. ".build/cartridges"
	OnlyID      string // optional: pack only this single game ID
	PublisherID string
	PrivateKey  ed25519.PrivateKey
	Out         io.Writer
}

// PackedCartridge summarizes one packed .gbcart.tar.gz artifact.
type PackedCartridge struct {
	ID          string
	Title       string
	Version     string
	ArchivePath string
	Digest      cartridge.ArchiveDigest
}

// PackCartridges packages built games from cfg into signed .gbcart.tar.gz files.
func PackCartridges(cfg config.GamesConfig, opts PackOptions) ([]PackedCartridge, error) {
	if opts.ConfigDir == "" {
		opts.ConfigDir = "config"
	}
	if opts.GamesDir == "" {
		opts.GamesDir = filepath.Join(".build", "games")
	}
	if opts.ReposDir == "" {
		opts.ReposDir = filepath.Join(".build", "repos")
	}
	if opts.OutDir == "" {
		opts.OutDir = filepath.Join(".build", "cartridges")
	}
	out := opts.Out
	if out == nil {
		out = io.Discard
	}

	var targets []config.GameSpec
	for _, g := range cfg.EnabledGames() {
		if opts.OnlyID != "" && g.ID != opts.OnlyID {
			continue
		}
		targets = append(targets, g)
	}
	if len(targets) == 0 {
		if opts.OnlyID != "" {
			return nil, fmt.Errorf("enabled game %q not found in games.toml", opts.OnlyID)
		}
		return nil, fmt.Errorf("no enabled games to pack")
	}

	results := make([]PackedCartridge, 0, len(targets))
	for _, g := range targets {
		res, err := packOneGame(g, opts, out)
		if err != nil {
			return nil, fmt.Errorf("pack cartridge %s: %w", g.ID, err)
		}
		results = append(results, res)
	}
	return results, nil
}

func packOneGame(g config.GameSpec, opts PackOptions, out io.Writer) (PackedCartridge, error) {
	builtDir := filepath.Join(opts.GamesDir, g.ID)
	overrideDir := filepath.Join(opts.ConfigDir, "overrides", g.ID)
	srcDir := g.Path
	if strings.TrimSpace(srcDir) == "" {
		srcDir = filepath.Join(opts.ReposDir, g.ID)
	}

	spec, specDir, err := loadGameCartridgeSpec(g, srcDir, overrideDir)
	if err != nil {
		return PackedCartridge{}, err
	}

	entryDisk := filepath.Join(builtDir, filepath.FromSlash(spec.Entrypoint))
	if info, err := os.Stat(entryDisk); err != nil || info.IsDir() {
		return PackedCartridge{}, fmt.Errorf("built entrypoint %s not found (run 'just build-games' first)", entryDisk)
	}

	coverRel := spec.Cover
	if coverRel == "" {
		coverRel = cartridge.DefaultCoverPath
	}
	coverDisk := firstExistingFile(
		filepath.Join(specDir, filepath.FromSlash(coverRel)),
		filepath.Join(srcDir, filepath.FromSlash(coverRel)),
		filepath.Join(overrideDir, filepath.FromSlash(coverRel)),
		filepath.Join(builtDir, filepath.FromSlash(coverRel)),
	)
	if coverDisk == "" {
		return PackedCartridge{}, fmt.Errorf("cover image %q not found in %s, %s, or %s", coverRel, specDir, srcDir, overrideDir)
	}

	files := []cartridge.PayloadFile{
		{
			RelPath:    spec.Entrypoint,
			DiskPath:   entryDisk,
			Executable: spec.Runtime == "native-arm64",
		},
		{
			RelPath:  coverRel,
			DiskPath: coverDisk,
		},
	}

	// Collect optional declared build assets relative to srcDir (or specDir).
	assetBase := srcDir
	if info, err := os.Stat(assetBase); err != nil || !info.IsDir() {
		assetBase = specDir
	}
	for _, pattern := range spec.Build.Assets {
		matches, err := filepath.Glob(filepath.Join(assetBase, filepath.FromSlash(pattern)))
		if err != nil {
			return PackedCartridge{}, fmt.Errorf("glob asset %q: %w", pattern, err)
		}
		for _, m := range matches {
			info, err := os.Stat(m)
			if err != nil || info.IsDir() {
				continue
			}
			rel, err := filepath.Rel(assetBase, m)
			if err != nil {
				return PackedCartridge{}, err
			}
			files = append(files, cartridge.PayloadFile{
				RelPath:  filepath.ToSlash(rel),
				DiskPath: m,
			})
		}
	}

	// Read optional build provenance from built manifest.json if present.
	sourceRepo := g.Repo
	if sourceRepo == "" {
		sourceRepo = g.Path
	}
	sourceCommit := ""
	if raw, err := os.ReadFile(filepath.Join(builtDir, "manifest.json")); err == nil {
		var bm Manifest
		if json.Unmarshal(raw, &bm) == nil {
			if bm.Commit != "" {
				sourceCommit = bm.Commit
			}
			if bm.Repo != "" {
				sourceRepo = bm.Repo
			}
		}
	}

	arcName := fmt.Sprintf("%s-%s.gbcart.tar.gz", spec.ID, spec.Version)
	arcPath := filepath.Join(opts.OutDir, arcName)

	manifest, digest, err := cartridge.Pack(cartridge.PackOptions{
		Spec:         spec,
		Files:        files,
		PublisherID:  opts.PublisherID,
		PrivateKey:   opts.PrivateKey,
		SourceRepo:   sourceRepo,
		SourceCommit: sourceCommit,
	}, arcPath)
	if err != nil {
		return PackedCartridge{}, err
	}

	_, _ = fmt.Fprintf(out, "Packed %s v%s -> %s (%d bytes, sha256=%s...)\n",
		manifest.Id, manifest.Version, arcPath, digest.SizeBytes, digest.SHA256[:12])

	return PackedCartridge{
		ID:          manifest.Id,
		Title:       manifest.Title,
		Version:     manifest.Version,
		ArchivePath: arcPath,
		Digest:      digest,
	}, nil
}

func loadGameCartridgeSpec(g config.GameSpec, srcDir, overrideDir string) (cartridge.Spec, string, error) {
	for _, dir := range []string{srcDir, overrideDir} {
		if dir == "" {
			continue
		}
		candidate := filepath.Join(dir, "cartridge.toml")
		if _, err := os.Stat(candidate); err == nil {
			spec, err := cartridge.LoadSpec(candidate)
			return spec, dir, err
		}
	}
	// Synthesize fallback spec from games.toml if no cartridge.toml exists yet.
	spec := cartridge.Spec{
		ID:          g.ID,
		Title:       g.Title,
		Version:     "0.1.0",
		VersionCode: 1,
		ESRBRating:  "RP",
		Runtime:     g.Runtime,
		MinOSAPI:    cartridge.CurrentOSAPI,
		Entrypoint:  g.Entrypoint,
		Cover:       cartridge.DefaultCoverPath,
	}
	return spec, srcDir, spec.Validate()
}

func firstExistingFile(paths ...string) string {
	for _, p := range paths {
		if p == "" {
			continue
		}
		if info, err := os.Stat(p); err == nil && info.Mode().IsRegular() {
			return p
		}
	}
	return ""
}
