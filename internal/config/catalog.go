package config

import (
	"errors"
	"fmt"
	"os"
	"strings"
	"sync"

	"github.com/BurntSushi/toml"

	configdata "github.com/aren55555/rg35xx-pro/config"
)

// CatalogConfig mirrors config/catalog.toml.
type CatalogConfig struct {
	Catalog CatalogSpec `toml:"catalog"`
}

// CatalogSpec defines the public hosting domain for the storefront, RSS feed, and XML namespace.
type CatalogSpec struct {
	Domain        string   `toml:"domain"`
	LegacyDomains []string `toml:"legacy_domains"`
}

// SiteURL returns the canonical HTTPS origin URL (e.g. "https://games.example.com/").
func (c CatalogSpec) SiteURL() string {
	return "https://" + strings.TrimSpace(c.Domain) + "/"
}

// FeedURL returns the canonical RSS 2.0 feed URL (e.g. "https://games.example.com/feed.xml").
func (c CatalogSpec) FeedURL() string {
	return "https://" + strings.TrimSpace(c.Domain) + "/feed.xml"
}

// RSSNamespace returns the XML namespace URI for gb:* cartridge feed elements.
func (c CatalogSpec) RSSNamespace() string {
	return "https://" + strings.TrimSpace(c.Domain) + "/ns/cartridge/1.0"
}

// IsLegacyURL reports whether rawURL points to any retired domain listed in legacy_domains.
func (c CatalogSpec) IsLegacyURL(rawURL string) bool {
	u := strings.ToLower(strings.TrimSpace(rawURL))
	if u == "" {
		return false
	}
	for _, legacy := range c.LegacyDomains {
		l := strings.ToLower(strings.TrimSpace(legacy))
		if l != "" && strings.Contains(u, l) {
			return true
		}
	}
	return false
}

// Validate enforces strict non-empty domain rules for catalog.toml.
func (c CatalogConfig) Validate() error {
	var errs []error
	d := strings.TrimSpace(c.Catalog.Domain)
	if d == "" {
		errs = append(errs, errors.New("catalog.domain is required"))
	} else {
		if strings.Contains(d, "://") || strings.Contains(d, "/") || strings.ContainsAny(d, " \t\r\n") {
			errs = append(errs, fmt.Errorf("catalog.domain must be a bare hostname without scheme or path, got %q", d))
		}
		if !strings.Contains(d, ".") {
			errs = append(errs, fmt.Errorf("catalog.domain must be a valid hostname, got %q", d))
		}
	}
	return errors.Join(errs...)
}

// ParseCatalog parses and validates catalog.toml bytes.
func ParseCatalog(raw []byte) (CatalogConfig, error) {
	var cfg CatalogConfig
	md, err := toml.Decode(string(raw), &cfg)
	if err != nil {
		return CatalogConfig{}, fmt.Errorf("parse catalog.toml: %w", err)
	}
	if undecoded := md.Undecoded(); len(undecoded) > 0 {
		return CatalogConfig{}, fmt.Errorf("unknown catalog.toml keys: %v", undecoded)
	}
	if err := cfg.Validate(); err != nil {
		return CatalogConfig{}, err
	}
	return cfg, nil
}

// LoadCatalog reads and validates a catalog.toml file from disk.
func LoadCatalog(path string) (CatalogConfig, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return CatalogConfig{}, fmt.Errorf("read %s: %w", path, err)
	}
	return ParseCatalog(raw)
}

var (
	defaultCatalogOnce sync.Once
	defaultCatalogSpec CatalogSpec
)

// DefaultCatalog returns the validated CatalogSpec embedded from config/catalog.toml.
func DefaultCatalog() CatalogSpec {
	defaultCatalogOnce.Do(func() {
		cfg, err := ParseCatalog(configdata.CatalogTOML)
		if err != nil {
			panic("invalid embedded config/catalog.toml: " + err.Error())
		}
		defaultCatalogSpec = cfg.Catalog
	})
	return defaultCatalogSpec
}
