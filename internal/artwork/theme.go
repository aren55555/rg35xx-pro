package artwork

import (
	"strings"

	"github.com/aren55555/rg35xx-pro/internal/fb"
)

// ThemeID identifies one of the 4 official GAYMBOIII system colorways.
type ThemeID string

// Official GAYMBOIII system colorways.
const (
	ThemePurple  ThemeID = "purple"
	ThemeRuby    ThemeID = "ruby"
	ThemeTeal    ThemeID = "teal"
	ThemeStealth ThemeID = "stealth"
	ThemeForest  ThemeID = "forest"
)

// ThemePalette defines every color token shared across the 640x480 Silkscreen boot/shutdown/reboot
// artwork, the GAYMBOIII Game Library Browser, the GAYMBOIII OS (M) System Menu, and the Volume HUD.
type ThemePalette struct {
	ID    ThemeID
	Label string

	// Boot/Shutdown/Reboot 640x480 artwork tokens.
	BgBase         [3]float64 // base RGB of radial studio backdrop
	BgGlow         [3]float64 // additive glow RGB at center spotlight
	BgTopTint      [3]float64 // subtle vertical sky tint
	MonoTop        fb.Color   // 3D isometric 'G' main faces
	MonoLeft       fb.Color
	MonoRight      fb.Color
	MonoDeepTop    fb.Color // 3D isometric 'G' accent faces
	MonoDeepLeft   fb.Color
	MonoDeepRight  fb.Color
	MonoSteelTop   fb.Color // 3D isometric 'G' brushed chrome faces
	MonoSteelLeft  fb.Color
	MonoSteelRight fb.Color
	WordOuter      fb.Color // 2px Silkscreen wordmark outline
	WordRim        fb.Color // top rim highlight on outline
	WordMid        fb.Color // chrome gradient midpoint (50%)
	WordBot        fb.Color // chrome gradient bottom (100%)
	WordTM         fb.Color
	SubText        fb.Color
	TagText        fb.Color
	ShadowTint     fb.Color

	// Runtime UI tokens (Game Library Browser, GAYMBOIII OS Menu, Volume HUD).
	DimBase         fb.Color // 5% desaturated OS backdrop base
	DimTint         [3]int   // per-channel % luminance multiplier (e.g. 5, 3, 8)
	HeaderBg        fb.Color
	HeaderRule      fb.Color
	PanelBg         fb.Color
	PanelBorder     fb.Color
	PanelSheen      fb.Color
	PanelDivider    fb.Color
	PillBg          fb.Color
	PillBorder      fb.Color
	PillText        fb.Color
	RowSelBg        fb.Color
	RowSelBorder    fb.Color
	TextPrimary     fb.Color
	TextSecondary   fb.Color
	TextMuted       fb.Color
	CardBg          fb.Color
	CardBorder      fb.Color
	CardRidge       fb.Color
	CardSelBg       fb.Color
	CardSelHalo     fb.Color
	CardPulseLo     fb.Color
	CardPulseHi     fb.Color
	EmptyCardBg     fb.Color
	EmptyCardBorder fb.Color
	EmptyCardRidge  fb.Color
	EmptyCardSelBg  fb.Color
	EmptyCardSelBdr fb.Color
	EmptyWellBg     fb.Color
	EmptyWellBorder fb.Color
	EmptyGlyph      fb.Color
	EmptyGlyphSel   fb.Color
	DockBg          fb.Color
	DockBorder      fb.Color
	CTABg           fb.Color
	CTABorder       fb.Color
	SliderLo        fb.Color
	SliderHi        fb.Color
	SliderEmpty     fb.Color
	ConfirmBg       fb.Color
	StatusBg        fb.Color
	Swatch          fb.Color // bright swatch dot shown next to COLOR label in OS menu
	QRBg            fb.Color // high-luminance tinted quiet-zone card for Parent Connect QR
	QRModule        fb.Color // deep theme-tinted dark ink for QR data/finder modules
	QRFinder        fb.Color // rich theme accent for the 3x3 inner finder eyes
}

