package cartridge

import (
	"crypto/ed25519"
	_ "embed"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

//go:embed storefrontdist/index.html
var storefrontHTML []byte

//go:embed simdist/rg35xx-pro-sim.js
var simBundleJS []byte

// CatalogOptions configures static RSS 2.0 cartridge feed generation.
type CatalogOptions struct {
	ArchivePaths  []string
	BaseURL       string // Base HTTPS URL where .gbcart.tar.gz files are hosted (e.g. GitHub Release download URL)
	CoverBaseURL  string // Optional base URL for covers/<id>.png (defaults to relative "covers/")
	SiteURL       string // Optional public web page URL for RSS <channel><link>
	PublisherID   string
	PublisherName string
	ToolCommit    string // Optional git commit SHA of the gaymboiii-tool binary generating the catalog
	SourceCommit  string // Optional git commit SHA of the source repository building the library
	PrivateKey    ed25519.PrivateKey
	OutDir        string
	GeneratedAt   time.Time
}

// BuildCatalog verifies a set of signed .gbcart.tar.gz archives against PrivateKey, extracts
// cover PNGs, and writes a signed RSS 2.0 feed (feed.xml) plus a mobile-ready index.html
// into opts.OutDir for hosting on GitHub Pages / GitHub Releases or any static web server.
func BuildCatalog(opts CatalogOptions) (*settingspb.CartridgeCatalog, error) {
	if len(opts.ArchivePaths) == 0 {
		return nil, errors.New("at least one .gbcart.tar.gz archive is required")
	}
	if len(opts.PrivateKey) != ed25519.PrivateKeySize {
		return nil, errors.New("valid Ed25519 private key is required to sign catalog")
	}
	if strings.TrimSpace(opts.OutDir) == "" {
		return nil, errors.New("out dir is required")
	}

	pub, err := PublicKeyFromPrivate(opts.PrivateKey)
	if err != nil {
		return nil, err
	}
	pubHex := PublicKeyHex(pub)
	pubID := strings.TrimSpace(opts.PublisherID)
	if pubID == "" {
		pubID = BuiltinPublisherID
	}
	pubName := strings.TrimSpace(opts.PublisherName)
	if pubName == "" {
		pubName = BuiltinPublisherName
	}

	keyring := Keyring{
		Publishers: []*settingspb.TrustedPublisher{
			{
				Id:               pubID,
				Name:             pubName,
				Ed25519PubkeyHex: pubHex,
				Enabled:          true,
			},
		},
	}

	coversDir := filepath.Join(opts.OutDir, "covers")
	if err := os.MkdirAll(coversDir, 0o755); err != nil {
		return nil, fmt.Errorf("create catalog covers dir: %w", err)
	}
	cartsDir := filepath.Join(opts.OutDir, "cartridges")
	if err := os.MkdirAll(cartsDir, 0o755); err != nil {
		return nil, fmt.Errorf("create catalog cartridges dir: %w", err)
	}
	simDir := filepath.Join(opts.OutDir, "sim")
	if err := os.MkdirAll(simDir, 0o755); err != nil {
		return nil, fmt.Errorf("create catalog sim dir: %w", err)
	}

	baseURL := strings.TrimRight(strings.TrimSpace(opts.BaseURL), "/")
	coverBase := strings.TrimRight(strings.TrimSpace(opts.CoverBaseURL), "/")

	entries := make([]*settingspb.CatalogEntry, 0, len(opts.ArchivePaths))
	for _, arcPath := range opts.ArchivePaths {
		manifest, manifestRaw, sigRaw, err := InspectArchive(arcPath)
		if err != nil {
			return nil, fmt.Errorf("inspect %s: %w", arcPath, err)
		}
		if err := ValidateManifest(manifest); err != nil {
			return nil, fmt.Errorf("validate %s: %w", arcPath, err)
		}
		if _, err := keyring.Verify(manifest, manifestRaw, sigRaw); err != nil {
			return nil, fmt.Errorf("verify signature of %s: %w", arcPath, err)
		}

		arcSum, arcSize, err := hashFile(arcPath)
		if err != nil {
			return nil, err
		}

		coverBytes, err := ExtractCoverFromArchive(arcPath, manifest.CoverPath)
		if err != nil {
			return nil, fmt.Errorf("extract cover from %s: %w", arcPath, err)
		}
		coverFileName := manifest.Id + ".png"
		if err := os.WriteFile(filepath.Join(coversDir, coverFileName), coverBytes, 0o644); err != nil {
			return nil, fmt.Errorf("write cover %s: %w", coverFileName, err)
		}

		// Mirror the verified cartridge archive into OutDir/cartridges/<id>.gbcart.tar.gz so
		// the browser RG35XX Pro simulator can fetch and boot it same-origin without CORS issues.
		arcRaw, err := os.ReadFile(arcPath)
		if err != nil {
			return nil, fmt.Errorf("read cartridge archive %s: %w", arcPath, err)
		}
		if err := os.WriteFile(filepath.Join(cartsDir, manifest.Id+ArchiveExtension), arcRaw, 0o644); err != nil {
			return nil, fmt.Errorf("write mirrored cartridge %s: %w", manifest.Id, err)
		}

		fileName := filepath.Base(arcPath)
		dlURL := fileName
		if baseURL != "" {
			dlURL = baseURL + "/" + fileName
		}
		covURL := "covers/" + coverFileName
		if coverBase != "" {
			covURL = coverBase + "/" + coverFileName
		}

		entries = append(entries, &settingspb.CatalogEntry{
			Manifest:         manifest,
			DownloadUrl:      dlURL,
			ArchiveSha256:    arcSum,
			ArchiveSizeBytes: arcSize,
			CoverUrl:         covURL,
		})
	}

	sort.Slice(entries, func(i, j int) bool {
		wi, wj := entries[i].Manifest.SortWeight, entries[j].Manifest.SortWeight
		if wi != wj {
			return wi < wj
		}
		ti := strings.ToLower(entries[i].Manifest.Title)
		tj := strings.ToLower(entries[j].Manifest.Title)
		if ti != tj {
			return ti < tj
		}
		return entries[i].Manifest.Id < entries[j].Manifest.Id
	})

	genAt := opts.GeneratedAt
	if genAt.IsZero() {
		genAt = time.Now().UTC()
	}

	cat := &settingspb.CartridgeCatalog{
		FormatVersion:      CurrentFormatVersion,
		PublisherId:        pubID,
		PublisherName:      pubName,
		PublisherPubkeyHex: pubHex,
		GeneratedAtUnixSec: genAt.Unix(),
		Entries:            entries,
	}

	rssBytes, err := MarshalRSSCatalogWithMeta(cat, RSSMeta{
		SiteLink:     opts.SiteURL,
		ToolCommit:   opts.ToolCommit,
		SourceCommit: opts.SourceCommit,
	}, opts.PrivateKey)
	if err != nil {
		return nil, err
	}
	if err := os.WriteFile(filepath.Join(opts.OutDir, RSSFeedFilename), rssBytes, 0o644); err != nil {
		return nil, err
	}
	if err := os.WriteFile(filepath.Join(opts.OutDir, "index.html"), storefrontHTML, 0o644); err != nil {
		return nil, err
	}
	if err := os.WriteFile(filepath.Join(simDir, "rg35xx-pro-sim.js"), simBundleJS, 0o644); err != nil {
		return nil, err
	}
	return cat, nil
}
