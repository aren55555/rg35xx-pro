package main

import (
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"sync"

	"github.com/aren55555/rg35xx-pro/internal/artwork"
)

// themeStore manages the active GAYMBOIII system colorway, persists it across reboots,
// and coalesces background re-rendering of /mnt/boot/bootlogo.bmp and muOS shutdown/reboot
// PNG splashes so switching colorways in the OS Menu re-themes the entire handheld smoothly.
type themeStore struct {
	mu           sync.RWMutex
	pal          artwork.ThemePalette
	statePath    string
	bootLogoPath string
	themeImgDir  string
	syncSplashes bool

	pendingMu  sync.Mutex
	pendingID  artwork.ThemeID
	hasPending bool
	applyCh    chan struct{}
	stopCh     chan struct{}
	doneCh     chan struct{}
	closeOnce  sync.Once
}

func newThemeStore() *themeStore {
	return newThemeStoreForDataDir("")
}

func newThemeStoreForDataDir(dataDir string) *themeStore {
	s := &themeStore{
		pal:     artwork.ThemeByID(artwork.ThemePurple),
		applyCh: make(chan struct{}, 1),
		stopCh:  make(chan struct{}),
		doneCh:  make(chan struct{}),
	}

	const legacyThemePath = "/mnt/mmc/MUOS/config/gaymboiii-theme.txt"
	if dataDir != "" {
		s.statePath = filepath.Join(dataDir, "config", "theme.txt")
	}

	if runtime.GOOS == "linux" {
		if _, err := os.Stat("/mnt/mmc/MUOS"); err == nil {
			if s.statePath == "" {
				s.statePath = "/mnt/mmc/MUOS/gaymboiii/config/theme.txt"
			}
			s.bootLogoPath = "/mnt/boot/bootlogo.bmp"
			activeTheme := "MustardOS"
			if raw, err := os.ReadFile("/opt/muos/config/theme/active"); err == nil {
				if trimmed := strings.TrimSpace(string(raw)); trimmed != "" {
					activeTheme = trimmed
				}
			}
			s.themeImgDir = filepath.Join("/mnt/mmc/MUOS/theme", activeTheme, "640x480", "image")
			s.syncSplashes = true
		}
	}

	if s.statePath != "" {
		if raw, err := os.ReadFile(s.statePath); err == nil {
			s.pal = artwork.ThemeByID(artwork.ThemeID(strings.TrimSpace(string(raw))))
		} else if runtime.GOOS == "linux" {
			if legacyRaw, lerr := os.ReadFile(legacyThemePath); lerr == nil {
				s.pal = artwork.ThemeByID(artwork.ThemeID(strings.TrimSpace(string(legacyRaw))))
			}
		}
	}

	go s.applyLoop()
	return s
}

func (s *themeStore) Palette() artwork.ThemePalette {
	if s == nil {
		return artwork.ThemeByID(artwork.ThemePurple)
	}
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.pal
}

func (s *themeStore) Set(id artwork.ThemeID) artwork.ThemePalette {
	pal := artwork.ThemeByID(id)
	s.mu.Lock()
	s.pal = pal
	s.mu.Unlock()

	s.pendingMu.Lock()
	s.pendingID = pal.ID
	s.hasPending = true
	s.pendingMu.Unlock()
	select {
	case s.applyCh <- struct{}{}:
	default:
	}
	return pal
}

func (s *themeStore) Step(delta int) artwork.ThemePalette {
	cur := s.Palette().ID
	next := artwork.StepTheme(cur, delta)
	return s.Set(next.ID)
}

func (s *themeStore) Close() {
	if s == nil {
		return
	}
	s.closeOnce.Do(func() {
		close(s.stopCh)
		<-s.doneCh
	})
}

func (s *themeStore) applyLoop() {
	defer close(s.doneCh)
	for {
		select {
		case <-s.stopCh:
			s.flushPending()
			return
		case <-s.applyCh:
			s.flushPending()
		}
	}
}

func (s *themeStore) flushPending() {
	for {
		s.pendingMu.Lock()
		if !s.hasPending {
			s.pendingMu.Unlock()
			return
		}
		id := s.pendingID
		s.hasPending = false
		s.pendingMu.Unlock()

		s.persistAndSyncSplashes(id)
	}
}

func (s *themeStore) persistAndSyncSplashes(id artwork.ThemeID) {
	if s.statePath != "" {
		if err := os.MkdirAll(filepath.Dir(s.statePath), 0o755); err == nil {
			_ = writeFileAtomic(s.statePath, []byte(string(id)+"\n"), 0o644)
		}
	}
	if !s.syncSplashes {
		return
	}

	// Render and atomically install matching 640x480 Silkscreen boot, shutdown, and reboot splashes.
	if s.bootLogoPath != "" {
		if _, err := os.Stat(filepath.Dir(s.bootLogoPath)); err == nil {
			if bmp, err := artwork.RenderBootLogoBMP(artwork.BootLogoOptions{
				Title:    "GaymBoiii",
				Subtitle: "BOOTING...",
				Theme:    id,
			}); err == nil {
				_ = writeFileAtomic(s.bootLogoPath, bmp, 0o644)
			}
		}
	}

	if s.themeImgDir != "" {
		if err := os.MkdirAll(s.themeImgDir, 0o755); err == nil {
			roles := []struct {
				file string
				sub  string
			}{
				{"bootlogo.png", "BOOTING..."},
				{"shutdown.png", "SHUTTING DOWN..."},
				{"reboot.png", "REBOOTING..."},
			}
			for _, role := range roles {
				if img, err := artwork.RenderBootLogo(artwork.BootLogoOptions{
					Title:    "GaymBoiii",
					Subtitle: role.sub,
					Theme:    id,
				}); err == nil {
					if pngBytes, err := artwork.EncodePNG(img); err == nil {
						_ = writeFileAtomic(filepath.Join(s.themeImgDir, role.file), pngBytes, 0o644)
					}
				}
			}
		}
	}
}

func writeFileAtomic(path string, data []byte, perm os.FileMode) error {
	tmp := path + ".tmp"
	if err := os.WriteFile(tmp, data, perm); err != nil {
		return err
	}
	if err := os.Rename(tmp, path); err != nil {
		_ = os.Remove(tmp)
		return err
	}
	return nil
}
