package cartridge

import (
	"crypto/ed25519"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"github.com/aren55555/rg35xx-pro/internal/config"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

const (
	// CurrentFormatVersion is written to CartridgeManifest.FormatVersion and CartridgeCatalog.FormatVersion.
	CurrentFormatVersion uint32 = 1
	// CurrentOSAPI is the highest CartridgeManifest.MinOsApi supported by this rg-runtime build.
	CurrentOSAPI uint32 = 1

	// ManifestFilename is the canonical binary protobuf manifest inside every cartridge.
	ManifestFilename = "cartridge.pb"
	// SignatureFilename is the raw 64-byte Ed25519 signature over domain-separated cartridge.pb bytes.
	SignatureFilename = "cartridge.sig"
	// DefaultCoverPath is the canonical 96x72 PNG cover art filename inside a cartridge.
	DefaultCoverPath = "cover.png"

	// SignatureDomainPrefix domain-separates cartridge manifest signatures from catalog or other signatures.
	SignatureDomainPrefix = "gaymboiii-cartridge-v1\n"
	// CatalogSignatureDomainPrefix domain-separates static catalog signatures.
	CatalogSignatureDomainPrefix = "gaymboiii-catalog-v1\n"

	// BuiltinPublisherID is the stable ID of the built-in official GAYMBOIII publisher key.
	BuiltinPublisherID = "gaymboiii-official"
	// BuiltinPublisherName is the human-readable label for the built-in publisher.
	BuiltinPublisherName = "GAYMBOIII Official"
)

// BuiltinPublisherPubKeyHex is the 64-character hex Ed25519 public key embedded in rg-runtime
// for the official built-in publisher. Can also be overridden at build time via -ldflags.
var BuiltinPublisherPubKeyHex = "e258156b9282a4022e8500239fb7135a0a2b4942b17ad0f44cd3b78e49aa2ae0"

// BuiltinCatalogURL is the default static GitHub Pages RSS 2.0 feed URL for the official publisher,
// derived from config/catalog.toml.
var BuiltinCatalogURL = config.DefaultCatalog().FeedURL()

// DefaultSigningKeyPath returns the default per-user private signing key path outside git.
func DefaultSigningKeyPath() string {
	if env := strings.TrimSpace(os.Getenv("GAYMBOIII_SIGNING_KEY")); env != "" {
		return env
	}
	home, err := os.UserHomeDir()
	if err != nil || home == "" {
		return ".build/publisher.ed25519"
	}
	return filepath.Join(home, ".config", "gaymboiii", "publisher.ed25519")
}

// DefaultBuiltinPublisher returns the canonical built-in TrustedPublisher entry.
func DefaultBuiltinPublisher() *settingspb.TrustedPublisher {
	return &settingspb.TrustedPublisher{
		Id:               BuiltinPublisherID,
		Name:             BuiltinPublisherName,
		Ed25519PubkeyHex: strings.ToLower(strings.TrimSpace(BuiltinPublisherPubKeyHex)),
		CatalogUrl:       BuiltinCatalogURL,
		Enabled:          true,
		Builtin:          true,
	}
}

// PublicKeyFromPrivate extracts the Ed25519 public key from a valid 64-byte private key.
func PublicKeyFromPrivate(priv ed25519.PrivateKey) (ed25519.PublicKey, error) {
	if len(priv) != ed25519.PrivateKeySize {
		return nil, fmt.Errorf("invalid ed25519 private key size %d", len(priv))
	}
	pub, ok := priv.Public().(ed25519.PublicKey)
	if !ok {
		return nil, errors.New("failed to extract ed25519 public key")
	}
	return pub, nil
}

// GenerateKeypair creates a fresh cryptographically random Ed25519 signing keypair.
func GenerateKeypair() (ed25519.PublicKey, ed25519.PrivateKey, error) {
	pub, priv, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		return nil, nil, fmt.Errorf("generate ed25519 keypair: %w", err)
	}
	return pub, priv, nil
}

