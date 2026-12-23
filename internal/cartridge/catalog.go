package cartridge

import (
	"crypto/ed25519"
	"errors"
	"fmt"
	"html"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"google.golang.org/protobuf/encoding/protojson"
	"google.golang.org/protobuf/proto"

	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

// CatalogOptions configures static GitHub Releases / GitHub Pages catalog generation.
type CatalogOptions struct {
	ArchivePaths  []string
	BaseURL       string // Base HTTPS URL where .gbcart.tar.gz files are hosted (e.g. GitHub Release download URL)
	CoverBaseURL  string // Optional base URL for covers/<id>.png (defaults to relative "covers/")
	PublisherID   string
	PublisherName string
	PrivateKey    ed25519.PrivateKey
	OutDir        string
	GeneratedAt   time.Time
}

// BuildCatalog verifies a set of signed .gbcart.tar.gz archives against PrivateKey, extracts
// cover PNGs, and writes catalog.pb, catalog.json, catalog.sig, and a mobile-ready index.html
// into opts.OutDir for hosting on GitHub Pages / GitHub Releases.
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

	pbBytes, err := proto.MarshalOptions{Deterministic: true}.Marshal(cat)
	if err != nil {
		return nil, fmt.Errorf("marshal catalog.pb: %w", err)
	}
	sigBytes := SignCatalog(pbBytes, opts.PrivateKey)
	jsonBytes, err := protojson.MarshalOptions{Multiline: true, Indent: "  ", EmitUnpopulated: true}.Marshal(cat)
	if err != nil {
		return nil, fmt.Errorf("marshal catalog.json: %w", err)
	}
	jsonBytes = append(jsonBytes, '\n')

	if err := os.WriteFile(filepath.Join(opts.OutDir, "catalog.pb"), pbBytes, 0o644); err != nil {
		return nil, err
	}
	if err := os.WriteFile(filepath.Join(opts.OutDir, "catalog.sig"), sigBytes, 0o644); err != nil {
		return nil, err
	}
	if err := os.WriteFile(filepath.Join(opts.OutDir, "catalog.json"), jsonBytes, 0o644); err != nil {
		return nil, err
	}
	if err := os.WriteFile(filepath.Join(opts.OutDir, "index.html"), []byte(renderCatalogHTML(cat)), 0o644); err != nil {
		return nil, err
	}
	return cat, nil
}

func renderCatalogHTML(cat *settingspb.CartridgeCatalog) string {
	var b strings.Builder
	b.WriteString(`<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>GAYMBOIII Cartridge Catalog</title>
<style>
  :root { --bg:#0c061a; --card:#170d2e; --bdr:#4a2a8c; --acc:#a86eff; --txt:#f3ecff; --mut:#a694cc; --ok:#5ce088; }
  * { box-sizing:border-box; }
  body { margin:0; padding:18px; background:radial-gradient(circle at top,#211044 0%,var(--bg) 65%); color:var(--txt); font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif; min-height:100vh; }
  .wrap { max-width:560px; margin:0 auto; }
  h1 { margin:0 0 6px; font-size:1.3rem; letter-spacing:0.06em; color:#d0b2ff; }
  .sub { color:var(--mut); font-size:0.86rem; margin-bottom:14px; line-height:1.45; }
  .card { background:var(--card); border:1px solid var(--bdr); border-radius:14px; padding:14px; margin-bottom:12px; display:flex; gap:12px; align-items:center; }
  .cover { width:96px; height:72px; border-radius:8px; border:1px solid var(--bdr); image-rendering:pixelated; flex:0 0 auto; background:#090414; }
  .meta { flex:1 1 auto; min-width:0; }
  .title { font-weight:800; font-size:1rem; }
  .badge { display:inline-block; font-size:0.7rem; font-weight:700; text-transform:uppercase; padding:2px 7px; border-radius:999px; background:rgba(168,110,255,0.18); border:1px solid rgba(168,110,255,0.45); color:#d0b2ff; margin-left:6px; vertical-align:middle; }
  .esrb { display:inline-block; font-size:0.7rem; font-weight:900; padding:2px 6px; border-radius:4px; background:#f3ecff; color:#0c061a; border:1px solid #d0b2ff; margin-left:6px; vertical-align:middle; letter-spacing:0.03em; }
  .desc { color:var(--mut); font-size:0.82rem; margin:4px 0 8px; }
  .dl { display:inline-block; padding:8px 12px; border-radius:9px; background:linear-gradient(135deg,#7c3aed,#a855f7); color:#fff; text-decoration:none; font-weight:700; font-size:0.82rem; }
  .pub { margin-top:16px; padding:12px; background:rgba(255,255,255,0.03); border:1px solid rgba(168,110,255,0.22); border-radius:10px; font-size:0.75rem; color:var(--mut); word-break:break-all; }
</style>
</head>
<body>
<div class="wrap">
  <h1>GAYMBOIII CARTRIDGE CATALOG</h1>
  <div class="sub">1. Tap <strong>Download Cartridge</strong> to save a signed <code>.gbcart.tar.gz</code> to your phone.<br>2. Open <strong>M &rarr; Parent Connect</strong> on GAYMBOIII, join Wi-Fi, and upload the cartridge in the Parent Portal.</div>
`)
	for _, e := range cat.Entries {
		m := e.Manifest
		kb := (e.ArchiveSizeBytes + 1023) / 1024
		desc := m.Summary
		if len(m.ContentDescriptors) > 0 {
			if desc != "" {
				desc += " · "
			}
			desc += strings.Join(m.ContentDescriptors, ", ")
		}
		_, _ = fmt.Fprintf(&b, `  <div class="card">
    <img class="cover" src="%s" alt="%s">
    <div class="meta">
      <div class="title">%s <span class="esrb" title="ESRB Rating">ESRB %s</span> <span class="badge">%s</span></div>
      <div class="desc">%s</div>
      <a class="dl" href="%s" download>Download v%s (%d KB)</a>
    </div>
  </div>
`,
			html.EscapeString(e.CoverUrl),
			html.EscapeString(m.Title),
			html.EscapeString(m.Title),
			html.EscapeString(ESRBRatingString(m.EsrbRating)),
			html.EscapeString(CategoryString(m.Category)),
			html.EscapeString(desc),
			html.EscapeString(e.DownloadUrl),
			html.EscapeString(m.Version),
			kb,
		)
	}
	_, _ = fmt.Fprintf(&b, `  <div class="pub">
    <strong>Publisher:</strong> %s (<code>%s</code>)<br>
    <strong>Ed25519 Public Key:</strong> <code>%s</code><br>
    <strong>Machine Index:</strong> <a href="catalog.json" style="color:#d0b2ff">catalog.json</a> &middot; <a href="catalog.pb" style="color:#d0b2ff">catalog.pb</a> &middot; <a href="catalog.sig" style="color:#d0b2ff">catalog.sig</a>
  </div>
</div>
</body>
</html>
`,
		html.EscapeString(cat.PublisherName),
		html.EscapeString(cat.PublisherId),
		html.EscapeString(cat.PublisherPubkeyHex),
	)
	return b.String()
}
