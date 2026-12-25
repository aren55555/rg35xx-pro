package cartridge

import (
	"bytes"
	"crypto/ed25519"
	"encoding/hex"
	"encoding/xml"
	"errors"
	"fmt"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/config"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

const (
	// RSSFeedFilename is the default filename for a hosted GAYMBOIII RSS 2.0 game feed.
	RSSFeedFilename = "feed.xml"
	// RSSSignatureDomainPrefix domain-separates RSS 2.0 cartridge feed signatures.
	RSSSignatureDomainPrefix = "gaymboiii-rss-v1\n"
)

// RSSNamespace is the canonical XML namespace for GAYMBOIII cartridge RSS 2.0 feeds,
// derived from config/catalog.toml.
var RSSNamespace = config.DefaultCatalog().RSSNamespace()

// CanonicalRSSSigningPayload builds the deterministic domain-separated signing message
// for a CartridgeCatalog serialized as RSS 2.0. Signing the canonical fields (rather than
// raw XML bytes) lets feeds survive XML formatting/CDN rewrites while still authenticating
// every security-critical publisher and cartridge field.
func CanonicalRSSSigningPayload(cat *settingspb.CartridgeCatalog) []byte {
	var b strings.Builder
	b.WriteString(RSSSignatureDomainPrefix)
	fmt.Fprintf(&b, "publisher:%s|%s\n",
		strings.TrimSpace(cat.GetPublisherId()),
		strings.ToLower(strings.TrimSpace(cat.GetPublisherPubkeyHex())),
	)

	entries := make([]*settingspb.CatalogEntry, 0, len(cat.GetEntries()))
	for _, e := range cat.GetEntries() {
		if e != nil && e.Manifest != nil {
			entries = append(entries, e)
		}
	}
	sort.Slice(entries, func(i, j int) bool {
		if entries[i].Manifest.Id != entries[j].Manifest.Id {
			return entries[i].Manifest.Id < entries[j].Manifest.Id
		}
		return entries[i].Manifest.VersionCode < entries[j].Manifest.VersionCode
	})

	for _, e := range entries {
		m := e.Manifest
		descs := make([]string, 0, len(m.ContentDescriptors))
		for _, d := range m.ContentDescriptors {
			if s := strings.TrimSpace(d); s != "" {
				descs = append(descs, s)
			}
		}
		fmt.Fprintf(&b, "item:%s|%s|%d|%s|%s|%s|%s|%d|%s|%d|%s|%s\n",
			strings.TrimSpace(m.Id),
			strings.TrimSpace(m.Version),
			m.VersionCode,
			ESRBRatingString(m.EsrbRating),
			strings.Join(descs, ","),
			CategoryString(m.Category),
			RuntimeString(m.Runtime),
			m.SortWeight,
			strings.ToLower(strings.TrimSpace(e.ArchiveSha256)),
			e.ArchiveSizeBytes,
			strings.TrimSpace(e.DownloadUrl),
			strings.TrimSpace(e.CoverUrl),
		)
	}
	return []byte(b.String())
}

// SignRSSCatalog produces a 64-byte Ed25519 signature over cat's canonical RSS payload.
func SignRSSCatalog(cat *settingspb.CartridgeCatalog, priv ed25519.PrivateKey) []byte {
	return ed25519.Sign(priv, CanonicalRSSSigningPayload(cat))
}

// VerifyRSSCatalog verifies a 64-byte Ed25519 signature over cat's canonical RSS payload.
func VerifyRSSCatalog(cat *settingspb.CartridgeCatalog, sig []byte, pub ed25519.PublicKey) bool {
	if cat == nil || len(sig) != ed25519.SignatureSize || len(pub) != ed25519.PublicKeySize {
		return false
	}
	return ed25519.Verify(pub, CanonicalRSSSigningPayload(cat), sig)
}

// --- XML Marshaling types (explicit gb: prefix for clean, standard RSS 2.0 output) ---

type rssOutDoc struct {
	XMLName xml.Name      `xml:"rss"`
	Version string        `xml:"version,attr"`
	XMLNSGB string        `xml:"xmlns:gb,attr"`
	Channel rssOutChannel `xml:"channel"`
}

// RSSMeta carries optional channel-level publishing and commit provenance metadata
// emitted in the RSS 2.0 <channel> element.
type RSSMeta struct {
	SiteLink     string
	ToolCommit   string
	SourceCommit string
}

type rssOutChannel struct {
	Title         string       `xml:"title"`
	Link          string       `xml:"link,omitempty"`
	Description   string       `xml:"description"`
	Generator     string       `xml:"generator,omitempty"`
	LastBuildDate string       `xml:"lastBuildDate,omitempty"`
	PublisherID   string       `xml:"gb:publisherId"`
	PubKeyHex     string       `xml:"gb:pubkey"`
	ToolCommit    string       `xml:"gb:toolCommit,omitempty"`
	SourceCommit  string       `xml:"gb:sourceCommit,omitempty"`
	SignatureHex  string       `xml:"gb:signature"`
	Items         []rssOutItem `xml:"item"`
}

type rssOutEnclosure struct {
	URL    string `xml:"url,attr"`
	Length uint64 `xml:"length,attr"`
	Type   string `xml:"type,attr"`
}

type rssOutCover struct {
	URL string `xml:"url,attr"`
}

type rssOutItem struct {
	Title              string          `xml:"title"`
	GUID               rssOutGUID      `xml:"guid"`
	Description        string          `xml:"description"`
	PubDate            string          `xml:"pubDate,omitempty"`
	Enclosure          rssOutEnclosure `xml:"enclosure"`
	ID                 string          `xml:"gb:id"`
	Version            string          `xml:"gb:version"`
	VersionCode        uint32          `xml:"gb:versionCode"`
	ESRB               string          `xml:"gb:esrb"`
	ContentDescriptors []string        `xml:"gb:contentDescriptor,omitempty"`
	Category           string          `xml:"gb:category"`
	Runtime            string          `xml:"gb:runtime"`
	SortWeight         int32           `xml:"gb:sortWeight"`
	Cover              *rssOutCover    `xml:"gb:cover,omitempty"`
	SHA256             string          `xml:"gb:sha256"`
}

type rssOutGUID struct {
	IsPermaLink bool   `xml:"isPermaLink,attr"`
	Value       string `xml:",chardata"`
}

// MarshalRSSCatalog encodes cat into a standard RSS 2.0 XML feed signed with priv.
func MarshalRSSCatalog(cat *settingspb.CartridgeCatalog, siteLink string, priv ed25519.PrivateKey) ([]byte, error) {
	return MarshalRSSCatalogWithMeta(cat, RSSMeta{SiteLink: siteLink}, priv)
}

// MarshalRSSCatalogWithMeta encodes cat into a signed RSS 2.0 XML feed including optional
// tool and source repository commit provenance.
func MarshalRSSCatalogWithMeta(cat *settingspb.CartridgeCatalog, meta RSSMeta, priv ed25519.PrivateKey) ([]byte, error) {
	if cat == nil {
		return nil, errors.New("nil catalog")
	}
	if len(priv) != ed25519.PrivateKeySize {
		return nil, errors.New("valid Ed25519 private key is required to sign RSS feed")
	}
	sigHex := hex.EncodeToString(SignRSSCatalog(cat, priv))

	genTime := time.Now().UTC()
	if cat.GeneratedAtUnixSec > 0 {
		genTime = time.Unix(cat.GeneratedAtUnixSec, 0).UTC()
	}
	rfcDate := genTime.Format(time.RFC1123Z)

	items := make([]rssOutItem, 0, len(cat.Entries))
	for _, e := range cat.Entries {
		if e == nil || e.Manifest == nil {
			continue
		}
		m := e.Manifest
		it := rssOutItem{
			Title:       m.Title,
			GUID:        rssOutGUID{IsPermaLink: false, Value: fmt.Sprintf("%s@%s", m.Id, m.Version)},
			Description: m.Summary,
			PubDate:     rfcDate,
			Enclosure: rssOutEnclosure{
				URL:    e.DownloadUrl,
				Length: e.ArchiveSizeBytes,
				Type:   "application/gzip",
			},
			ID:                 m.Id,
			Version:            m.Version,
			VersionCode:        m.VersionCode,
			ESRB:               ESRBRatingString(m.EsrbRating),
			ContentDescriptors: m.ContentDescriptors,
			Category:           CategoryString(m.Category),
			Runtime:            RuntimeString(m.Runtime),
			SortWeight:         m.SortWeight,
			SHA256:             strings.ToLower(strings.TrimSpace(e.ArchiveSha256)),
		}
		if strings.TrimSpace(e.CoverUrl) != "" {
			it.Cover = &rssOutCover{URL: e.CoverUrl}
		}
		items = append(items, it)
	}

	title := strings.TrimSpace(cat.PublisherName)
	if title == "" {
		title = "GAYMBOIII Games"
	}
	toolSHA := strings.TrimSpace(meta.ToolCommit)
	sourceSHA := strings.TrimSpace(meta.SourceCommit)
	generator := "gaymboiii-tool"
	if toolSHA != "" {
		shortTool := toolSHA
		if len(shortTool) > 7 {
			shortTool = shortTool[:7]
		}
		generator = fmt.Sprintf("gaymboiii-tool (%s)", shortTool)
	}
	doc := rssOutDoc{
		Version: "2.0",
		XMLNSGB: RSSNamespace,
		Channel: rssOutChannel{
			Title:         title,
			Link:          strings.TrimSpace(meta.SiteLink),
			Description:   fmt.Sprintf("Signed GAYMBOIII cartridges published by %s.", title),
			Generator:     generator,
			LastBuildDate: rfcDate,
			PublisherID:   cat.PublisherId,
			PubKeyHex:     strings.ToLower(strings.TrimSpace(cat.PublisherPubkeyHex)),
			ToolCommit:    toolSHA,
			SourceCommit:  sourceSHA,
			SignatureHex:  sigHex,
			Items:         items,
		},
	}

	var buf bytes.Buffer
	buf.WriteString(xml.Header)
	enc := xml.NewEncoder(&buf)
	enc.Indent("", "  ")
	if err := enc.Encode(doc); err != nil {
		return nil, fmt.Errorf("encode RSS feed XML: %w", err)
	}
	buf.WriteByte('\n')
	return buf.Bytes(), nil
}

// --- XML Unmarshaling types (namespace-aware per XML spec) ---

type rssInDoc struct {
	XMLName xml.Name     `xml:"rss"`
	Version string       `xml:"version,attr"`
	Channel rssInChannel `xml:"channel"`
}

type rssInChannel struct {
	Title         string
	Link          string
	Description   string
	LastBuildDate string
	PublisherID   string
	PubKeyHex     string
	ToolCommit    string
	SourceCommit  string
	SignatureHex  string
	Items         []rssInItem
}

func (c *rssInChannel) UnmarshalXML(d *xml.Decoder, start xml.StartElement) error {
	for {
		tok, err := d.Token()
		if err != nil {
			return err
		}
		switch t := tok.(type) {
		case xml.StartElement:
			switch {
			case t.Name.Space == "" && t.Name.Local == "title":
				if err := d.DecodeElement(&c.Title, &t); err != nil {
					return err
				}
			case t.Name.Space == "" && t.Name.Local == "link":
				if err := d.DecodeElement(&c.Link, &t); err != nil {
					return err
				}
			case t.Name.Space == "" && t.Name.Local == "description":
				if err := d.DecodeElement(&c.Description, &t); err != nil {
					return err
				}
			case t.Name.Space == "" && t.Name.Local == "lastBuildDate":
				if err := d.DecodeElement(&c.LastBuildDate, &t); err != nil {
					return err
				}
			case t.Name.Space == "" && t.Name.Local == "item":
				var it rssInItem
				if err := d.DecodeElement(&it, &t); err != nil {
					return err
				}
				c.Items = append(c.Items, it)
			case t.Name.Space == RSSNamespace && t.Name.Local == "publisherId":
				if err := d.DecodeElement(&c.PublisherID, &t); err != nil {
					return err
				}
			case t.Name.Space == RSSNamespace && t.Name.Local == "pubkey":
				if err := d.DecodeElement(&c.PubKeyHex, &t); err != nil {
					return err
				}
			case t.Name.Space == RSSNamespace && t.Name.Local == "toolCommit":
				if err := d.DecodeElement(&c.ToolCommit, &t); err != nil {
					return err
				}
			case t.Name.Space == RSSNamespace && t.Name.Local == "sourceCommit":
				if err := d.DecodeElement(&c.SourceCommit, &t); err != nil {
					return err
				}
			case t.Name.Space == RSSNamespace && t.Name.Local == "signature":
				if err := d.DecodeElement(&c.SignatureHex, &t); err != nil {
					return err
				}
			default:
				if err := d.Skip(); err != nil {
					return err
				}
			}
		case xml.EndElement:
			if t.Name == start.Name {
				return nil
			}
		}
	}
}

type rssInEnclosure struct {
	URL    string `xml:"url,attr"`
	Length uint64 `xml:"length,attr"`
	Type   string `xml:"type,attr"`
}

type rssInCover struct {
	URL string `xml:"url,attr"`
}

type rssInItem struct {
	Title              string
	Description        string
	Enclosure          rssInEnclosure
	ID                 string
	Version            string
	VersionCode        uint32
	ESRB               string
	ContentDescriptors []string
	Category           string
	Runtime            string
	SortWeight         int32
	Cover              *rssInCover
	SHA256             string
}

func (it *rssInItem) UnmarshalXML(d *xml.Decoder, start xml.StartElement) error {
	for {
		tok, err := d.Token()
		if err != nil {
			return err
		}
		switch t := tok.(type) {
		case xml.StartElement:
			switch {
			case t.Name.Space == "" && t.Name.Local == "title":
				if err := d.DecodeElement(&it.Title, &t); err != nil {
					return err
				}
			case t.Name.Space == "" && t.Name.Local == "description":
				if err := d.DecodeElement(&it.Description, &t); err != nil {
					return err
				}
			case t.Name.Space == "" && t.Name.Local == "enclosure":
				if err := d.DecodeElement(&it.Enclosure, &t); err != nil {
					return err
				}
			case t.Name.Space == RSSNamespace && t.Name.Local == "id":
				if err := d.DecodeElement(&it.ID, &t); err != nil {
					return err
				}
			case t.Name.Space == RSSNamespace && t.Name.Local == "version":
				if err := d.DecodeElement(&it.Version, &t); err != nil {
					return err
				}
			case t.Name.Space == RSSNamespace && t.Name.Local == "versionCode":
				var raw string
				if err := d.DecodeElement(&raw, &t); err != nil {
					return err
				}
				v, err := strconv.ParseUint(strings.TrimSpace(raw), 10, 32)
				if err != nil {
					return fmt.Errorf("invalid gb:versionCode %q: %w", raw, err)
				}
				it.VersionCode = uint32(v)
			case t.Name.Space == RSSNamespace && t.Name.Local == "esrb":
				if err := d.DecodeElement(&it.ESRB, &t); err != nil {
					return err
				}
			case t.Name.Space == RSSNamespace && t.Name.Local == "contentDescriptor":
				var desc string
				if err := d.DecodeElement(&desc, &t); err != nil {
					return err
				}
				it.ContentDescriptors = append(it.ContentDescriptors, desc)
			case t.Name.Space == RSSNamespace && t.Name.Local == "category":
				if err := d.DecodeElement(&it.Category, &t); err != nil {
					return err
				}
			case t.Name.Space == RSSNamespace && t.Name.Local == "runtime":
				if err := d.DecodeElement(&it.Runtime, &t); err != nil {
					return err
				}
			case t.Name.Space == RSSNamespace && t.Name.Local == "sortWeight":
				var raw string
				if err := d.DecodeElement(&raw, &t); err != nil {
					return err
				}
				v, err := strconv.ParseInt(strings.TrimSpace(raw), 10, 32)
				if err != nil {
					return fmt.Errorf("invalid gb:sortWeight %q: %w", raw, err)
				}
				it.SortWeight = int32(v)
			case t.Name.Space == RSSNamespace && t.Name.Local == "cover":
				var cov rssInCover
				if err := d.DecodeElement(&cov, &t); err != nil {
					return err
				}
				it.Cover = &cov
			case t.Name.Space == RSSNamespace && t.Name.Local == "sha256":
				if err := d.DecodeElement(&it.SHA256, &t); err != nil {
					return err
				}
			default:
				if err := d.Skip(); err != nil {
					return err
				}
			}
		case xml.EndElement:
			if t.Name == start.Name {
				return nil
			}
		}
	}
}

// ParseRSSCatalog decodes a signed GAYMBOIII RSS 2.0 XML feed into a CartridgeCatalog
// and returns the raw 64-byte Ed25519 signature for keyring verification.
func ParseRSSCatalog(raw []byte) (*settingspb.CartridgeCatalog, []byte, error) {
	cat, sig, _, err := ParseRSSCatalogWithMeta(raw)
	return cat, sig, err
}

// ParseRSSCatalogWithMeta decodes a signed GAYMBOIII RSS 2.0 XML feed along with its
// channel-level provenance metadata (site link, tool commit SHA, and source repo commit SHA).
func ParseRSSCatalogWithMeta(raw []byte) (*settingspb.CartridgeCatalog, []byte, RSSMeta, error) {
	var doc rssInDoc
	if err := xml.Unmarshal(raw, &doc); err != nil {
		return nil, nil, RSSMeta{}, fmt.Errorf("parse RSS 2.0 feed: %w", err)
	}
	if strings.TrimSpace(doc.Version) != "" && strings.TrimSpace(doc.Version) != "2.0" {
		return nil, nil, RSSMeta{}, fmt.Errorf("unsupported RSS version %q (expected 2.0)", doc.Version)
	}
	ch := doc.Channel
	pubID := strings.TrimSpace(ch.PublisherID)
	pubHex := strings.ToLower(strings.TrimSpace(ch.PubKeyHex))
	if pubID == "" || pubHex == "" {
		return nil, nil, RSSMeta{}, errors.New("RSS feed missing required gb:publisherId or gb:pubkey")
	}
	sigHex := strings.ToLower(strings.TrimSpace(ch.SignatureHex))
	sigBytes, err := hex.DecodeString(sigHex)
	if err != nil || len(sigBytes) != ed25519.SignatureSize {
		return nil, nil, RSSMeta{}, errors.New("RSS feed missing valid 64-byte hex gb:signature")
	}

	var genUnix int64
	if ts := strings.TrimSpace(ch.LastBuildDate); ts != "" {
		for _, layout := range []string{time.RFC1123Z, time.RFC1123, time.RFC3339} {
			if t, perr := time.Parse(layout, ts); perr == nil {
				genUnix = t.Unix()
				break
			}
		}
	}

	entries := make([]*settingspb.CatalogEntry, 0, len(ch.Items))
	for _, it := range ch.Items {
		id := strings.TrimSpace(it.ID)
		if !IsValidID(id) {
			return nil, nil, RSSMeta{}, fmt.Errorf("RSS item has invalid gb:id %q", it.ID)
		}
		ver := strings.TrimSpace(it.Version)
		if ver == "" || it.VersionCode == 0 {
			return nil, nil, RSSMeta{}, fmt.Errorf("RSS item %q missing gb:version or gb:versionCode", id)
		}
		esrb, err := ParseESRBRating(it.ESRB)
		if err != nil {
			return nil, nil, RSSMeta{}, fmt.Errorf("RSS item %q: %w", id, err)
		}
		catEnum, err := ParseCategory(it.Category)
		if err != nil {
			return nil, nil, RSSMeta{}, fmt.Errorf("RSS item %q: %w", id, err)
		}
		rtEnum, err := ParseRuntime(it.Runtime)
		if err != nil {
			return nil, nil, RSSMeta{}, fmt.Errorf("RSS item %q: %w", id, err)
		}
		dlURL := strings.TrimSpace(it.Enclosure.URL)
		if dlURL == "" {
			return nil, nil, RSSMeta{}, fmt.Errorf("RSS item %q missing enclosure url", id)
		}
		covURL := ""
		if it.Cover != nil {
			covURL = strings.TrimSpace(it.Cover.URL)
		}
		descs := make([]string, 0, len(it.ContentDescriptors))
		for _, d := range it.ContentDescriptors {
			if s := strings.TrimSpace(d); s != "" {
				descs = append(descs, s)
			}
		}

		entries = append(entries, &settingspb.CatalogEntry{
			Manifest: &settingspb.CartridgeManifest{
				FormatVersion:      CurrentFormatVersion,
				Id:                 id,
				Title:              strings.TrimSpace(it.Title),
				Version:            ver,
				VersionCode:        it.VersionCode,
				Summary:            strings.TrimSpace(it.Description),
				Category:           catEnum,
				EsrbRating:         esrb,
				ContentDescriptors: descs,
				Runtime:            rtEnum,
				SortWeight:         it.SortWeight,
				PublisherId:        pubID,
				PublisherPubkeyHex: pubHex,
			},
			DownloadUrl:      dlURL,
			ArchiveSha256:    strings.ToLower(strings.TrimSpace(it.SHA256)),
			ArchiveSizeBytes: it.Enclosure.Length,
			CoverUrl:         covURL,
		})
	}

	cat := &settingspb.CartridgeCatalog{
		FormatVersion:      CurrentFormatVersion,
		PublisherId:        pubID,
		PublisherName:      strings.TrimSpace(ch.Title),
		PublisherPubkeyHex: pubHex,
		GeneratedAtUnixSec: genUnix,
		Entries:            entries,
	}
	meta := RSSMeta{
		SiteLink:     strings.TrimSpace(ch.Link),
		ToolCommit:   strings.TrimSpace(ch.ToolCommit),
		SourceCommit: strings.TrimSpace(ch.SourceCommit),
	}
	return cat, sigBytes, meta, nil
}
