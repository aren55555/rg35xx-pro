package main

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"github.com/aren55555/rg35xx-pro/internal/artwork"
	"github.com/aren55555/rg35xx-pro/internal/fb"
)

func main() {
	if err := run(); err != nil {
		fmt.Fprintf(os.Stderr, "artwork error: %v\n", err)
		os.Exit(1)
	}
}

func run() error {
	outBMP := flag.String("out-bmp", ".build/artwork/bootlogo.bmp", "output path for 640x480 24-bit bootlogo.bmp")
	outPNG := flag.String("out-png", ".build/artwork/bootlogo.png", "optional output path for PNG preview (empty to skip)")
	exportWebTokens := flag.String("export-web-tokens", "", "if set, export exact ThemePalette tokens as TypeScript to this path and exit")
	title := flag.String("title", "GaymBoiii", "main boot screen wordmark")
	subtitle := flag.String("subtitle", "BOOTING...", "boot status text below wordmark")
	tagline := flag.String("tagline", "Created by arenpatel.com", "bottom credit line")
	flag.Parse()

	if *exportWebTokens != "" {
		return writeWebThemeTokens(*exportWebTokens)
	}

	img, err := artwork.RenderBootLogo(artwork.BootLogoOptions{
		Title:    *title,
		Subtitle: *subtitle,
		Tagline:  *tagline,
	})
	if err != nil {
		return err
	}

	if *outBMP != "" {
		bmp := artwork.EncodeBMP24(img)
		if err := writeArtifact(*outBMP, bmp); err != nil {
			return err
		}
		sum := sha256.Sum256(bmp)
		fmt.Printf("wrote %s (%d bytes, sha256=%s...)\n", *outBMP, len(bmp), hex.EncodeToString(sum[:])[:12])
	}

	if *outPNG != "" {
		pngBytes, err := artwork.EncodePNG(img)
		if err != nil {
			return err
		}
		if err := writeArtifact(*outPNG, pngBytes); err != nil {
			return err
		}
		fmt.Printf("wrote %s (%d bytes)\n", *outPNG, len(pngBytes))
	}

	return nil
}

func writeArtifact(path string, data []byte) error {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return fmt.Errorf("create dir for %s: %w", path, err)
	}
	if err := os.WriteFile(path, data, 0o644); err != nil {
		return fmt.Errorf("write %s: %w", path, err)
	}
	return nil
}

type webThemeToken struct {
	ID           string `json:"id"`
	ProtoKey     string `json:"protoKey"`
	Label        string `json:"label"`
	ShortLabel   string `json:"shortLabel"`
	Bg           string `json:"bg"`
	Glow         string `json:"glow"`
	Header       string `json:"header"`
	HeaderRule   string `json:"headerRule"`
	Panel        string `json:"panel"`
	PanelBorder  string `json:"panelBorder"`
	PanelSheen   string `json:"panelSheen"`
	Divider      string `json:"divider"`
	PillBg       string `json:"pillBg"`
	PillBorder   string `json:"pillBorder"`
	PillText     string `json:"pillText"`
	RowSel       string `json:"rowSel"`
	RowSelBorder string `json:"rowSelBorder"`
	Text         string `json:"text"`
	TextSec      string `json:"textSec"`
	Muted        string `json:"muted"`
	Card         string `json:"card"`
	CardBorder   string `json:"cardBorder"`
	CardRidge    string `json:"cardRidge"`
	CardSel      string `json:"cardSel"`
	Dock         string `json:"dock"`
	DockBorder   string `json:"dockBorder"`
	CTA          string `json:"cta"`
	CTABorder    string `json:"ctaBorder"`
	SliderLo     string `json:"sliderLo"`
	SliderHi     string `json:"sliderHi"`
	SliderEmpty  string `json:"sliderEmpty"`
	Swatch       string `json:"swatch"`
	MonoTop      string `json:"monoTop"`
	WordRim      string `json:"wordRim"`
	MonoDeep     string `json:"monoDeep"`
	Chrome       string `json:"chrome"`
	QRBg         string `json:"qrBg"`
	QRModule     string `json:"qrModule"`
	QRFinder     string `json:"qrFinder"`
}

func hexRGB(c fb.Color) string {
	return fmt.Sprintf("#%02x%02x%02x", c.R, c.G, c.B)
}

func hexF64(rgb [3]float64) string {
	clamp := func(v float64) uint8 {
		if v < 0 {
			return 0
		}
		if v > 255 {
			return 255
		}
		return uint8(v + 0.5)
	}
	return fmt.Sprintf("#%02x%02x%02x", clamp(rgb[0]), clamp(rgb[1]), clamp(rgb[2]))
}

func rgbaCSS(c fb.Color) string {
	return fmt.Sprintf("rgba(%d, %d, %d, %.2f)", c.R, c.G, c.B, float64(c.A)/255.0)
}

