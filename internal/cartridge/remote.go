package cartridge

import (
	"bytes"
	"context"
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

const (
	// MaxCatalogBytes caps a downloaded RSS 2.0 feed payload (4 MiB).
	MaxCatalogBytes int64 = 4 << 20
)

// VerifyCatalog checks an RSS 2.0 CartridgeCatalog + Ed25519 signature against enabled publishers in keyring.
func (k Keyring) VerifyCatalog(cat *settingspb.CartridgeCatalog, sigRaw []byte) (*settingspb.TrustedPublisher, error) {
	if cat == nil {
		return nil, errors.New("nil cartridge catalog")
	}
	if len(sigRaw) != ed25519.SignatureSize {
		return nil, fmt.Errorf("invalid feed signature size %d (expected %d)", len(sigRaw), ed25519.SignatureSize)
	}
	wantHex := strings.ToLower(strings.TrimSpace(cat.PublisherPubkeyHex))
	if wantHex != "" {
		if _, err := ParsePublicKeyHex(wantHex); err != nil {
			return nil, fmt.Errorf("feed publisher_pubkey_hex invalid: %w", err)
		}
	}

	matchedDisabled := false
	for _, p := range k.Publishers {
		if p == nil {
			continue
		}
		pubHex := strings.ToLower(strings.TrimSpace(p.Ed25519PubkeyHex))
		if pubHex == "" {
			continue
		}
		if wantHex != "" && pubHex != wantHex {
			continue
		}
		pub, err := ParsePublicKeyHex(pubHex)
		if err != nil {
			continue
		}
		if VerifyRSSCatalog(cat, sigRaw, pub) {
			if !p.Enabled {
				matchedDisabled = true
				continue
			}
			return p, nil
		}
	}
	if matchedDisabled {
		return nil, fmt.Errorf("feed publisher %q is disabled in device keyring", cat.PublisherId)
	}
	if wantHex != "" {
		return nil, fmt.Errorf("untrusted or invalid RSS feed signature for publisher %q (%s...)", cat.PublisherId, wantHex[:min(12, len(wantHex))])
	}
	return nil, errors.New("RSS feed signature did not verify against any enabled trusted publisher")
}

// FetchCatalog downloads a signed GAYMBOIII RSS 2.0 feed (feed.xml) from feedURL,
// verifies its Ed25519 <gb:signature> against keyring, and resolves relative
// enclosure and cover URLs against the feed's base URL.
func FetchCatalog(ctx context.Context, client *http.Client, feedURL string, keyring Keyring) (*settingspb.CartridgeCatalog, *settingspb.TrustedPublisher, error) {
	baseURL, resolvedFeedURL, err := resolveFeedEndpoint(feedURL)
	if err != nil {
		return nil, nil, err
	}
	if client == nil {
		client = &http.Client{Timeout: 15 * time.Second}
	}

	xmlBytes, err := httpGetLimited(ctx, client, resolvedFeedURL, MaxCatalogBytes)
	if err != nil {
		return nil, nil, fmt.Errorf("fetch %s: %w", resolvedFeedURL, err)
	}

	cat, sigBytes, err := ParseRSSCatalog(xmlBytes)
	if err != nil {
		return nil, nil, err
	}

	// Verify Ed25519 signature BEFORE resolving relative URLs so signed relative paths match.
	pub, err := keyring.VerifyCatalog(cat, sigBytes)
	if err != nil {
		return nil, nil, err
	}

	// Normalize relative URLs against baseURL so callers always receive absolute URLs.
	for _, entry := range cat.Entries {
		if entry == nil || entry.Manifest == nil {
			continue
		}
		if entry.DownloadUrl != "" {
			if abs, err := resolveRelativeURL(baseURL, entry.DownloadUrl); err == nil {
				entry.DownloadUrl = abs
			}
		}
		if entry.CoverUrl != "" {
			if abs, err := resolveRelativeURL(baseURL, entry.CoverUrl); err == nil {
				entry.CoverUrl = abs
			}
		}
	}
	return cat, pub, nil
}

// Discover queries all enabled catalog URLs from keyring (plus fallbackURL if set), or only
// overrideURL when non-empty, verifies each catalog's Ed25519 signature, and diffs entries
// against store.List().
func Discover(ctx context.Context, client *http.Client, keyring Keyring, store *Store, fallbackURL, overrideURL string) ([]*settingspb.DiscoveredCartridge, []*settingspb.CatalogError) {
	type target struct {
		pubID string
		url   string
	}
	var targets []target
	seenURL := make(map[string]struct{})
	addTarget := func(pubID, raw string) {
		u := strings.TrimSpace(raw)
		if u == "" {
			return
		}
		if _, dup := seenURL[u]; dup {
			return
		}
		seenURL[u] = struct{}{}
		targets = append(targets, target{pubID: pubID, url: u})
	}

	if strings.TrimSpace(overrideURL) != "" {
		addTarget("", overrideURL)
	} else {
		for _, p := range keyring.Publishers {
			if p != nil && p.Enabled && strings.TrimSpace(p.CatalogUrl) != "" {
				addTarget(p.Id, p.CatalogUrl)
			}
		}
		if strings.TrimSpace(fallbackURL) != "" {
			addTarget("", fallbackURL)
		}
	}

	installedMap := make(map[string]Installed)
	if store != nil {
		if list, err := store.List(); err == nil {
			for _, inst := range list {
				installedMap[inst.Manifest.Id] = inst
			}
		}
	}

	var discovered []*settingspb.DiscoveredCartridge
	var catErrs []*settingspb.CatalogError

	for _, tgt := range targets {
		cat, pub, err := FetchCatalog(ctx, client, tgt.url, keyring)
		if err != nil {
			catErrs = append(catErrs, &settingspb.CatalogError{
				PublisherId: tgt.pubID,
				CatalogUrl:  tgt.url,
				Error:       err.Error(),
			})
			continue
		}
		for _, entry := range cat.Entries {
			if entry == nil || entry.Manifest == nil {
				continue
			}
			status := settingspb.RemoteCartridgeStatus_REMOTE_CARTRIDGE_STATUS_AVAILABLE
			var instVer string
			var instCode uint32
			if inst, ok := installedMap[entry.Manifest.Id]; ok {
				instVer = inst.Manifest.Version
				instCode = inst.Manifest.VersionCode
				if entry.Manifest.VersionCode > inst.Manifest.VersionCode {
					status = settingspb.RemoteCartridgeStatus_REMOTE_CARTRIDGE_STATUS_UPDATE_AVAILABLE
				} else {
					status = settingspb.RemoteCartridgeStatus_REMOTE_CARTRIDGE_STATUS_INSTALLED
				}
			}
			discovered = append(discovered, &settingspb.DiscoveredCartridge{
				Entry:                entry,
				PublisherId:          pub.Id,
				PublisherName:        pub.Name,
				CatalogUrl:           tgt.url,
				Status:               status,
				InstalledVersion:     instVer,
				InstalledVersionCode: instCode,
			})
		}
	}
	return discovered, catErrs
}

// InstallFromCatalog fetches and verifies catalogURL, locates cartridgeID, downloads its
// .gbcart.tar.gz archive, checks outer archive_sha256, and installs it atomically into store
// (which independently verifies inner Ed25519 cartridge.sig + per-file SHA-256 digests).
func InstallFromCatalog(ctx context.Context, client *http.Client, catalogURL, cartridgeID string, keyring Keyring, store *Store, opts VerifyOptions) (Installed, *settingspb.TrustedPublisher, error) {
	if store == nil {
		return Installed{}, nil, errors.New("cartridge store is nil")
	}
	if !IsValidID(cartridgeID) {
		return Installed{}, nil, fmt.Errorf("invalid cartridge id %q", cartridgeID)
	}
	if client == nil {
		client = &http.Client{Timeout: 90 * time.Second}
	}

	cat, _, err := FetchCatalog(ctx, client, catalogURL, keyring)
	if err != nil {
		return Installed{}, nil, err
	}

	var match *settingspb.CatalogEntry
	for _, entry := range cat.Entries {
		if entry != nil && entry.Manifest != nil && entry.Manifest.Id == cartridgeID {
			match = entry
			break
		}
	}
	if match == nil {
		return Installed{}, nil, fmt.Errorf("cartridge %q not found in catalog %s", cartridgeID, catalogURL)
	}
	if strings.TrimSpace(match.DownloadUrl) == "" {
		return Installed{}, nil, fmt.Errorf("catalog entry %q has empty download_url", cartridgeID)
	}

	opts = opts.withDefaults()
	arcBytes, err := httpGetLimited(ctx, client, match.DownloadUrl, opts.MaxCompressedBytes)
	if err != nil {
		return Installed{}, nil, fmt.Errorf("download %s: %w", match.DownloadUrl, err)
	}

	if expected := strings.ToLower(strings.TrimSpace(match.ArchiveSha256)); expected != "" {
		sum := sha256.Sum256(arcBytes)
		got := hex.EncodeToString(sum[:])
		if got != expected {
			return Installed{}, nil, fmt.Errorf("downloaded archive sha256 mismatch for %s: got %s, catalog expects %s", cartridgeID, got, expected)
		}
	}

	return store.InstallArchive(bytes.NewReader(arcBytes), keyring, opts)
}

func resolveFeedEndpoint(raw string) (baseURL *url.URL, feedURL string, err error) {
	s := strings.TrimSpace(raw)
	if s == "" {
		return nil, "", errors.New("RSS feed URL is empty")
	}
	u, err := url.Parse(s)
	if err != nil || (u.Scheme != "http" && u.Scheme != "https") || u.Host == "" {
		return nil, "", fmt.Errorf("RSS feed URL must be http:// or https:// (got %q)", raw)
	}

	p := u.Path
	// If the caller supplied a site directory (e.g. https://host/rg35xx-pro/ or /index.html),
	// automatically resolve to feed.xml inside that directory. If they supplied an explicit
	// feed path (e.g. /feed.xml, /games.rss, /rss), fetch that URL directly!
	switch {
	case p == "" || strings.HasSuffix(p, "/"):
		if p == "" {
			p = "/"
		}
		base := *u
		base.Path = p
		base.RawQuery = ""
		base.Fragment = ""
		ref, _ := url.Parse(RSSFeedFilename)
		return &base, base.ResolveReference(ref).String(), nil
	case strings.HasSuffix(p, "/index.html"):
		base := *u
		base.Path = strings.TrimSuffix(p, "index.html")
		base.RawQuery = ""
		base.Fragment = ""
		ref, _ := url.Parse(RSSFeedFilename)
		return &base, base.ResolveReference(ref).String(), nil
	default:
		// Check if last path segment looks like a file (has a dot like feed.xml / games.rss)
		// vs a bare directory path without trailing slash (like /rg35xx-pro).
		slash := strings.LastIndex(p, "/")
		lastSeg := p[slash+1:]
		if !strings.Contains(lastSeg, ".") && !strings.EqualFold(lastSeg, "rss") && !strings.EqualFold(lastSeg, "feed") {
			base := *u
			base.Path = p + "/"
			base.RawQuery = ""
			base.Fragment = ""
			ref, _ := url.Parse(RSSFeedFilename)
			return &base, base.ResolveReference(ref).String(), nil
		}
		base := *u
		base.Path = p[:slash+1]
		base.RawQuery = ""
		base.Fragment = ""
		return &base, u.String(), nil
	}
}

func resolveRelativeURL(base *url.URL, raw string) (string, error) {
	ref, err := url.Parse(strings.TrimSpace(raw))
	if err != nil {
		return "", err
	}
	return base.ResolveReference(ref).String(), nil
}

func httpGetLimited(ctx context.Context, client *http.Client, targetURL string, maxBytes int64) ([]byte, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, targetURL, http.NoBody)
	if err != nil {
		return nil, err
	}
	req.Header.Set("Accept", "application/rss+xml, application/xml, text/xml;q=0.9, */*;q=0.5")
	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer func() { _ = resp.Body.Close() }()
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("HTTP %d", resp.StatusCode)
	}
	data, err := io.ReadAll(io.LimitReader(resp.Body, maxBytes+1))
	if err != nil {
		return nil, err
	}
	if int64(len(data)) > maxBytes {
		return nil, fmt.Errorf("response exceeds limit of %d bytes", maxBytes)
	}
	return data, nil
}
