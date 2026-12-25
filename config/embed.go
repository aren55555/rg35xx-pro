// Package configdata embeds repository configuration TOML files for runtime defaults.
package configdata

import _ "embed"

// CatalogTOML is the embedded canonical config/catalog.toml compiled into Go binaries.
//
//go:embed catalog.toml
var CatalogTOML []byte