// SavePrivateKey writes an Ed25519 private key seed (32 bytes as 64 lowercase hex chars)
// to path with strict 0600 permissions.
func SavePrivateKey(path string, priv ed25519.PrivateKey) error {
	if len(priv) != ed25519.PrivateKeySize {
		return fmt.Errorf("invalid ed25519 private key size %d", len(priv))
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return fmt.Errorf("create key dir: %w", err)
	}
	pub, err := PublicKeyFromPrivate(priv)
	if err != nil {
		return err
	}
	seedHex := hex.EncodeToString(priv.Seed())
	pubHex := hex.EncodeToString(pub)
	content := fmt.Sprintf("# GAYMBOIII Ed25519 Publisher Signing Key (KEEP PRIVATE)\n# Public Key: %s\n%s\n", pubHex, seedHex)
	if err := os.WriteFile(path, []byte(content), 0o600); err != nil {
		return fmt.Errorf("write private key %s: %w", path, err)
	}
	return nil
}

// LoadPrivateKey reads an Ed25519 signing key written by SavePrivateKey (32-byte seed hex
// or full 64-byte private key hex; lines starting with '#' are ignored).
func LoadPrivateKey(path string) (ed25519.PrivateKey, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, fmt.Errorf("read private key %s: %w", path, err)
	}
	for line := range strings.SplitSeq(string(raw), "\n") {
		line = strings.TrimSpace(line)
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		b, err := hex.DecodeString(line)
		if err != nil {
			return nil, fmt.Errorf("decode private key hex in %s: %w", path, err)
		}
		switch len(b) {
		case ed25519.SeedSize:
			return ed25519.NewKeyFromSeed(b), nil
		case ed25519.PrivateKeySize:
			return ed25519.PrivateKey(b), nil
		default:
			return nil, fmt.Errorf("unexpected private key length %d bytes in %s", len(b), path)
		}
	}
	return nil, fmt.Errorf("no key material found in %s", path)
}

// PublicKeyHex returns the lowercase 64-char hex representation of pub.
func PublicKeyHex(pub ed25519.PublicKey) string {
	return hex.EncodeToString(pub)
}

// ParsePublicKeyHex validates and decodes a 64-character hex Ed25519 public key.
func ParsePublicKeyHex(hexStr string) (ed25519.PublicKey, error) {
	clean := strings.ToLower(strings.TrimSpace(hexStr))
	if len(clean) != ed25519.PublicKeySize*2 {
		return nil, fmt.Errorf("ed25519 public key must be %d hex chars (got %d)", ed25519.PublicKeySize*2, len(clean))
	}
	b, err := hex.DecodeString(clean)
	if err != nil {
		return nil, fmt.Errorf("invalid ed25519 public key hex: %w", err)
	}
	return ed25519.PublicKey(b), nil
}

// SignManifest produces a 64-byte Ed25519 signature over domain-separated canonical cartridge.pb bytes.
func SignManifest(manifestBytes []byte, priv ed25519.PrivateKey) []byte {
	msg := make([]byte, len(SignatureDomainPrefix)+len(manifestBytes))
	copy(msg, SignatureDomainPrefix)
	copy(msg[len(SignatureDomainPrefix):], manifestBytes)
	return ed25519.Sign(priv, msg)
}

// VerifyManifest verifies a 64-byte Ed25519 signature over canonical cartridge.pb bytes.
func VerifyManifest(manifestBytes, sig []byte, pub ed25519.PublicKey) bool {
	if len(sig) != ed25519.SignatureSize || len(pub) != ed25519.PublicKeySize {
		return false
	}
	msg := make([]byte, len(SignatureDomainPrefix)+len(manifestBytes))
	copy(msg, SignatureDomainPrefix)
	copy(msg[len(SignatureDomainPrefix):], manifestBytes)
	return ed25519.Verify(pub, msg, sig)
}

// SignCatalog produces a 64-byte Ed25519 signature over domain-separated canonical catalog.pb bytes.
func SignCatalog(catalogBytes []byte, priv ed25519.PrivateKey) []byte {
	msg := make([]byte, len(CatalogSignatureDomainPrefix)+len(catalogBytes))
	copy(msg, CatalogSignatureDomainPrefix)
	copy(msg[len(CatalogSignatureDomainPrefix):], catalogBytes)
	return ed25519.Sign(priv, msg)
}

