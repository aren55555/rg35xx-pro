// Package overlay builds offline lockdown, direct-boot, and bootlogo overlay bundles for muOS.
package overlay

import (
	"github.com/aren55555/rg35xx-pro/internal/artwork"
)

// BootLogoWidth and BootLogoHeight match the RG35XX Pro's 640x480 IPS panel.
const (
	BootLogoWidth  = artwork.BootLogoWidth
	BootLogoHeight = artwork.BootLogoHeight
)

// GenerateBootLogoBMP delegates to internal/artwork so `cmd/artwork` and `gaymboiii-tool overlay build`
// share a single deterministic Silkscreen-rendered 640x480 24-bit BMP implementation.
func GenerateBootLogoBMP(title, subtitle string) []byte {
	bmp, err := artwork.RenderBootLogoBMP(artwork.BootLogoOptions{
		Title:    title,
		Subtitle: subtitle,
	})
	if err != nil {
		panic(err)
	}
	return bmp
}

// GenerateSplashPNG renders a 640x480 Silkscreen PNG (used by muOS musplash for shutdown,
// reboot, and secondary boot screens in the active theme's 640x480/image/ directory).
func GenerateSplashPNG(title, subtitle string) []byte {
	img, err := artwork.RenderBootLogo(artwork.BootLogoOptions{
		Title:    title,
		Subtitle: subtitle,
	})
	if err != nil {
		panic(err)
	}
	pngBytes, err := artwork.EncodePNG(img)
	if err != nil {
		panic(err)
	}
	return pngBytes
}
