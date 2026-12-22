package cartridge

import (
	"crypto/rand"
	"encoding/hex"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"runtime"
	"sort"
	"strings"
	"sync"

	"google.golang.org/protobuf/proto"

	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

const (
	// DefaultDeviceDataDir is the canonical GAYMBOIII data root on RG35XX Pro microSD storage.
	DefaultDeviceDataDir = "/mnt/mmc/MUOS/gaymboiii"
	// DefaultLocalDataDir is the local development data root on macOS/Linux workstations.
	DefaultLocalDataDir = ".build/gaymboiii"
)

// ResolveDataDir returns explicit if non-empty, otherwise DefaultDeviceDataDir on
// RG35XX Pro Linux hardware (/mnt/mmc/MUOS present) or DefaultLocalDataDir elsewhere.
func ResolveDataDir(explicit string) string {
	if s := strings.TrimSpace(explicit); s != "" {
		return s
	}
	if runtime.GOOS == "linux" {
		if _, err := os.Stat("/mnt/mmc/MUOS"); err == nil {
			return DefaultDeviceDataDir
		}
	}
	return DefaultLocalDataDir
}

// Installed represents a verified cartridge installed inside Store.CartridgesDir().
type Installed struct {
	Manifest       *settingspb.CartridgeManifest
	Dir            string
	EntrypointPath string
	CoverPath      string
	SaveDir        string
	TotalBytes     uint64
}

// Store manages installed cartridges, persistent saves, and atomic staging under a dataDir
// (e.g. /mnt/mmc/MUOS/gaymboiii).
type Store struct {
	mu      sync.RWMutex
	dataDir string
}

// OpenStore opens (and initializes directory structure for) a Cartridge Store rooted at dataDir.
func OpenStore(dataDir string) *Store {
	return &Store{dataDir: ResolveDataDir(dataDir)}
}

// DataDir returns the root data directory (e.g. /mnt/mmc/MUOS/gaymboiii).
func (s *Store) DataDir() string { return s.dataDir }

// CartridgesDir returns <dataDir>/cartridges.
func (s *Store) CartridgesDir() string { return filepath.Join(s.dataDir, "cartridges") }

// SavesDir returns <dataDir>/saves.
func (s *Store) SavesDir() string { return filepath.Join(s.dataDir, "saves") }

// ConfigDir returns <dataDir>/config.
func (s *Store) ConfigDir() string { return filepath.Join(s.dataDir, "config") }

// StagingDir returns <dataDir>/staging.
func (s *Store) StagingDir() string { return filepath.Join(s.dataDir, "staging") }

// SaveDirFor returns the isolated save directory <dataDir>/saves/<id> for cartridge id.
func (s *Store) SaveDirFor(id string) string { return filepath.Join(s.SavesDir(), id) }

// CleanStaging removes any abandoned temporary directories left in staging/ by interrupted installs.
func (s *Store) CleanStaging() {
	s.mu.Lock()
	defer s.mu.Unlock()
	entries, err := os.ReadDir(s.StagingDir())
	if err != nil {
		return
	}
	for _, ent := range entries {
		_ = os.RemoveAll(filepath.Join(s.StagingDir(), ent.Name()))
	}
}

// List scans CartridgesDir() for installed cartridges containing a valid cartridge.pb,
// sorted deterministically by (SortWeight, Title, ID).
func (s *Store) List() ([]Installed, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	entries, err := os.ReadDir(s.CartridgesDir())
	if err != nil {
		if os.IsNotExist(err) {
			return nil, nil
		}
		return nil, fmt.Errorf("read cartridges dir %s: %w", s.CartridgesDir(), err)
	}

	out := make([]Installed, 0, len(entries))
	for _, ent := range entries {
		if !ent.IsDir() || strings.HasPrefix(ent.Name(), ".") {
			continue
		}
		inst, ok := s.loadInstalledLocked(filepath.Join(s.CartridgesDir(), ent.Name()))
		if !ok {
			continue
		}
		out = append(out, inst)
	}

	sort.Slice(out, func(i, j int) bool {
		wi, wj := out[i].Manifest.SortWeight, out[j].Manifest.SortWeight
		if wi != wj {
			return wi < wj
		}
		ti := strings.ToLower(out[i].Manifest.Title)
		tj := strings.ToLower(out[j].Manifest.Title)
		if ti != tj {
			return ti < tj
		}
		return out[i].Manifest.Id < out[j].Manifest.Id
	})
	return out, nil
}

// Get returns the installed cartridge with the given ID, if present.
func (s *Store) Get(id string) (Installed, bool, error) {
	if !IsValidID(id) {
		return Installed{}, false, fmt.Errorf("invalid cartridge id %q", id)
	}
	s.mu.RLock()
	defer s.mu.RUnlock()
	inst, ok := s.loadInstalledLocked(filepath.Join(s.CartridgesDir(), id))
	return inst, ok, nil
}

func (s *Store) loadInstalledLocked(dir string) (Installed, bool) {
	raw, err := os.ReadFile(filepath.Join(dir, ManifestFilename))
	if err != nil {
		return Installed{}, false
	}
	m := &settingspb.CartridgeManifest{}
	if err := proto.Unmarshal(raw, m); err != nil {
		return Installed{}, false
	}
	if err := ValidateManifest(m); err != nil {
		return Installed{}, false
	}
	entryPath := filepath.Join(dir, filepath.FromSlash(m.Entrypoint))
	if info, err := os.Stat(entryPath); err != nil || info.IsDir() {
		return Installed{}, false
	}
	coverPath := filepath.Join(dir, filepath.FromSlash(m.CoverPath))
	var total uint64
	for _, f := range m.Files {
		total += f.SizeBytes
	}
	return Installed{
		Manifest:       m,
		Dir:            dir,
		EntrypointPath: entryPath,
		CoverPath:      coverPath,
		SaveDir:        s.SaveDirFor(m.Id),
		TotalBytes:     total,
	}, true
}

// InstallArchive extracts, verifies (Ed25519 signature + every file SHA-256), and atomically
// installs a .gbcart.tar.gz archive into CartridgesDir()/<id>/ without touching SavesDir()/<id>/.
func (s *Store) InstallArchive(r io.Reader, keyring Keyring, opts VerifyOptions) (Installed, *settingspb.TrustedPublisher, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	if err := os.MkdirAll(s.CartridgesDir(), 0o755); err != nil {
		return Installed{}, nil, fmt.Errorf("create cartridges dir: %w", err)
	}
	if err := os.MkdirAll(s.StagingDir(), 0o755); err != nil {
		return Installed{}, nil, fmt.Errorf("create staging dir: %w", err)
	}

	stageDir := filepath.Join(s.StagingDir(), "install-"+randSuffix())
	cleanupStage := true
	defer func() {
		if cleanupStage {
			_ = os.RemoveAll(stageDir)
		}
	}()

	manifest, pub, err := ExtractAndVerify(r, stageDir, keyring, opts)
	if err != nil {
		return Installed{}, nil, err
	}

	targetDir := filepath.Join(s.CartridgesDir(), manifest.Id)
	backupDir := filepath.Join(s.StagingDir(), "old-"+manifest.Id+"-"+randSuffix())

	hadPrev := false
	if _, err := os.Stat(targetDir); err == nil {
		if err := os.Rename(targetDir, backupDir); err != nil {
			return Installed{}, nil, fmt.Errorf("move previous cartridge aside: %w", err)
		}
		hadPrev = true
	}

	if err := os.Rename(stageDir, targetDir); err != nil {
		if hadPrev {
			_ = os.Rename(backupDir, targetDir)
		}
		return Installed{}, nil, fmt.Errorf("activate staged cartridge %s: %w", manifest.Id, err)
	}
	cleanupStage = false

	if hadPrev {
		_ = os.RemoveAll(backupDir)
	}

	inst, ok := s.loadInstalledLocked(targetDir)
	if !ok {
		return Installed{}, nil, fmt.Errorf("reload installed cartridge %s failed", manifest.Id)
	}
	return inst, pub, nil
}

// InstallArchiveFile opens archivePath and installs it through InstallArchive.
func (s *Store) InstallArchiveFile(archivePath string, keyring Keyring, opts VerifyOptions) (Installed, *settingspb.TrustedPublisher, error) {
	f, err := os.Open(archivePath)
	if err != nil {
		return Installed{}, nil, fmt.Errorf("open cartridge archive %s: %w", archivePath, err)
	}
	defer func() { _ = f.Close() }()
	return s.InstallArchive(f, keyring, opts)
}

// Uninstall removes CartridgesDir()/<id>. Persistent save data in SavesDir()/<id> is preserved
// unless deleteSaves is true.
func (s *Store) Uninstall(id string, deleteSaves bool) error {
	if !IsValidID(id) {
		return fmt.Errorf("invalid cartridge id %q", id)
	}
	s.mu.Lock()
	defer s.mu.Unlock()

	targetDir := filepath.Join(s.CartridgesDir(), id)
	if _, err := os.Stat(targetDir); err != nil {
		if os.IsNotExist(err) {
			return fmt.Errorf("cartridge %q is not installed", id)
		}
		return err
	}
	if err := os.RemoveAll(targetDir); err != nil {
		return fmt.Errorf("remove cartridge %q: %w", id, err)
	}
	if deleteSaves {
		if err := os.RemoveAll(s.SaveDirFor(id)); err != nil {
			return fmt.Errorf("remove saves for %q: %w", id, err)
		}
	}
	return nil
}

func randSuffix() string {
	b := make([]byte, 6)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}