// VerifyCatalog verifies a 64-byte Ed25519 signature over canonical catalog.pb bytes.
func VerifyCatalog(catalogBytes, sig []byte, pub ed25519.PublicKey) bool {
	if len(sig) != ed25519.SignatureSize || len(pub) != ed25519.PublicKeySize {
		return false
	}
	msg := make([]byte, len(CatalogSignatureDomainPrefix)+len(catalogBytes))
	copy(msg, CatalogSignatureDomainPrefix)
	copy(msg[len(CatalogSignatureDomainPrefix):], catalogBytes)
	return ed25519.Verify(pub, msg, sig)
}

// Keyring holds trusted cartridge publishers. All enabled publishers on the keyring
// have equal permissions (both elm-canvas-v1 and native-arm64).
type Keyring struct {
	Publishers []*settingspb.TrustedPublisher
}

// KeyringFromSettings builds an active verification keyring from DeviceSettings plus
// the built-in publisher and optional RG_DEV_PUBKEY development override.
func KeyringFromSettings(ds *settingspb.DeviceSettings) Keyring {
	var list []*settingspb.TrustedPublisher
	if ds != nil && ds.Network != nil && ds.Network.UpdatePolicy != nil {
		list = append(list, ds.Network.UpdatePolicy.Publishers...)
		// Migrate legacy single pinned_pubkey_hex if present and not already in publishers.
		if legacyHex := strings.ToLower(strings.TrimSpace(ds.Network.UpdatePolicy.PinnedPubkeyHex)); legacyHex != "" {
			found := false
			for _, p := range list {
				if p != nil && strings.EqualFold(strings.TrimSpace(p.Ed25519PubkeyHex), legacyHex) {
					found = true
					break
				}
			}
			if !found {
				list = append(list, &settingspb.TrustedPublisher{
					Id:               "legacy-pinned",
					Name:             "Pinned Publisher",
					Ed25519PubkeyHex: legacyHex,
					CatalogUrl:       strings.TrimSpace(ds.Network.UpdatePolicy.CatalogUrl),
					Enabled:          true,
				})
			}
		}
	}

	// Ensure built-in official publisher is present unless explicitly disabled by ID.
	hasBuiltin := false
	for _, p := range list {
		if p != nil && (p.Builtin || p.Id == BuiltinPublisherID) {
			hasBuiltin = true
			break
		}
	}
	if !hasBuiltin && strings.TrimSpace(BuiltinPublisherPubKeyHex) != "" {
		list = append([]*settingspb.TrustedPublisher{DefaultBuiltinPublisher()}, list...)
	}

	// Optional development key override (for local testing/simulator without modifying settings.pb).
	if devHex := strings.ToLower(strings.TrimSpace(os.Getenv("RG_DEV_PUBKEY"))); devHex != "" {
		list = append(list, &settingspb.TrustedPublisher{
			Id:               "dev-override",
			Name:             "Dev Override Key",
			Ed25519PubkeyHex: devHex,
			Enabled:          true,
		})
	}

	return Keyring{Publishers: list}
}

// Verify checks that manifestRaw + sig are validly signed by an enabled TrustedPublisher
// in the keyring and match manifest.PublisherPubkeyHex (if set).
func (k Keyring) Verify(manifest *settingspb.CartridgeManifest, manifestRaw, sig []byte) (*settingspb.TrustedPublisher, error) {
	if manifest == nil {
		return nil, errors.New("nil cartridge manifest")
	}
	if len(sig) != ed25519.SignatureSize {
		return nil, fmt.Errorf("invalid signature size %d (expected %d)", len(sig), ed25519.SignatureSize)
	}
	wantHex := strings.ToLower(strings.TrimSpace(manifest.PublisherPubkeyHex))
	if wantHex != "" {
		if _, err := ParsePublicKeyHex(wantHex); err != nil {
			return nil, fmt.Errorf("manifest publisher_pubkey_hex invalid: %w", err)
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
		if VerifyManifest(manifestRaw, sig, pub) {
			if !p.Enabled {
				matchedDisabled = true
				continue
			}
			return p, nil
		}
	}
	if matchedDisabled {
		return nil, fmt.Errorf("cartridge publisher %q is disabled in device keyring", manifest.PublisherId)
	}
	if wantHex != "" {
		return nil, fmt.Errorf("untrusted or invalid signature for publisher %q (%s...)", manifest.PublisherId, wantHex[:min(12, len(wantHex))])
	}
	return nil, errors.New("cartridge signature did not verify against any enabled trusted publisher")
}