func writeWebThemeTokens(outPath string) error {
	themes := artwork.AllThemes()
	tokens := make([]webThemeToken, 0, len(themes))
	for _, p := range themes {
		id := string(p.ID)
		short := strings.ToUpper(id[:1]) + id[1:]
		glowRGB := [3]float64{
			p.BgBase[0] + p.BgGlow[0]*0.72,
			p.BgBase[1] + p.BgGlow[1]*0.72,
			p.BgBase[2] + p.BgGlow[2]*0.72,
		}
		tokens = append(tokens, webThemeToken{
			ID:           id,
			ProtoKey:     "COLOR_THEME_" + strings.ToUpper(id),
			Label:        p.Label,
			ShortLabel:   short,
			Bg:           hexF64(p.BgBase),
			Glow:         hexF64(glowRGB),
			Header:       hexRGB(p.HeaderBg),
			HeaderRule:   hexRGB(p.HeaderRule),
			Panel:        hexRGB(p.PanelBg),
			PanelBorder:  hexRGB(p.PanelBorder),
			PanelSheen:   rgbaCSS(p.PanelSheen),
			Divider:      hexRGB(p.PanelDivider),
			PillBg:       hexRGB(p.PillBg),
			PillBorder:   hexRGB(p.PillBorder),
			PillText:     hexRGB(p.PillText),
			RowSel:       hexRGB(p.RowSelBg),
			RowSelBorder: hexRGB(p.RowSelBorder),
			Text:         hexRGB(p.TextPrimary),
			TextSec:      hexRGB(p.TextSecondary),
			Muted:        hexRGB(p.TextMuted),
			Card:         hexRGB(p.CardBg),
			CardBorder:   hexRGB(p.CardBorder),
			CardRidge:    hexRGB(p.CardRidge),
			CardSel:      hexRGB(p.CardSelBg),
			Dock:         hexRGB(p.DockBg),
			DockBorder:   hexRGB(p.DockBorder),
			CTA:          hexRGB(p.CTABg),
			CTABorder:    hexRGB(p.CTABorder),
			SliderLo:     hexRGB(p.SliderLo),
			SliderHi:     hexRGB(p.SliderHi),
			SliderEmpty:  hexRGB(p.SliderEmpty),
			Swatch:       hexRGB(p.Swatch),
			MonoTop:      hexRGB(p.MonoTop),
			WordRim:      hexRGB(p.WordRim),
			MonoDeep:     hexRGB(p.MonoDeepLeft),
			Chrome:       hexRGB(p.MonoSteelTop),
			QRBg:         hexRGB(p.QRBg),
			QRModule:     hexRGB(p.QRModule),
			QRFinder:     hexRGB(p.QRFinder),
		})
	}
	rawJSON, err := json.MarshalIndent(tokens, "", "  ")
	if err != nil {
		return fmt.Errorf("marshal web theme tokens: %w", err)
	}
	var buf bytes.Buffer
	buf.WriteString("// Code generated by cmd/artwork --export-web-tokens from internal/artwork/theme.go. DO NOT EDIT.\n\n")
	buf.WriteString("export interface ThemePalette {\n")
	buf.WriteString("  id: string;\n  protoKey: string;\n  label: string;\n  shortLabel: string;\n")
	buf.WriteString("  bg: string;\n  glow: string;\n  header: string;\n  headerRule: string;\n")
	buf.WriteString("  panel: string;\n  panelBorder: string;\n  panelSheen: string;\n  divider: string;\n")
	buf.WriteString("  pillBg: string;\n  pillBorder: string;\n  pillText: string;\n  rowSel: string;\n")
	buf.WriteString("  rowSelBorder: string;\n  text: string;\n  textSec: string;\n  muted: string;\n")
	buf.WriteString("  card: string;\n  cardBorder: string;\n  cardRidge: string;\n  cardSel: string;\n")
	buf.WriteString("  dock: string;\n  dockBorder: string;\n  cta: string;\n  ctaBorder: string;\n")
	buf.WriteString("  sliderLo: string;\n  sliderHi: string;\n  sliderEmpty: string;\n  swatch: string;\n")
	buf.WriteString("  monoTop: string;\n  wordRim: string;\n  monoDeep: string;\n  chrome: string;\n")
	buf.WriteString("  qrBg: string;\n  qrModule: string;\n  qrFinder: string;\n}\n\n")
	buf.WriteString("export const THEMES: readonly ThemePalette[] = ")
	buf.Write(rawJSON)
	buf.WriteString(";\n\n")
	buf.WriteString("export const THEME_BY_PROTO: Readonly<Record<string, ThemePalette>> = Object.fromEntries(\n")
	buf.WriteString("  THEMES.map((t) => [t.protoKey, t])\n);\n")

	if err := writeArtifact(outPath, buf.Bytes()); err != nil {
		return err
	}
	fmt.Printf("wrote %s (%d themes)\n", outPath, len(tokens))
	return nil
}
