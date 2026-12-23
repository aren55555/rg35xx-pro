// Package simui embeds the static web UI assets served by the cmd/rgsim simulator.
package simui

import (
	"embed"
	"io/fs"
)

//go:embed web/*
var webFS embed.FS

// FS returns the embedded static filesystem for the RG35XX Pro simulator UI.
func FS() (fs.FS, error) {
	return fs.Sub(webFS, "web")
}