var allThemes = []ThemePalette{
	{
		ID:    ThemePurple,
		Label: "PURPLE",

		BgBase:         [3]float64{12, 6, 26},
		BgGlow:         [3]float64{36, 14, 72},
		BgTopTint:      [3]float64{4, 0, 10},
		MonoTop:        fb.RGB(172, 118, 255),
		MonoLeft:       fb.RGB(104, 46, 214),
		MonoRight:      fb.RGB(54, 18, 126),
		MonoDeepTop:    fb.RGB(196, 146, 255),
		MonoDeepLeft:   fb.RGB(126, 66, 232),
		MonoDeepRight:  fb.RGB(68, 26, 150),
		MonoSteelTop:   fb.RGB(244, 238, 255),
		MonoSteelLeft:  fb.RGB(174, 160, 212),
		MonoSteelRight: fb.RGB(86, 72, 130),
		WordOuter:      fb.RGB(108, 44, 218),
		WordRim:        fb.RGB(176, 122, 255),
		WordMid:        fb.RGB(236, 224, 255),
		WordBot:        fb.RGB(174, 146, 255),
		WordTM:         fb.RGB(168, 134, 236),
		SubText:        fb.RGB(232, 224, 252),
		TagText:        fb.RGB(148, 122, 206),
		ShadowTint:     fb.RGB(6, 3, 18),

		DimBase:         fb.RGB(4, 2, 10),
		DimTint:         [3]int{5, 3, 8},
		HeaderBg:        fb.RGB(24, 13, 52),
		HeaderRule:      fb.RGB(116, 66, 224),
		PanelBg:         fb.RGB(16, 9, 34),
		PanelBorder:     fb.RGB(146, 88, 248),
		PanelSheen:      fb.Color{R: 206, G: 174, B: 255, A: 110},
		PanelDivider:    fb.RGB(72, 42, 136),
		PillBg:          fb.RGB(44, 22, 92),
		PillBorder:      fb.RGB(116, 72, 206),
		PillText:        fb.RGB(198, 174, 248),
		RowSelBg:        fb.RGB(88, 42, 178),
		RowSelBorder:    fb.RGB(186, 140, 255),
		TextPrimary:     fb.RGB(248, 244, 255),
		TextSecondary:   fb.RGB(196, 184, 228),
		TextMuted:       fb.RGB(142, 120, 198),
		CardBg:          fb.RGB(24, 13, 52),
		CardBorder:      fb.RGB(72, 42, 136),
		CardRidge:       fb.RGB(42, 24, 86),
		CardSelBg:       fb.RGB(38, 20, 82),
		CardSelHalo:     fb.Color{R: 152, G: 94, B: 255, A: 190},
		CardPulseLo:     fb.RGB(178, 134, 255),
		CardPulseHi:     fb.RGB(234, 210, 255),
		EmptyCardBg:     fb.RGB(17, 10, 36),
		EmptyCardBorder: fb.RGB(50, 30, 94),
		EmptyCardRidge:  fb.RGB(30, 17, 62),
		EmptyCardSelBg:  fb.RGB(26, 15, 56),
		EmptyCardSelBdr: fb.RGB(124, 84, 210),
		EmptyWellBg:     fb.RGB(12, 7, 26),
		EmptyWellBorder: fb.RGB(44, 26, 84),
		EmptyGlyph:      fb.RGB(76, 52, 134),
		EmptyGlyphSel:   fb.RGB(142, 104, 224),
		DockBg:          fb.RGB(20, 11, 44),
		DockBorder:      fb.RGB(76, 44, 146),
		CTABg:           fb.RGB(106, 52, 214),
		CTABorder:       fb.RGB(218, 190, 255),
		SliderLo:        fb.RGB(126, 66, 255),
		SliderHi:        fb.RGB(222, 204, 255),
		SliderEmpty:     fb.RGB(40, 24, 72),
		ConfirmBg:       fb.RGB(78, 24, 68),
		StatusBg:        fb.RGB(48, 22, 98),
		Swatch:          fb.RGB(168, 108, 255),
		QRBg:            fb.RGB(184, 146, 255),
		QRModule:        fb.RGB(20, 8, 48),
		QRFinder:        fb.RGB(58, 18, 128),
	},
	{
		ID:    ThemeRuby,
		Label: "RUBY RED",

		BgBase:         [3]float64{22, 5, 9},
		BgGlow:         [3]float64{74, 14, 26},
		BgTopTint:      [3]float64{8, 1, 3},
		MonoTop:        fb.RGB(255, 116, 140),
		MonoLeft:       fb.RGB(204, 28, 60),
		MonoRight:      fb.RGB(116, 12, 32),
		MonoDeepTop:    fb.RGB(255, 144, 164),
		MonoDeepLeft:   fb.RGB(228, 46, 80),
		MonoDeepRight:  fb.RGB(142, 18, 44),
		MonoSteelTop:   fb.RGB(255, 242, 245),
		MonoSteelLeft:  fb.RGB(216, 174, 184),
		MonoSteelRight: fb.RGB(128, 78, 90),
		WordOuter:      fb.RGB(196, 24, 58),
		WordRim:        fb.RGB(255, 126, 150),
		WordMid:        fb.RGB(255, 228, 234),
		WordBot:        fb.RGB(255, 152, 174),
		WordTM:         fb.RGB(236, 134, 156),
		SubText:        fb.RGB(252, 230, 236),
		TagText:        fb.RGB(206, 126, 146),
		ShadowTint:     fb.RGB(18, 3, 7),

		DimBase:         fb.RGB(10, 2, 4),
		DimTint:         [3]int{8, 3, 4},
		HeaderBg:        fb.RGB(46, 10, 18),
		HeaderRule:      fb.RGB(218, 46, 80),
		PanelBg:         fb.RGB(30, 7, 13),
		PanelBorder:     fb.RGB(236, 66, 98),
		PanelSheen:      fb.Color{R: 255, G: 176, B: 192, A: 110},
		PanelDivider:    fb.RGB(128, 28, 48),
		PillBg:          fb.RGB(84, 16, 32),
		PillBorder:      fb.RGB(198, 52, 82),
		PillText:        fb.RGB(255, 186, 200),
		RowSelBg:        fb.RGB(164, 24, 52),
		RowSelBorder:    fb.RGB(255, 138, 162),
		TextPrimary:     fb.RGB(255, 244, 246),
		TextSecondary:   fb.RGB(234, 194, 202),
		TextMuted:       fb.RGB(190, 120, 136),
		CardBg:          fb.RGB(44, 10, 18),
		CardBorder:      fb.RGB(126, 28, 48),
		CardRidge:       fb.RGB(78, 18, 32),
		CardSelBg:       fb.RGB(74, 16, 30),
		CardSelHalo:     fb.Color{R: 248, G: 68, B: 102, A: 190},
		CardPulseLo:     fb.RGB(246, 118, 144),
		CardPulseHi:     fb.RGB(255, 208, 218),
		EmptyCardBg:     fb.RGB(30, 8, 14),
		EmptyCardBorder: fb.RGB(86, 22, 36),
		EmptyCardRidge:  fb.RGB(54, 14, 24),
		EmptyCardSelBg:  fb.RGB(48, 12, 22),
		EmptyCardSelBdr: fb.RGB(196, 64, 92),
		EmptyWellBg:     fb.RGB(20, 5, 9),
		EmptyWellBorder: fb.RGB(74, 18, 30),
		EmptyGlyph:      fb.RGB(126, 46, 64),
		EmptyGlyphSel:   fb.RGB(218, 92, 118),
		DockBg:          fb.RGB(36, 8, 15),
		DockBorder:      fb.RGB(134, 32, 54),
		CTABg:           fb.RGB(198, 30, 62),
		CTABorder:       fb.RGB(255, 188, 202),
		SliderLo:        fb.RGB(224, 42, 76),
		SliderHi:        fb.RGB(255, 198, 210),
		SliderEmpty:     fb.RGB(64, 18, 28),
		ConfirmBg:       fb.RGB(112, 18, 42),
		StatusBg:        fb.RGB(88, 18, 34),
		Swatch:          fb.RGB(248, 66, 98),
		QRBg:            fb.RGB(252, 136, 162),
		QRModule:        fb.RGB(38, 6, 14),
		QRFinder:        fb.RGB(116, 14, 38),
	},
	{
		ID:    ThemeTeal,
		Label: "TEAL",

		BgBase:         [3]float64{3, 24, 18},
		BgGlow:         [3]float64{8, 82, 60},
		BgTopTint:      [3]float64{1, 10, 7},
		MonoTop:        fb.RGB(82, 240, 190),
		MonoLeft:       fb.RGB(14, 174, 130),
		MonoRight:      fb.RGB(6, 92, 68),
		MonoDeepTop:    fb.RGB(122, 250, 210),
		MonoDeepLeft:   fb.RGB(28, 202, 152),
		MonoDeepRight:  fb.RGB(10, 116, 86),
		MonoSteelTop:   fb.RGB(236, 255, 248),
		MonoSteelLeft:  fb.RGB(160, 224, 204),
		MonoSteelRight: fb.RGB(64, 132, 112),
		WordOuter:      fb.RGB(12, 160, 118),
		WordRim:        fb.RGB(94, 244, 196),
		WordMid:        fb.RGB(220, 254, 244),
		WordBot:        fb.RGB(118, 240, 202),
		WordTM:         fb.RGB(102, 228, 188),
		SubText:        fb.RGB(220, 252, 242),
		TagText:        fb.RGB(98, 202, 168),
		ShadowTint:     fb.RGB(2, 16, 12),

		DimBase:         fb.RGB(2, 10, 8),
		DimTint:         [3]int{2, 8, 6},
		HeaderBg:        fb.RGB(6, 42, 31),
		HeaderRule:      fb.RGB(26, 206, 154),
		PanelBg:         fb.RGB(5, 28, 21),
		PanelBorder:     fb.RGB(36, 224, 170),
		PanelSheen:      fb.Color{R: 152, G: 254, B: 222, A: 110},
		PanelDivider:    fb.RGB(16, 112, 84),
		PillBg:          fb.RGB(10, 74, 56),
		PillBorder:      fb.RGB(32, 192, 144),
		PillText:        fb.RGB(160, 250, 222),
		RowSelBg:        fb.RGB(14, 140, 102),
		RowSelBorder:    fb.RGB(106, 248, 204),
		TextPrimary:     fb.RGB(236, 255, 248),
		TextSecondary:   fb.RGB(178, 232, 214),
		TextMuted:       fb.RGB(96, 184, 154),
		CardBg:          fb.RGB(7, 40, 30),
		CardBorder:      fb.RGB(20, 118, 88),
		CardRidge:       fb.RGB(12, 72, 54),
		CardSelBg:       fb.RGB(11, 70, 52),
		CardSelHalo:     fb.Color{R: 44, G: 234, B: 176, A: 190},
		CardPulseLo:     fb.RGB(84, 236, 188),
		CardPulseHi:     fb.RGB(190, 255, 232),
		EmptyCardBg:     fb.RGB(5, 28, 21),
		EmptyCardBorder: fb.RGB(16, 80, 60),
		EmptyCardRidge:  fb.RGB(10, 50, 38),
		EmptyCardSelBg:  fb.RGB(9, 48, 36),
		EmptyCardSelBdr: fb.RGB(42, 190, 144),
		EmptyWellBg:     fb.RGB(3, 19, 14),
		EmptyWellBorder: fb.RGB(14, 70, 52),
		EmptyGlyph:      fb.RGB(30, 118, 90),
		EmptyGlyphSel:   fb.RGB(68, 216, 170),
		DockBg:          fb.RGB(5, 34, 25),
		DockBorder:      fb.RGB(22, 124, 92),
		CTABg:           fb.RGB(14, 164, 120),
		CTABorder:       fb.RGB(158, 254, 224),
		SliderLo:        fb.RGB(18, 198, 146),
		SliderHi:        fb.RGB(170, 254, 228),
		SliderEmpty:     fb.RGB(12, 58, 44),
		ConfirmBg:       fb.RGB(64, 26, 48),
		StatusBg:        fb.RGB(10, 80, 58),
		Swatch:          fb.RGB(32, 226, 168),
		QRBg:            fb.RGB(88, 232, 188),
		QRModule:        fb.RGB(4, 36, 26),
		QRFinder:        fb.RGB(10, 96, 70),
	},
	{
		ID:    ThemeStealth,
		Label: "STEALTH BLACK",

		BgBase:         [3]float64{7, 7, 9},
		BgGlow:         [3]float64{28, 30, 36},
		BgTopTint:      [3]float64{4, 4, 5},
		MonoTop:        fb.RGB(198, 202, 212),
		MonoLeft:       fb.RGB(94, 98, 108),
		MonoRight:      fb.RGB(40, 42, 48),
		MonoDeepTop:    fb.RGB(220, 224, 232),
		MonoDeepLeft:   fb.RGB(120, 124, 134),
		MonoDeepRight:  fb.RGB(56, 58, 66),
		MonoSteelTop:   fb.RGB(250, 250, 254),
		MonoSteelLeft:  fb.RGB(182, 186, 196),
		MonoSteelRight: fb.RGB(84, 88, 96),
		WordOuter:      fb.RGB(82, 86, 96),
		WordRim:        fb.RGB(188, 192, 202),
		WordMid:        fb.RGB(236, 238, 244),
		WordBot:        fb.RGB(170, 174, 186),
		WordTM:         fb.RGB(164, 168, 180),
		SubText:        fb.RGB(232, 234, 240),
		TagText:        fb.RGB(138, 142, 154),
		ShadowTint:     fb.RGB(3, 3, 4),

		DimBase:         fb.RGB(4, 4, 5),
		DimTint:         [3]int{5, 5, 5},
		HeaderBg:        fb.RGB(16, 17, 20),
		HeaderRule:      fb.RGB(118, 122, 134),
		PanelBg:         fb.RGB(12, 13, 16),
		PanelBorder:     fb.RGB(152, 156, 168),
		PanelSheen:      fb.Color{R: 224, G: 228, B: 236, A: 100},
		PanelDivider:    fb.RGB(62, 65, 74),
		PillBg:          fb.RGB(30, 32, 38),
		PillBorder:      fb.RGB(110, 114, 126),
		PillText:        fb.RGB(210, 214, 224),
		RowSelBg:        fb.RGB(66, 70, 80),
		RowSelBorder:    fb.RGB(214, 218, 228),
		TextPrimary:     fb.RGB(248, 249, 252),
		TextSecondary:   fb.RGB(196, 200, 210),
		TextMuted:       fb.RGB(128, 132, 144),
		CardBg:          fb.RGB(18, 19, 23),
		CardBorder:      fb.RGB(64, 67, 76),
		CardRidge:       fb.RGB(36, 38, 44),
		CardSelBg:       fb.RGB(32, 34, 40),
		CardSelHalo:     fb.Color{R: 186, G: 192, B: 206, A: 180},
		CardPulseLo:     fb.RGB(174, 178, 190),
		CardPulseHi:     fb.RGB(244, 246, 252),
		EmptyCardBg:     fb.RGB(13, 14, 17),
		EmptyCardBorder: fb.RGB(44, 46, 54),
		EmptyCardRidge:  fb.RGB(26, 28, 33),
		EmptyCardSelBg:  fb.RGB(24, 26, 31),
		EmptyCardSelBdr: fb.RGB(124, 128, 140),
		EmptyWellBg:     fb.RGB(9, 10, 12),
		EmptyWellBorder: fb.RGB(38, 40, 46),
		EmptyGlyph:      fb.RGB(68, 71, 80),
		EmptyGlyphSel:   fb.RGB(154, 158, 170),
		DockBg:          fb.RGB(15, 16, 19),
		DockBorder:      fb.RGB(66, 70, 80),
		CTABg:           fb.RGB(78, 82, 94),
		CTABorder:       fb.RGB(228, 232, 240),
		SliderLo:        fb.RGB(122, 126, 138),
		SliderHi:        fb.RGB(238, 240, 246),
		SliderEmpty:     fb.RGB(34, 36, 42),
		ConfirmBg:       fb.RGB(72, 24, 34),
		StatusBg:        fb.RGB(38, 40, 48),
		Swatch:          fb.RGB(184, 188, 198),
		QRBg:            fb.RGB(168, 174, 188),
		QRModule:        fb.RGB(14, 15, 20),
		QRFinder:        fb.RGB(46, 50, 62),
	},
	{
		ID:    ThemeForest,
		Label: "FOREST GREEN",

		BgBase:         [3]float64{4, 35, 18}, // #042312
		BgGlow:         [3]float64{12, 76, 38},
		BgTopTint:      [3]float64{2, 14, 7},
		MonoTop:        fb.RGB(94, 228, 138),
		MonoLeft:       fb.RGB(24, 152, 76),
		MonoRight:      fb.RGB(10, 78, 38),
		MonoDeepTop:    fb.RGB(134, 244, 168),
		MonoDeepLeft:   fb.RGB(38, 182, 94),
		MonoDeepRight:  fb.RGB(14, 98, 48),
		MonoSteelTop:   fb.RGB(238, 252, 243),
		MonoSteelLeft:  fb.RGB(164, 214, 182),
		MonoSteelRight: fb.RGB(68, 120, 88),
		WordOuter:      fb.RGB(18, 136, 66),
		WordRim:        fb.RGB(108, 236, 150),
		WordMid:        fb.RGB(224, 250, 232),
		WordBot:        fb.RGB(128, 228, 162),
		WordTM:         fb.RGB(112, 214, 148),
		SubText:        fb.RGB(224, 248, 232),
		TagText:        fb.RGB(106, 188, 136),
		ShadowTint:     fb.RGB(2, 18, 9),

		DimBase:         fb.RGB(2, 14, 7),
		DimTint:         [3]int{2, 8, 4},
		HeaderBg:        fb.RGB(7, 48, 25),
		HeaderRule:      fb.RGB(38, 186, 98),
		PanelBg:         fb.RGB(4, 35, 18), // #042312
		PanelBorder:     fb.RGB(52, 206, 112),
		PanelSheen:      fb.Color{R: 162, G: 248, B: 192, A: 110},
		PanelDivider:    fb.RGB(20, 102, 54),
		PillBg:          fb.RGB(12, 68, 36),
		PillBorder:      fb.RGB(42, 174, 92),
		PillText:        fb.RGB(172, 246, 198),
		RowSelBg:        fb.RGB(18, 118, 60),
		RowSelBorder:    fb.RGB(124, 242, 164),
		TextPrimary:     fb.RGB(238, 252, 243),
		TextSecondary:   fb.RGB(182, 226, 198),
		TextMuted:       fb.RGB(104, 172, 128),
		CardBg:          fb.RGB(8, 46, 24),
		CardBorder:      fb.RGB(24, 108, 58),
		CardRidge:       fb.RGB(14, 66, 36),
		CardSelBg:       fb.RGB(14, 72, 38),
		CardSelHalo:     fb.Color{R: 58, G: 218, B: 120, A: 190},
		CardPulseLo:     fb.RGB(94, 226, 142),
		CardPulseHi:     fb.RGB(198, 252, 216),
		EmptyCardBg:     fb.RGB(5, 32, 17),
		EmptyCardBorder: fb.RGB(18, 74, 40),
		EmptyCardRidge:  fb.RGB(10, 48, 26),
		EmptyCardSelBg:  fb.RGB(10, 52, 28),
		EmptyCardSelBdr: fb.RGB(50, 174, 96),
		EmptyWellBg:     fb.RGB(3, 22, 11),
		EmptyWellBorder: fb.RGB(16, 64, 34),
		EmptyGlyph:      fb.RGB(36, 106, 62),
		EmptyGlyphSel:   fb.RGB(82, 202, 124),
		DockBg:          fb.RGB(6, 40, 20),
		DockBorder:      fb.RGB(26, 114, 62),
		CTABg:           fb.RGB(20, 142, 70),
		CTABorder:       fb.RGB(166, 248, 194),
		SliderLo:        fb.RGB(28, 178, 88),
		SliderHi:        fb.RGB(178, 250, 202),
		SliderEmpty:     fb.RGB(14, 56, 32),
		ConfirmBg:       fb.RGB(64, 32, 34),
		StatusBg:        fb.RGB(12, 74, 38),
		Swatch:          fb.RGB(44, 198, 104),
		QRBg:            fb.RGB(94, 214, 134),
		QRModule:        fb.RGB(4, 35, 18), // #042312
		QRFinder:        fb.RGB(14, 92, 46),
	},
}

// AllThemes returns the 4 official GAYMBOIII system colorways in menu order.
func AllThemes() []ThemePalette {
	out := make([]ThemePalette, len(allThemes))
	copy(out, allThemes)
	return out
}

// ThemeByID returns the matching ThemePalette, defaulting to ThemePurple.
func ThemeByID(id ThemeID) ThemePalette {
	norm := ThemeID(strings.ToLower(strings.TrimSpace(string(id))))
	for _, t := range allThemes {
		if t.ID == norm {
			return t
		}
	}
	return allThemes[0]
}

// StepTheme cycles forward (+1) or backward (-1) through the 4 official themes.
func StepTheme(cur ThemeID, delta int) ThemePalette {
	idx := 0
	for i, t := range allThemes {
		if t.ID == cur {
			idx = i
			break
		}
	}
	n := len(allThemes)
	next := (idx + delta) % n
	if next < 0 {
		next += n
	}
	return allThemes[next]
}
