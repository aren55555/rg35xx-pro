package main

import (
	"crypto/sha256"
	"encoding/hex"
	"flag"
	"fmt"
	"os"
	"path/filepath"

	"github.com/aren55555/rg35xx-pro/internal/artwork"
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
	title := flag.String("title", "GaymBoiii", "main boot screen wordmark")
	subtitle := flag.String("subtitle", "BOOTING...", "boot status text below wordmark")
	tagline := flag.String("tagline", "Created by arenpatel.com", "bottom credit line")
	flag.Parse()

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
