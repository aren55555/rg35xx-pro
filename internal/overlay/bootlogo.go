package overlay

import (
	"github.com/aren55555/rg35xx-pro/internal/artwork"
)

const (
	// BootLogoWidth and BootLogoHeight match the RG35XX Pro's 640x480 IPS panel.
	BootLogoWidth  = artwork.BootLogoWidth
	BootLogoHeight = artwork.BootLogoHeight
)

// GenerateBootLogoBMP delegates to internal/artwork so `cmd/artwork` and `rgtool overlay build`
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
