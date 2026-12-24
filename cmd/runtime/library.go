package main

import (
	"encoding/json"
	"fmt"
	"image"
	_ "image/png"
	"math"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"google.golang.org/protobuf/proto"

	"github.com/aren55555/rg35xx-pro/internal/artwork"
	"github.com/aren55555/rg35xx-pro/internal/audio"
	"github.com/aren55555/rg35xx-pro/internal/cartridge"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/sdl"
	"github.com/aren55555/rg35xx-pro/internal/settings"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

const minLibraryShelfSlots = 3

// libraryEntry represents one slot on the GAYMBOIII horizontal cartridge shelf
// (either an installed playable cartridge or an empty "COMING SOON" slot).
type libraryEntry struct {
	ID             string
	Title          string
	Version        string
	ESRBRating     string
	Runtime        settingspb.CartridgeRuntime
	CartridgeDir   string
	BundlePath     string
	SaveDir        string
	SortWeight     int32
	PolicyDefaults *settingspb.TitlePolicyDefaults
	Cover          *fb.Canvas // 96x72 pre-rendered pixel-art cartridge cover
	ComingSoon     bool
}

type legacyGameManifestJSON struct {
	ID         string `json:"id"`
	Title      string `json:"title"`
	Entrypoint string `json:"entrypoint"`
	SortWeight int32  `json:"sort_weight"`
}

// discoverCartridgeEntries builds the Library shelf from cartStore (filtered by TitlePolicy.enabled
// when ds != nil), falling back to legacyGamesDir / fallbackGame when no cartridges are installed
// in cartStore yet. It also returns the full list of discovered TitleSummary entries (including
// disabled ones) so settings.Store.SyncTitles stays in sync.
func discoverCartridgeEntries(cartStore *cartridge.Store, ds *settingspb.DeviceSettings, legacyGamesDir, fallbackGame string) ([]libraryEntry, []settings.TitleSummary) {
	var all []libraryEntry

	if cartStore != nil {
		if installed, err := cartStore.List(); err == nil && len(installed) > 0 {
			for _, inst := range installed {
				m := inst.Manifest
				all = append(all, libraryEntry{
					ID:             m.Id,
					Title:          m.Title,
					Version:        m.Version,
					ESRBRating:     cartridge.ESRBRatingString(m.EsrbRating),
					Runtime:        m.Runtime,
					CartridgeDir:   inst.Dir,
					BundlePath:     inst.EntrypointPath,
					SaveDir:        inst.SaveDir,
					SortWeight:     m.SortWeight,
					PolicyDefaults: m.PolicyDefaults,
					Cover:          loadCoverPNG(inst.CoverPath, m.Title),
				})
			}
		}
	}

	if len(all) == 0 {
		all = scanLegacyGamesDir(legacyGamesDir, fallbackGame)
	}

	summaries := make([]settings.TitleSummary, 0, len(all))
	visible := make([]libraryEntry, 0, len(all)+1)
	for _, e := range all {
		summaries = append(summaries, settings.TitleSummary{
			ID:             e.ID,
			Title:          e.Title,
			PolicyDefaults: e.PolicyDefaults,
		})
		if settings.IsTitleEnabled(ds, e.ID) {
			visible = append(visible, e)
		}
	}

	return padComingSoonSlots(visible), summaries
}

// discoverLibraryEntries scans a directory of game bundles (supporting both cartridge.pb and
// legacy manifest.json) and pads with "COMING SOON" slots. Kept for local tools and tests.
func discoverLibraryEntries(gamesDir string) []libraryEntry {
	if gamesDir != "" {
		// If gamesDir looks like a CartridgeStore root (<dir>/cartridges), read from Store.
		if info, err := os.Stat(filepath.Join(gamesDir, "cartridges")); err == nil && info.IsDir() {
			entries, _ := discoverCartridgeEntries(cartridge.OpenStore(gamesDir), nil, "", "")
			return entries
		}
		// If gamesDir itself contains cartridge.pb subdirectories, treat parent as store or scan directly.
		if entries := scanCartridgeSubdirs(gamesDir); len(entries) > 0 {
			return padComingSoonSlots(entries)
		}
	}
	return padComingSoonSlots(scanLegacyGamesDir(gamesDir, ""))
}

func scanCartridgeSubdirs(dir string) []libraryEntry {
	ents, err := os.ReadDir(dir)
	if err != nil {
		return nil
	}
	// Reuse Store logic by pointing a temporary store view at dir if it has cartridge.pb children.
	var found []libraryEntry
	for _, ent := range ents {
		if !ent.IsDir() || strings.HasPrefix(ent.Name(), ".") {
			continue
		}
		subDir := filepath.Join(dir, ent.Name())
		if _, err := os.Stat(filepath.Join(subDir, cartridge.ManifestFilename)); err != nil {
			continue
		}
		raw, err := os.ReadFile(filepath.Join(subDir, cartridge.ManifestFilename))
		if err != nil {
			continue
		}
		m := &settingspb.CartridgeManifest{}
		if err := proto.Unmarshal(raw, m); err != nil {
			continue
		}
		if err := cartridge.ValidateManifest(m); err != nil {
			continue
		}
		bundlePath := filepath.Join(subDir, filepath.FromSlash(m.Entrypoint))
		if info, err := os.Stat(bundlePath); err != nil || info.IsDir() {
			continue
		}
		found = append(found, libraryEntry{
			ID:             m.Id,
			Title:          m.Title,
			Version:        m.Version,
			ESRBRating:     cartridge.ESRBRatingString(m.EsrbRating),
			Runtime:        m.Runtime,
			CartridgeDir:   subDir,
			BundlePath:     bundlePath,
			SortWeight:     m.SortWeight,
			PolicyDefaults: m.PolicyDefaults,
			Cover:          loadCoverPNG(filepath.Join(subDir, filepath.FromSlash(m.CoverPath)), m.Title),
		})
	}
	sortLibraryEntries(found)
	return found
}

func scanLegacyGamesDir(gamesDir, fallbackGame string) []libraryEntry {
	var games []libraryEntry
	if gamesDir != "" {
		if entries, err := os.ReadDir(gamesDir); err == nil {
			for _, ent := range entries {
				if !ent.IsDir() || strings.HasPrefix(ent.Name(), ".") {
					continue
				}
				subDir := filepath.Join(gamesDir, ent.Name())
				id := ent.Name()
				title := prettyTitleFromID(id)
				entryFile := "elm.js"
				var weight int32

				if raw, err := os.ReadFile(filepath.Join(subDir, "manifest.json")); err == nil {
					var m legacyGameManifestJSON
					if json.Unmarshal(raw, &m) == nil {
						if strings.TrimSpace(m.ID) != "" {
							id = strings.TrimSpace(m.ID)
						}
						if strings.TrimSpace(m.Title) != "" {
							title = strings.TrimSpace(m.Title)
						}
						if strings.TrimSpace(m.Entrypoint) != "" {
							entryFile = strings.TrimSpace(m.Entrypoint)
						}
						weight = m.SortWeight
					}
				}

				bundlePath := filepath.Join(subDir, entryFile)
				if info, err := os.Stat(bundlePath); err != nil || info.IsDir() {
					continue
				}

				rt := settingspb.CartridgeRuntime_CARTRIDGE_RUNTIME_ELM_CANVAS_V1
				if strings.HasSuffix(strings.ToLower(entryFile), ".wasm") {
					rt = settingspb.CartridgeRuntime_CARTRIDGE_RUNTIME_WASM_CANVAS_V1
				}

				games = append(games, libraryEntry{
					ID:           id,
					Title:        title,
					Runtime:      rt,
					CartridgeDir: subDir,
					BundlePath:   bundlePath,
					SortWeight:   weight,
					Cover:        loadCoverPNG(filepath.Join(subDir, cartridge.DefaultCoverPath), title),
				})
			}
		}
	}

	sortLibraryEntries(games)

	if len(games) == 0 && fallbackGame != "" {
		if info, err := os.Stat(fallbackGame); err == nil && !info.IsDir() {
			dir := filepath.Dir(fallbackGame)
			id := filepath.Base(dir)
			title := prettyTitleFromID(id)
			if raw, err := os.ReadFile(filepath.Join(dir, "manifest.json")); err == nil {
				var m legacyGameManifestJSON
				if json.Unmarshal(raw, &m) == nil && strings.TrimSpace(m.Title) != "" {
					title = strings.TrimSpace(m.Title)
				}
			}
			games = append(games, libraryEntry{
				ID:           id,
				Title:        title,
				Runtime:      settingspb.CartridgeRuntime_CARTRIDGE_RUNTIME_ELM_CANVAS_V1,
				CartridgeDir: dir,
				BundlePath:   fallbackGame,
				Cover:        loadCoverPNG(filepath.Join(dir, cartridge.DefaultCoverPath), title),
			})
		}
	}
	return games
}

func sortLibraryEntries(games []libraryEntry) {
	sort.Slice(games, func(i, j int) bool {
		if games[i].SortWeight != games[j].SortWeight {
			return games[i].SortWeight < games[j].SortWeight
		}
		ti, tj := strings.ToLower(games[i].Title), strings.ToLower(games[j].Title)
		if ti != tj {
			return ti < tj
		}
		return games[i].ID < games[j].ID
	})
}

func padComingSoonSlots(games []libraryEntry) []libraryEntry {
	out := append([]libraryEntry(nil), games...)
	targetSlots := max(minLibraryShelfSlots, len(out)+1)
	for len(out) < targetSlots {
		out = append(out, libraryEntry{
			ID:         fmt.Sprintf("coming-soon-%d", len(out)+1),
			Title:      "COMING SOON",
			ComingSoon: true,
		})
	}
	return out
}

func prettyTitleFromID(id string) string {
	parts := strings.Split(strings.ReplaceAll(id, "_", "-"), "-")
	for i, p := range parts {
		if p != "" {
			parts[i] = strings.ToUpper(p[:1]) + p[1:]
		}
	}
	title := strings.TrimSpace(strings.Join(parts, " "))
	if title == "" {
		return "Game"
	}
	return title
}

// libraryUI holds interactive selection state and renders the 384x240 GAYMBOIII Game Library Browser.
type libraryUI struct {
	entries      []libraryEntry
	selected     int
	scrollOffset int

	prevLeft  bool
	prevRight bool
	prevL1    bool
	prevR1    bool
	prevA     bool
	prevStart bool

	toastText  string
	toastUntil time.Time
	tick       int
}

func newLibraryUI(entries []libraryEntry) *libraryUI {
	return &libraryUI{
		entries: entries,
	}
}

// SetEntries replaces the shelf entries live (e.g. after a Parent Connect cartridge upload,
// uninstall, or enable/disable toggle) while preserving the currently selected ID if still present.
func (l *libraryUI) SetEntries(entries []libraryEntry) {
	var prevID string
	if l.selected >= 0 && l.selected < len(l.entries) {
		prevID = l.entries[l.selected].ID
	}
	l.entries = entries
	if len(entries) == 0 {
		l.selected = 0
		l.scrollOffset = 0
		return
	}
	matched := false
	if prevID != "" {
		for i, e := range entries {
			if e.ID == prevID {
				l.selected = i
				matched = true
				break
			}
		}
	}
	if !matched {
		if l.selected >= len(entries) {
			l.selected = len(entries) - 1
		}
		if l.selected < 0 {
			l.selected = 0
		}
	}
	l.keepVisible()
}

// SyncButtons snapshots currently held buttons so returning from a game or closing the OS menu
// never accidentally triggers an immediate launch or scroll.
func (l *libraryUI) SyncButtons(in sdl.InputState) {
	l.prevLeft = in.Left
	l.prevRight = in.Right
	l.prevL1 = in.L1
	l.prevR1 = in.R1
	l.prevA = in.A
	l.prevStart = in.Start
}

// HandleInput processes D-pad/L1/R1/A/Start on the Library screen and returns a non-nil *libraryEntry
// when the player launches an installed game.
func (l *libraryUI) HandleInput(in sdl.InputState, uiSynth *audio.Synth, now time.Time) *libraryEntry {
	leftEdge := (in.Left && !l.prevLeft) || (in.L1 && !l.prevL1)
	rightEdge := (in.Right && !l.prevRight) || (in.R1 && !l.prevR1)
	launchEdge := (in.A && !l.prevA) || (in.Start && !l.prevStart && !in.Select)
	l.SyncButtons(in)

	if len(l.entries) == 0 {
		return nil
	}

	if leftEdge {
		if l.selected > 0 {
			l.selected--
			l.keepVisible()
			l.toastText = ""
			if uiSynth != nil {
				uiSynth.Play("ui_move")
			}
		} else if uiSynth != nil {
			uiSynth.Play("ui_locked")
		}
	} else if rightEdge {
		if l.selected < len(l.entries)-1 {
			l.selected++
			l.keepVisible()
			l.toastText = ""
			if uiSynth != nil {
				uiSynth.Play("ui_move")
			}
		} else if uiSynth != nil {
			uiSynth.Play("ui_locked")
		}
	}

	if launchEdge {
		ent := &l.entries[l.selected]
		if ent.ComingSoon {
			l.toastText = "MORE GAMES COMING SOON!"
			l.toastUntil = now.Add(1800 * time.Millisecond)
			if uiSynth != nil {
				uiSynth.Play("ui_locked")
			}
			return nil
		}
		if uiSynth != nil {
			uiSynth.Play("ui_launch")
		}
		return ent
	}
	return nil
}

func (l *libraryUI) keepVisible() {
	if l.selected < l.scrollOffset {
		l.scrollOffset = l.selected
	}
	if l.selected >= l.scrollOffset+minLibraryShelfSlots {
		l.scrollOffset = l.selected - minLibraryShelfSlots + 1
	}
	maxOff := max(len(l.entries)-minLibraryShelfSlots, 0)
	if l.scrollOffset > maxOff {
		l.scrollOffset = maxOff
	}
	if l.scrollOffset < 0 {
		l.scrollOffset = 0
	}
}

// Draw renders the GAYMBOIII Game Library Browser in the active colorway onto the 384x240 framebuffer.
func (l *libraryUI) Draw(c *fb.Canvas, menu *sysMenu, now time.Time) {
	if c == nil {
		return
	}
	l.tick++
	c.Alpha = 255
	pal := menu.palette()

	// 1. Deep studio backdrop matching bootlogo.bmp & shutdown.png in the active colorway.
	drawLibraryBackdrop(c, pal)

	// 2. Top console header band with mini 3D G emblem + GAYMBOIII + live Battery badge.
	c.FillRect(0, 0, c.Width, 25, pal.HeaderBg)
	c.FillRect(0, 25, c.Width, 1, pal.HeaderRule)
	drawMiniEmblemG(c, 10, 6, pal)
	c.DrawText(27, 9, "GAYMBOIII", pal.TextPrimary, 1)
	c.FillRect(87, 7, 49, 11, pal.PillBg)
	c.DrawRect(87, 7, 49, 11, pal.PillBorder)
	c.DrawText(91, 9, "LIBRARY", pal.PillText, 1)

	if menu != nil && menu.batteryPct >= 0 {
		menu.drawBatteryBadge(c, c.Width-10, 8)
	}

	// 3. Horizontal cartridge shelf (3 visible cards, perfectly centered across 384px).
	const (
		cardW  = 108
		cardH  = 124
		cardG  = 12
		startX = 18 // centers 3 cards (3*108 + 2*12) within 384px width
		baseY  = 42
	)

	// Subtle shelf rail behind the cartridges.
	c.FillRect(12, baseY+cardH-12, c.Width-24, 2, pal.CardRidge)

	// Scroll chevron hints if > 3 slots exist.
	if l.scrollOffset > 0 {
		c.DrawText(5, baseY+cardH/2-4, "<", pal.PillText, 1)
	}
	if l.scrollOffset+minLibraryShelfSlots < len(l.entries) {
		c.DrawText(c.Width-11, baseY+cardH/2-4, ">", pal.PillText, 1)
	}

	pulse := 0.5 + 0.5*math.Sin(float64(l.tick)*0.11)

	for slot := range minLibraryShelfSlots {
		idx := l.scrollOffset + slot
		if idx >= len(l.entries) {
			break
		}
		ent := l.entries[idx]
		cx := startX + slot*(cardW+cardG)
		selected := idx == l.selected
		cy := baseY
		if selected {
			cy -= 5
		}
		drawCartridgeCard(c, cx, cy, cardW, cardH, ent, selected, pulse, pal)
	}

	// 4. Selected-slot action dock (y=177..207).
	const dockX, dockY, dockW, dockH = 18, 177, 348, 30
	c.FillRect(dockX, dockY, dockW, dockH, pal.DockBg)
	c.DrawRect(dockX, dockY, dockW, dockH, pal.DockBorder)

	if len(l.entries) > 0 {
		sel := l.entries[l.selected]
		switch {
		case now.Before(l.toastUntil) && l.toastText != "":
			tw := len(l.toastText)*6 - 1
			c.DrawText(dockX+(dockW-tw)/2, dockY+11, l.toastText, pal.PillText, 1)
		case sel.ComingSoon:
			c.DrawText(dockX+12, dockY+11, "EMPTY CARTRIDGE SLOT", pal.TextMuted, 1)
			badge := "COMING SOON"
			bw := len(badge)*6 - 1
			c.DrawText(dockX+dockW-12-bw, dockY+11, badge, pal.EmptyGlyphSel, 1)
		default:
			titleUp := strings.ToUpper(sel.Title)
			c.DrawText(dockX+12, dockY+11, titleUp, pal.TextPrimary, 1)
			if sel.ESRBRating != "" {
				tag := "ESRB " + sel.ESRBRating
				tx := dockX + 12 + len(titleUp)*6 + 8
				tw := len(tag)*6 + 6
				if tx+tw < dockX+dockW-90 {
					c.FillRect(tx, dockY+8, tw, 13, pal.PillBg)
					c.DrawRect(tx, dockY+8, tw, 13, pal.PillBorder)
					c.DrawText(tx+3, dockY+11, tag, pal.PillText, 1)
				}
			}

			// Glowing [A] PLAY CTA button pill.
			const pillW, pillH = 74, 18
			px := dockX + dockW - pillW - 8
			py := dockY + (dockH-pillH)/2
			c.FillRect(px, py, pillW, pillH, pal.CTABg)
			c.DrawRect(px, py, pillW, pillH, pal.CTABorder)
			drawCenteredPromptText(c, px, pillW, py+5, "[A] PLAY", pal.TextPrimary)
		}
	}

	// 5. Footer controls hint bar (y=216..240).
	c.FillRect(0, 216, c.Width, 1, pal.CardRidge)
	drawCenteredPromptText(c, 0, c.Width, 224, "[< >] BROWSE   [A] PLAY   [M] OS MENU", pal.TextMuted)
}

func drawLibraryBackdrop(c *fb.Canvas, pal artwork.ThemePalette) {
	const cx, cy = 192.0, 112.0
	for y := 0; y < c.Height; y++ {
		vy := float64(y) / float64(max(c.Height-1, 1))
		dy := (float64(y) - cy) / 132.0
		dy2 := dy * dy
		rowOff := y * c.Width * 4
		for x := 0; x < c.Width; x++ {
			dx := (float64(x) - cx) / 210.0
			dist := math.Sqrt(dx*dx + dy2)
			glow := 1.0 - dist*0.88
			if glow < 0 {
				glow = 0
			}
			glow *= glow

			r := splashLerpU8(uint8(pal.BgBase[0]), uint8(min(255, int(pal.BgBase[0]+pal.BgGlow[0]*0.72))), glow) + uint8((1.0-vy)*pal.BgTopTint[0]*0.5)
			g := splashLerpU8(uint8(pal.BgBase[1]), uint8(min(255, int(pal.BgBase[1]+pal.BgGlow[1]*0.72))), glow) + uint8((1.0-vy)*pal.BgTopTint[1]*0.5)
			b := splashLerpU8(uint8(pal.BgBase[2]), uint8(min(255, int(pal.BgBase[2]+pal.BgGlow[2]*0.72))), glow) + uint8((1.0-vy)*pal.BgTopTint[2]*0.5)
			idx := rowOff + x*4
			c.Pix[idx] = r
			c.Pix[idx+1] = g
			c.Pix[idx+2] = b
			c.Pix[idx+3] = 255
		}
	}
}

func drawMiniEmblemG(c *fb.Canvas, x, y int, pal artwork.ThemePalette) {
	// Crisp 12x12 mini colorway & chrome 'G' icon matching the 3D boot monolith.
	c.FillRect(x, y, 12, 12, pal.PillBg)
	c.DrawRect(x, y, 12, 12, pal.MonoTop)
	c.FillRect(x+2, y+2, 8, 2, pal.WordRim)      // top bar
	c.FillRect(x+2, y+2, 2, 8, pal.MonoTop)      // left spine
	c.FillRect(x+2, y+8, 8, 2, pal.MonoDeepLeft) // bottom bar
	c.FillRect(x+8, y+5, 2, 5, pal.MonoSteelTop) // chrome right hook
	c.FillRect(x+6, y+5, 4, 2, pal.MonoSteelTop) // chrome crossbar
}

func drawCartridgeCard(c *fb.Canvas, x, y, w, h int, ent libraryEntry, selected bool, pulse float64, pal artwork.ThemePalette) {
	// Classic handheld cartridge proportions: notched top-right lockout corner,
	// molded horizontal grip ribs flanking a recessed GAYMBOIII oval nameplate,
	// recessed sticker pocket for 96x72 cover art, side grip rails, and a molded
	// downward insertion triangle at the bottom lip.
	const notch = 12

	// Drop shadow following the notched cartridge silhouette.
	shadowOff := 3
	if selected {
		shadowOff = 6
	}
	shadowCol := fb.Color{R: 3, G: 2, B: 6, A: 180}
	c.FillRect(x+4, y+shadowOff, w-notch, notch, shadowCol)
	c.FillRect(x+4, y+shadowOff+notch, w, h-notch, shadowCol)

	// Cartridge plastic shell colors.
	shellBg := pal.CardBg
	shellBorder := pal.CardBorder
	ridgeCol := pal.CardRidge
	wellBg := pal.EmptyWellBg
	if ent.ComingSoon {
		shellBg = pal.EmptyCardBg
		shellBorder = pal.EmptyCardBorder
		ridgeCol = pal.EmptyCardRidge
	}
	if selected {
		if ent.ComingSoon {
			shellBg = pal.EmptyCardSelBg
			shellBorder = pal.EmptyCardSelBdr
		} else {
			shellBg = pal.CardSelBg
			shellBorder = fb.RGB(
				splashLerpU8(pal.CardPulseLo.R, pal.CardPulseHi.R, pulse),
				splashLerpU8(pal.CardPulseLo.G, pal.CardPulseHi.G, pulse),
				splashLerpU8(pal.CardPulseLo.B, pal.CardPulseHi.B, pulse),
			)
			// Outer colorway glow halo tracing the notched silhouette.
			drawNotchedOutline(c, x-1, y-1, w+2, h+2, notch, pal.CardSelHalo)
		}
	}

	// Fill notched cartridge plastic body.
	c.FillRect(x, y, w-notch, notch, shellBg)
	c.FillRect(x, y+notch, w, h-notch, shellBg)

	// Subtle 3D plastic bevel highlight (top/left inner rim) & shade (bottom/right inner rim).
	bevelHi := pal.PanelSheen
	if ent.ComingSoon {
		bevelHi = fb.Color{R: pal.EmptyCardBorder.R, G: pal.EmptyCardBorder.G, B: pal.EmptyCardBorder.B, A: 80}
	}
	c.FillRect(x+1, y+1, w-notch-2, 1, bevelHi)
	c.FillRect(x+1, y+1, 1, h-2, bevelHi)
	c.FillRect(x+w-notch, y+notch+1, notch-1, 1, bevelHi)
	shadeCol := fb.Color{R: 2, G: 1, B: 5, A: 110}
	c.FillRect(x+2, y+h-2, w-3, 1, shadeCol)
	c.FillRect(x+w-2, y+notch+2, 1, h-notch-3, shadeCol)

	// Crisp outer border around all 6 edges of the notched cartridge.
	drawNotchedOutline(c, x, y, w, h, notch, shellBorder)

	// Molded side grip indents near the bottom edges.
	c.FillRect(x+1, y+h-20, 2, 14, ridgeCol)
	c.FillRect(x+w-3, y+h-20, 2, 14, ridgeCol)

	// Top molded grip ribs flanking the recessed GAYMBOIII oval nameplate.
	const (
		pillX = 21
		pillY = 4
		pillW = 61
		pillH = 11
	)
	for i := range 4 {
		ry := y + 4 + i*3
		// Left flank ribs.
		c.FillRect(x+4, ry, pillX-7, 1, ridgeCol)
		c.FillRect(x+4, ry+1, pillX-7, 1, bevelHi)
		// Right flank ribs (stop before top-right notch on upper 3 ribs).
		rx := x + pillX + pillW + 3
		rightLimit := x + w - notch - 2
		if ry >= y+notch {
			rightLimit = x + w - 4
		}
		if rightLimit > rx {
			c.FillRect(rx, ry, rightLimit-rx, 1, ridgeCol)
			c.FillRect(rx, ry+1, rightLimit-rx, 1, bevelHi)
		}
	}

	// Recessed embossed "GAYMBOIII" header oval pill.
	c.FillRect(x+pillX, y+pillY, pillW, pillH, wellBg)
	c.DrawRect(x+pillX, y+pillY, pillW, pillH, ridgeCol)
	c.FillRect(x+pillX+1, y+pillY+pillH-1, pillW-2, 1, bevelHi)
	embossCol := pal.TextMuted
	if ent.ComingSoon {
		embossCol = pal.EmptyGlyph
	} else if selected {
		embossCol = pal.PillText
	}
	c.DrawText(x+pillX+4, y+pillY+2, "GAYMBOIII", embossCol, 1)

	// Recessed sticker pocket for the 96x72 cartridge label art.
	const artW, artH = 96, 72
	artX := x + (w-artW)/2
	artY := y + 19
	// Recessed outer pocket groove.
	c.FillRect(artX-2, artY-2, artW+4, artH+4, wellBg)
	c.DrawRect(artX-2, artY-2, artW+4, artH+4, ridgeCol)
	c.FillRect(artX-1, artY+artH+1, artW+2, 1, bevelHi)
	c.FillRect(artX+artW+1, artY-1, 1, artH+2, bevelHi)

	if ent.ComingSoon {
		c.FillRect(artX, artY, artW, artH, pal.EmptyWellBg)
		c.DrawRect(artX, artY, artW, artH, pal.EmptyWellBorder)
		qCol := pal.EmptyGlyph
		if selected {
			qCol = pal.EmptyGlyphSel
		}
		qW := (1*6 - 1) * 3
		c.DrawText(artX+(artW-qW)/2, artY+22, "?", qCol, 3)
	} else if ent.Cover != nil {
		blitCanvas(c, ent.Cover, artX, artY)
		border := pal.CardBorder
		if selected {
			border = pal.CTABorder
		}
		c.DrawRect(artX-1, artY-1, artW+2, artH+2, border)
	}

	// Game title centered below the sticker pocket.
	label := strings.ToUpper(ent.Title)
	if len(label) > 15 {
		label = label[:15]
	}
	lw := len(label)*6 - 1
	labelCol := pal.TextSecondary
	if ent.ComingSoon {
		labelCol = pal.EmptyGlyph
		if selected {
			labelCol = pal.TextMuted
		}
	} else if selected {
		labelCol = pal.TextPrimary
	}
	c.DrawText(x+(w-lw)/2, y+96, label, labelCol, 1)

	// Iconic molded downward insertion triangle (▼) at bottom center of the cartridge.
	midX := x + w/2
	triY := y + 109
	triCol := ridgeCol
	if ent.ComingSoon {
		triCol = pal.EmptyGlyph
	} else if selected {
		triCol = fb.RGB(156, 236, 188)
	}
	// Recessed downward triangle (13px wide tapering to 1px).
	c.FillRect(midX-6, triY-1, 13, 1, bevelHi)
	for row := range 7 {
		half := 6 - row
		c.FillRect(midX-half, triY+row, half*2+1, 1, triCol)
	}

	// Small upward pointer triangle under the selected cartridge on the shelf rail.
	if selected {
		py := y + h + 4
		col := pal.RowSelBorder
		if ent.ComingSoon {
			col = pal.EmptyCardSelBdr
		}
		c.FillRect(midX-1, py, 3, 1, col)
		c.FillRect(midX-3, py+1, 7, 1, col)
		c.FillRect(midX-5, py+2, 11, 1, col)
	}
}

func drawNotchedOutline(c *fb.Canvas, x, y, w, h, notch int, col fb.Color) {
	// Top edge up to the top-right lockout notch.
	c.FillRect(x, y, w-notch, 1, col)
	// Inner vertical drop of the notch.
	c.FillRect(x+w-notch-1, y, 1, notch+1, col)
	// Inner horizontal step of the notch.
	c.FillRect(x+w-notch-1, y+notch, notch+1, 1, col)
	// Right edge below the notch.
	c.FillRect(x+w-1, y+notch, 1, h-notch, col)
	// Bottom edge.
	c.FillRect(x, y+h-1, w, 1, col)
	// Left edge.
	c.FillRect(x, y, 1, h, col)
}

func blitCanvas(dst, src *fb.Canvas, dx, dy int) {
	if dst == nil || src == nil {
		return
	}
	for sy := 0; sy < src.Height; sy++ {
		ty := dy + sy
		if ty < 0 || ty >= dst.Height {
			continue
		}
		for sx := 0; sx < src.Width; sx++ {
			tx := dx + sx
			if tx < 0 || tx >= dst.Width {
				continue
			}
			sIdx := (sy*src.Width + sx) * 4
			dIdx := (ty*dst.Width + tx) * 4
			dst.Pix[dIdx] = src.Pix[sIdx]
			dst.Pix[dIdx+1] = src.Pix[sIdx+1]
			dst.Pix[dIdx+2] = src.Pix[sIdx+2]
			dst.Pix[dIdx+3] = 255
		}
	}
}

// loadCoverPNG loads a cartridge's cover PNG (scaled cleanly to 96x72),
// falling back to a generic dark-purple monogram cover when absent or unreadable.
func loadCoverPNG(coverPath, title string) *fb.Canvas {
	const cw, ch = 96, 72
	if coverPath != "" {
		if f, err := os.Open(coverPath); err == nil {
			defer func() { _ = f.Close() }()
			if img, _, decErr := image.Decode(f); decErr == nil {
				b := img.Bounds()
				if b.Dx() > 0 && b.Dy() > 0 {
					out := fb.New(cw, ch)
					for y := range ch {
						sy := b.Min.Y + (y*b.Dy())/ch
						for x := range cw {
							sx := b.Min.X + (x*b.Dx())/cw
							r, g, bl, _ := img.At(sx, sy).RGBA()
							out.SetPixel(x, y, fb.RGB(uint8(r>>8), uint8(g>>8), uint8(bl>>8)))
						}
					}
					return out
				}
			}
		}
	}

	c := fb.New(cw, ch)
	for y := range ch {
		t := float64(y) / float64(ch-1)
		c.FillRect(0, y, cw, 1, fb.RGB(
			splashLerpU8(34, 16, t),
			splashLerpU8(16, 8, t),
			splashLerpU8(86, 42, t),
		))
	}
	mono := "?"
	if title != "" {
		mono = strings.ToUpper(title[:1])
	}
	mw := (len(mono)*6 - 1) * 4
	c.DrawText((cw-mw)/2+1, 22, mono, fb.RGB(20, 8, 48), 4)
	c.DrawText((cw-mw)/2, 20, mono, fb.RGB(238, 224, 255), 4)
	return c
}
