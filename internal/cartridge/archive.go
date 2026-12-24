// Package cartridge implements signed .gbcart.tar.gz packaging, verification, atomic storage, and RSS 2.0 feeds.
package cartridge

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"os"
	"path"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"google.golang.org/protobuf/proto"

	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

const (
	// ArchiveExtension is the canonical filename suffix for signed GAYMBOIII cartridges.
	ArchiveExtension = ".gbcart.tar.gz"
	// DefaultMaxCompressedBytes caps uploaded/installed .gbcart.tar.gz archive size (64 MiB).
	DefaultMaxCompressedBytes int64 = 64 << 20
	// DefaultMaxUncompressedBytes caps total extracted payload bytes (128 MiB).
	DefaultMaxUncompressedBytes int64 = 128 << 20
	// DefaultMaxFiles caps total files allowed inside a single cartridge archive.
	DefaultMaxFiles = 512
)

// ArchiveDigest holds the outer .gbcart.tar.gz checksum and byte size.
type ArchiveDigest struct {
	SHA256    string
	SizeBytes uint64
}

// PayloadFile represents one file to pack into a cartridge archive.
type PayloadFile struct {
	RelPath    string // Clean slash-separated path inside the cartridge
	DiskPath   string // Source path on disk
	Executable bool
}

// PackOptions configures cartridge archive packing and Ed25519 signing.
type PackOptions struct {
	Spec         Spec
	Files        []PayloadFile
	PublisherID  string
	PrivateKey   ed25519.PrivateKey
	SourceRepo   string
	SourceCommit string
	BuiltAt      time.Time
}

// VerifyOptions controls resource limits during archive extraction and verification.
type VerifyOptions struct {
	MaxCompressedBytes   int64
	MaxUncompressedBytes int64
	MaxFiles             int
}

func (o VerifyOptions) withDefaults() VerifyOptions {
	if o.MaxCompressedBytes <= 0 {
		o.MaxCompressedBytes = DefaultMaxCompressedBytes
	}
	if o.MaxUncompressedBytes <= 0 {
		o.MaxUncompressedBytes = DefaultMaxUncompressedBytes
	}
	if o.MaxFiles <= 0 {
		o.MaxFiles = DefaultMaxFiles
	}
	return o
}

// Pack builds a deterministic, Ed25519-signed .gbcart.tar.gz archive at outPath.
func Pack(opts PackOptions, outPath string) (*settingspb.CartridgeManifest, ArchiveDigest, error) {
	if err := opts.Spec.Validate(); err != nil {
		return nil, ArchiveDigest{}, fmt.Errorf("invalid cartridge spec: %w", err)
	}
	if len(opts.PrivateKey) != ed25519.PrivateKeySize {
		return nil, ArchiveDigest{}, errors.New("valid Ed25519 private key is required to sign cartridge")
	}

	rt, err := ParseRuntime(opts.Spec.Runtime)
	if err != nil {
		return nil, ArchiveDigest{}, err
	}
	cat, err := ParseCategory(opts.Spec.Category)
	if err != nil {
		return nil, ArchiveDigest{}, err
	}
	esrb, err := ParseESRBRating(opts.Spec.ESRBRating)
	if err != nil {
		return nil, ArchiveDigest{}, err
	}
	entryPath, err := CleanPayloadPath(opts.Spec.Entrypoint)
	if err != nil {
		return nil, ArchiveDigest{}, fmt.Errorf("entrypoint: %w", err)
	}
	coverPath := opts.Spec.Cover
	if coverPath == "" {
		coverPath = DefaultCoverPath
	}
	coverPath, err = CleanPayloadPath(coverPath)
	if err != nil {
		return nil, ArchiveDigest{}, fmt.Errorf("cover: %w", err)
	}

	type resolvedFile struct {
		relPath    string
		diskPath   string
		executable bool
		sha256Hex  string
		sizeBytes  uint64
	}
	seen := make(map[string]struct{}, len(opts.Files))
	resolved := make([]resolvedFile, 0, len(opts.Files))
	for _, pf := range opts.Files {
		rel, err := CleanPayloadPath(pf.RelPath)
		if err != nil {
			return nil, ArchiveDigest{}, fmt.Errorf("payload file %q: %w", pf.RelPath, err)
		}
		if _, dup := seen[rel]; dup {
			return nil, ArchiveDigest{}, fmt.Errorf("duplicate payload path %q", rel)
		}
		seen[rel] = struct{}{}

		info, err := os.Stat(pf.DiskPath)
		if err != nil {
			return nil, ArchiveDigest{}, fmt.Errorf("stat payload %s: %w", pf.DiskPath, err)
		}
		if !info.Mode().IsRegular() {
			return nil, ArchiveDigest{}, fmt.Errorf("payload %s must be a regular file", pf.DiskPath)
		}
		sum, size, err := hashFile(pf.DiskPath)
		if err != nil {
			return nil, ArchiveDigest{}, err
		}
		execFlag := pf.Executable || (info.Mode()&0o111 != 0 && rt == settingspb.CartridgeRuntime_CARTRIDGE_RUNTIME_NATIVE_ARM64 && rel == entryPath)
		resolved = append(resolved, resolvedFile{
			relPath:    rel,
			diskPath:   pf.DiskPath,
			executable: execFlag,
			sha256Hex:  sum,
			sizeBytes:  size,
		})
	}
	if _, ok := seen[entryPath]; !ok {
		return nil, ArchiveDigest{}, fmt.Errorf("entrypoint %q missing from payload files", entryPath)
	}
	if _, ok := seen[coverPath]; !ok {
		return nil, ArchiveDigest{}, fmt.Errorf("cover %q missing from payload files", coverPath)
	}

	sort.Slice(resolved, func(i, j int) bool {
		return resolved[i].relPath < resolved[j].relPath
	})

	pbFiles := make([]*settingspb.CartridgeFile, 0, len(resolved))
	for _, rf := range resolved {
		pbFiles = append(pbFiles, &settingspb.CartridgeFile{
			Path:       rf.relPath,
			Sha256:     rf.sha256Hex,
			SizeBytes:  rf.sizeBytes,
			Executable: rf.executable,
		})
	}

	pubID := strings.TrimSpace(opts.PublisherID)
	if pubID == "" {
		pubID = BuiltinPublisherID
	}
	pub, err := PublicKeyFromPrivate(opts.PrivateKey)
	if err != nil {
		return nil, ArchiveDigest{}, err
	}
	builtAt := opts.BuiltAt
	if builtAt.IsZero() {
		builtAt = time.Now().UTC()
	}
	minAPI := opts.Spec.MinOSAPI
	if minAPI == 0 {
		minAPI = CurrentOSAPI
	}

	manifest := &settingspb.CartridgeManifest{
		FormatVersion:      CurrentFormatVersion,
		Id:                 opts.Spec.ID,
		Title:              strings.TrimSpace(opts.Spec.Title),
		Version:            strings.TrimSpace(opts.Spec.Version),
		VersionCode:        opts.Spec.VersionCode,
		Summary:            strings.TrimSpace(opts.Spec.Summary),
		Author:             strings.TrimSpace(opts.Spec.Author),
		Category:           cat,
		Tags:               append([]string(nil), opts.Spec.Tags...),
		Runtime:            rt,
		MinOsApi:           minAPI,
		Entrypoint:         entryPath,
		CoverPath:          coverPath,
		SortWeight:         opts.Spec.SortWeight,
		SourceRepo:         strings.TrimSpace(opts.SourceRepo),
		SourceCommit:       strings.TrimSpace(opts.SourceCommit),
		BuiltAtUnixSec:     builtAt.Unix(),
		PublisherId:        pubID,
		PublisherPubkeyHex: PublicKeyHex(pub),
		PolicyDefaults: &settingspb.TitlePolicyDefaults{
			ExemptFromDailyLimit: opts.Spec.PolicyDefaults.ExemptFromDailyLimit,
			EarnBonusRatioPct:    opts.Spec.PolicyDefaults.EarnBonusRatioPct,
			DailyLimitMinutes:    opts.Spec.PolicyDefaults.DailyLimitMinutes,
		},
		Files:              pbFiles,
		EsrbRating:         esrb,
		ContentDescriptors: append([]string(nil), opts.Spec.ContentDescriptors...),
	}

	manifestRaw, err := proto.MarshalOptions{Deterministic: true}.Marshal(manifest)
	if err != nil {
		return nil, ArchiveDigest{}, fmt.Errorf("marshal cartridge manifest: %w", err)
	}
	sig := SignManifest(manifestRaw, opts.PrivateKey)

	if err := os.MkdirAll(filepath.Dir(outPath), 0o755); err != nil {
		return nil, ArchiveDigest{}, fmt.Errorf("create output dir: %w", err)
	}
	tmpPath := outPath + ".tmp"
	f, err := os.Create(tmpPath)
	if err != nil {
		return nil, ArchiveDigest{}, fmt.Errorf("create archive %s: %w", tmpPath, err)
	}

	h := sha256.New()
	cw := &countingWriter{w: io.MultiWriter(f, h)}
	gz, err := gzip.NewWriterLevel(cw, gzip.BestCompression)
	if err != nil {
		_ = f.Close()
		_ = os.Remove(tmpPath)
		return nil, ArchiveDigest{}, err
	}
	gz.ModTime = time.Unix(0, 0).UTC()
	tw := tar.NewWriter(gz)

	writeMem := func(name string, data []byte, mode int64) error {
		hdr := &tar.Header{
			Name:     name,
			Mode:     mode,
			Size:     int64(len(data)),
			Typeflag: tar.TypeReg,
			ModTime:  time.Unix(0, 0).UTC(),
			Format:   tar.FormatPAX,
		}
		if err := tw.WriteHeader(hdr); err != nil {
			return err
		}
		_, err := tw.Write(data)
		return err
	}

	if err := writeMem(ManifestFilename, manifestRaw, 0o644); err != nil {
		_ = f.Close()
		_ = os.Remove(tmpPath)
		return nil, ArchiveDigest{}, fmt.Errorf("write %s: %w", ManifestFilename, err)
	}
	if err := writeMem(SignatureFilename, sig, 0o644); err != nil {
		_ = f.Close()
		_ = os.Remove(tmpPath)
		return nil, ArchiveDigest{}, fmt.Errorf("write %s: %w", SignatureFilename, err)
	}

	for _, rf := range resolved {
		mode := int64(0o644)
		if rf.executable {
			mode = 0o755
		}
		hdr := &tar.Header{
			Name:     rf.relPath,
			Mode:     mode,
			Size:     int64(rf.sizeBytes),
			Typeflag: tar.TypeReg,
			ModTime:  time.Unix(0, 0).UTC(),
			Format:   tar.FormatPAX,
		}
		if err := tw.WriteHeader(hdr); err != nil {
			_ = f.Close()
			_ = os.Remove(tmpPath)
			return nil, ArchiveDigest{}, fmt.Errorf("write tar header %s: %w", rf.relPath, err)
		}
		src, err := os.Open(rf.diskPath)
		if err != nil {
			_ = f.Close()
			_ = os.Remove(tmpPath)
			return nil, ArchiveDigest{}, fmt.Errorf("open payload %s: %w", rf.diskPath, err)
		}
		_, copyErr := io.Copy(tw, src)
		_ = src.Close()
		if copyErr != nil {
			_ = f.Close()
			_ = os.Remove(tmpPath)
			return nil, ArchiveDigest{}, fmt.Errorf("copy payload %s: %w", rf.relPath, copyErr)
		}
	}

	if err := tw.Close(); err != nil {
		_ = f.Close()
		_ = os.Remove(tmpPath)
		return nil, ArchiveDigest{}, fmt.Errorf("close tar: %w", err)
	}
	if err := gz.Close(); err != nil {
		_ = f.Close()
		_ = os.Remove(tmpPath)
		return nil, ArchiveDigest{}, fmt.Errorf("close gzip: %w", err)
	}
	if err := f.Sync(); err != nil {
		_ = f.Close()
		_ = os.Remove(tmpPath)
		return nil, ArchiveDigest{}, fmt.Errorf("sync archive: %w", err)
	}
	if err := f.Close(); err != nil {
		_ = os.Remove(tmpPath)
		return nil, ArchiveDigest{}, fmt.Errorf("close archive: %w", err)
	}
	if err := os.Rename(tmpPath, outPath); err != nil {
		_ = os.Remove(tmpPath)
		return nil, ArchiveDigest{}, fmt.Errorf("rename archive: %w", err)
	}

	return manifest, ArchiveDigest{
		SHA256:    hex.EncodeToString(h.Sum(nil)),
		SizeBytes: uint64(cw.n),
	}, nil
}

// ValidateManifest checks structural validity of a CartridgeManifest protobuf.
func ValidateManifest(m *settingspb.CartridgeManifest) error {
	if m == nil {
		return errors.New("manifest is nil")
	}
	if m.FormatVersion != CurrentFormatVersion {
		return fmt.Errorf("unsupported cartridge format_version %d (expected %d)", m.FormatVersion, CurrentFormatVersion)
	}
	if !IsValidID(m.Id) {
		return fmt.Errorf("invalid cartridge id %q", m.Id)
	}
	if strings.TrimSpace(m.Title) == "" {
		return errors.New("manifest title is required")
	}
	if strings.TrimSpace(m.Version) == "" || m.VersionCode == 0 {
		return errors.New("manifest version and version_code >= 1 are required")
	}
	if m.MinOsApi > CurrentOSAPI {
		return fmt.Errorf("cartridge requires OS API %d (this device supports up to %d)", m.MinOsApi, CurrentOSAPI)
	}
	if m.Runtime != settingspb.CartridgeRuntime_CARTRIDGE_RUNTIME_ELM_CANVAS_V1 &&
		m.Runtime != settingspb.CartridgeRuntime_CARTRIDGE_RUNTIME_NATIVE_ARM64 &&
		m.Runtime != settingspb.CartridgeRuntime_CARTRIDGE_RUNTIME_WASM_CANVAS_V1 {
		return fmt.Errorf("unsupported cartridge runtime %v", m.Runtime)
	}
	if m.EsrbRating == settingspb.AgeRating_AGE_RATING_UNSPECIFIED {
		return errors.New("manifest esrb_rating is required")
	}
	entryClean, err := CleanPayloadPath(m.Entrypoint)
	if err != nil || entryClean != m.Entrypoint {
		return fmt.Errorf("invalid manifest entrypoint %q", m.Entrypoint)
	}
	coverClean, err := CleanPayloadPath(m.CoverPath)
	if err != nil || coverClean != m.CoverPath {
		return fmt.Errorf("invalid manifest cover_path %q", m.CoverPath)
	}
	if len(m.Files) == 0 {
		return errors.New("manifest files list is empty")
	}
	seen := make(map[string]struct{}, len(m.Files))
	for _, f := range m.Files {
		if f == nil {
			return errors.New("manifest contains nil file entry")
		}
		clean, err := CleanPayloadPath(f.Path)
		if err != nil || clean != f.Path {
			return fmt.Errorf("invalid manifest file path %q", f.Path)
		}
		if _, dup := seen[f.Path]; dup {
			return fmt.Errorf("duplicate manifest file path %q", f.Path)
		}
		seen[f.Path] = struct{}{}
		if !sha256Pattern.MatchString(f.Sha256) {
			return fmt.Errorf("invalid sha256 for %q", f.Path)
		}
	}
	if _, ok := seen[m.Entrypoint]; !ok {
		return fmt.Errorf("manifest entrypoint %q not listed in files", m.Entrypoint)
	}
	if _, ok := seen[m.CoverPath]; !ok {
		return fmt.Errorf("manifest cover_path %q not listed in files", m.CoverPath)
	}
	return nil
}

// ExtractAndVerify extracts a .gbcart.tar.gz stream into destDir and strictly verifies:
//   - size/count caps and path safety (no traversal, symlinks, hardlinks, or extra files)
//   - Ed25519 signature of cartridge.pb against an enabled publisher in keyring
//   - exact 1:1 SHA-256 and byte-size match of every payload file listed in cartridge.pb
func ExtractAndVerify(r io.Reader, destDir string, keyring Keyring, opts VerifyOptions) (*settingspb.CartridgeManifest, *settingspb.TrustedPublisher, error) {
	opts = opts.withDefaults()
	if err := os.MkdirAll(destDir, 0o755); err != nil {
		return nil, nil, fmt.Errorf("create extract dir: %w", err)
	}

	// Cap compressed input size (+1 byte to detect overflow cleanly).
	limitedComp := &io.LimitedReader{R: r, N: opts.MaxCompressedBytes + 1}
	gz, err := gzip.NewReader(limitedComp)
	if err != nil {
		return nil, nil, fmt.Errorf("open gzip stream: %w", err)
	}
	defer func() { _ = gz.Close() }()

	tr := tar.NewReader(gz)

	type extractedInfo struct {
		sha256Hex string
		sizeBytes uint64
	}
	extracted := make(map[string]extractedInfo)
	var manifestRaw []byte
	var sigRaw []byte
	var totalUncompressed int64
	fileCount := 0

	for {
		hdr, err := tr.Next()
		if errors.Is(err, io.EOF) {
			break
		}
		if err != nil {
			return nil, nil, fmt.Errorf("read tar stream: %w", err)
		}
		if limitedComp.N == 0 {
			return nil, nil, fmt.Errorf("archive exceeds max compressed size (%d bytes)", opts.MaxCompressedBytes)
		}

		// Skip explicit directory entries after checking path safety.
		if hdr.Typeflag == tar.TypeDir {
			continue
		}
		if hdr.Typeflag != tar.TypeReg {
			return nil, nil, fmt.Errorf("unsupported tar entry type %q for %q (only regular files allowed)", hdr.Typeflag, hdr.Name)
		}

		fileCount++
		if fileCount > opts.MaxFiles {
			return nil, nil, fmt.Errorf("archive exceeds max file count (%d)", opts.MaxFiles)
		}

		name := strings.TrimPrefix(hdr.Name, "./")
		if name == "" || strings.Contains(name, `\`) || strings.HasPrefix(name, "/") {
			return nil, nil, fmt.Errorf("illegal archive entry path %q", hdr.Name)
		}
		clean := path.Clean(name)
		if clean == "." || clean == ".." || strings.HasPrefix(clean, "../") || strings.HasPrefix(clean, "/") {
			return nil, nil, fmt.Errorf("archive entry %q escapes cartridge root", hdr.Name)
		}

		if hdr.Size < 0 || totalUncompressed+hdr.Size > opts.MaxUncompressedBytes {
			return nil, nil, fmt.Errorf("archive exceeds max uncompressed size (%d bytes)", opts.MaxUncompressedBytes)
		}

		targetPath := filepath.Join(destDir, filepath.FromSlash(clean))
		// Double-check containment inside destDir.
		relCheck, relErr := filepath.Rel(destDir, targetPath)
		if relErr != nil || strings.HasPrefix(relCheck, "..") {
			return nil, nil, fmt.Errorf("archive entry %q escapes destination", hdr.Name)
		}

		if clean == ManifestFilename || clean == SignatureFilename {
			if clean == ManifestFilename && manifestRaw != nil {
				return nil, nil, errors.New("duplicate cartridge.pb in archive")
			}
			if clean == SignatureFilename && sigRaw != nil {
				return nil, nil, errors.New("duplicate cartridge.sig in archive")
			}
			var buf bytes.Buffer
			n, err := io.Copy(&buf, io.LimitReader(tr, opts.MaxUncompressedBytes-totalUncompressed+1))
			if err != nil {
				return nil, nil, fmt.Errorf("read %s: %w", clean, err)
			}
			totalUncompressed += n
			if totalUncompressed > opts.MaxUncompressedBytes {
				return nil, nil, fmt.Errorf("archive exceeds max uncompressed size (%d bytes)", opts.MaxUncompressedBytes)
			}
			if err := os.WriteFile(targetPath, buf.Bytes(), 0o644); err != nil {
				return nil, nil, fmt.Errorf("write %s: %w", clean, err)
			}
			if clean == ManifestFilename {
				manifestRaw = buf.Bytes()
			} else {
				sigRaw = buf.Bytes()
			}
			continue
		}

		if _, dup := extracted[clean]; dup {
			return nil, nil, fmt.Errorf("duplicate archive file %q", clean)
		}

		if err := os.MkdirAll(filepath.Dir(targetPath), 0o755); err != nil {
			return nil, nil, fmt.Errorf("create parent dir for %s: %w", clean, err)
		}
		outFile, err := os.OpenFile(targetPath, os.O_CREATE|os.O_WRONLY|os.O_EXCL, 0o644) //nolint:gosec // cartridge payload files are standard world-readable game assets
		if err != nil {
			return nil, nil, fmt.Errorf("create extracted file %s: %w", clean, err)
		}
		fh := sha256.New()
		n, copyErr := io.Copy(io.MultiWriter(outFile, fh), io.LimitReader(tr, opts.MaxUncompressedBytes-totalUncompressed+1))
		closeErr := outFile.Close()
		if copyErr != nil {
			return nil, nil, fmt.Errorf("extract %s: %w", clean, copyErr)
		}
		if closeErr != nil {
			return nil, nil, fmt.Errorf("close %s: %w", clean, closeErr)
		}
		totalUncompressed += n
		if totalUncompressed > opts.MaxUncompressedBytes {
			return nil, nil, fmt.Errorf("archive exceeds max uncompressed size (%d bytes)", opts.MaxUncompressedBytes)
		}

		extracted[clean] = extractedInfo{
			sha256Hex: hex.EncodeToString(fh.Sum(nil)),
			sizeBytes: uint64(n),
		}
	}

	if limitedComp.N == 0 {
		return nil, nil, fmt.Errorf("archive exceeds max compressed size (%d bytes)", opts.MaxCompressedBytes)
	}
	if len(manifestRaw) == 0 {
		return nil, nil, fmt.Errorf("archive missing %s", ManifestFilename)
	}
	if len(sigRaw) == 0 {
		return nil, nil, fmt.Errorf("archive missing %s", SignatureFilename)
	}

	manifest := &settingspb.CartridgeManifest{}
	if err := proto.Unmarshal(manifestRaw, manifest); err != nil {
		return nil, nil, fmt.Errorf("unmarshal %s: %w", ManifestFilename, err)
	}
	if err := ValidateManifest(manifest); err != nil {
		return nil, nil, fmt.Errorf("invalid manifest: %w", err)
	}

	pub, err := keyring.Verify(manifest, manifestRaw, sigRaw)
	if err != nil {
		return nil, nil, err
	}

	// Enforce exact 1:1 file set match (no missing files, no unverified extra files).
	if len(extracted) != len(manifest.Files) {
		return nil, nil, fmt.Errorf("archive file count mismatch: extracted %d payload files, manifest lists %d", len(extracted), len(manifest.Files))
	}
	for _, mf := range manifest.Files {
		got, ok := extracted[mf.Path]
		if !ok {
			return nil, nil, fmt.Errorf("archive missing payload file %q listed in manifest", mf.Path)
		}
		if got.sizeBytes != mf.SizeBytes {
			return nil, nil, fmt.Errorf("size mismatch for %q: got %d, manifest expects %d", mf.Path, got.sizeBytes, mf.SizeBytes)
		}
		if got.sha256Hex != mf.Sha256 {
			return nil, nil, fmt.Errorf("sha256 mismatch for %q: got %s, manifest expects %s", mf.Path, got.sha256Hex, mf.Sha256)
		}
		if mf.Executable {
			_ = os.Chmod(filepath.Join(destDir, filepath.FromSlash(mf.Path)), 0o755) //nolint:gosec // native ARM64 cartridge entrypoint requires execute permission
		}
	}

	return manifest, pub, nil
}

// InspectArchive reads cartridge.pb and cartridge.sig from a .gbcart.tar.gz without
// extracting the full payload to disk.
func InspectArchive(archivePath string) (*settingspb.CartridgeManifest, []byte, []byte, error) {
	f, err := os.Open(archivePath)
	if err != nil {
		return nil, nil, nil, err
	}
	defer func() { _ = f.Close() }()

	gz, err := gzip.NewReader(f)
	if err != nil {
		return nil, nil, nil, fmt.Errorf("open gzip %s: %w", archivePath, err)
	}
	defer func() { _ = gz.Close() }()

	tr := tar.NewReader(gz)
	var manifestRaw, sigRaw []byte
	for {
		hdr, err := tr.Next()
		if errors.Is(err, io.EOF) {
			break
		}
		if err != nil {
			return nil, nil, nil, err
		}
		if hdr.Typeflag != tar.TypeReg {
			continue
		}
		clean := path.Clean(strings.TrimPrefix(hdr.Name, "./"))
		switch clean {
		case ManifestFilename:
			manifestRaw, err = io.ReadAll(io.LimitReader(tr, 4<<20))
			if err != nil {
				return nil, nil, nil, err
			}
		case SignatureFilename:
			sigRaw, err = io.ReadAll(io.LimitReader(tr, 1024))
			if err != nil {
				return nil, nil, nil, err
			}
		}
		if manifestRaw != nil && sigRaw != nil {
			break
		}
	}
	if len(manifestRaw) == 0 {
		return nil, nil, nil, fmt.Errorf("%s missing %s", archivePath, ManifestFilename)
	}
	manifest := &settingspb.CartridgeManifest{}
	if err := proto.Unmarshal(manifestRaw, manifest); err != nil {
		return nil, nil, nil, fmt.Errorf("unmarshal %s: %w", ManifestFilename, err)
	}
	return manifest, manifestRaw, sigRaw, nil
}

// ExtractCoverFromArchive reads the cover PNG bytes directly from a .gbcart.tar.gz archive.
func ExtractCoverFromArchive(archivePath, coverRelPath string) ([]byte, error) {
	if coverRelPath == "" {
		coverRelPath = DefaultCoverPath
	}
	f, err := os.Open(archivePath)
	if err != nil {
		return nil, err
	}
	defer func() { _ = f.Close() }()

	gz, err := gzip.NewReader(f)
	if err != nil {
		return nil, err
	}
	defer func() { _ = gz.Close() }()

	tr := tar.NewReader(gz)
	for {
		hdr, err := tr.Next()
		if errors.Is(err, io.EOF) {
			break
		}
		if err != nil {
			return nil, err
		}
		if hdr.Typeflag != tar.TypeReg {
			continue
		}
		clean := path.Clean(strings.TrimPrefix(hdr.Name, "./"))
		if clean == coverRelPath {
			return io.ReadAll(io.LimitReader(tr, 4<<20))
		}
	}
	return nil, fmt.Errorf("cover %q not found in %s", coverRelPath, archivePath)
}

// VerifyInstalledDir verifies cartridge.pb, cartridge.sig, and every payload file hash
// inside an already-extracted installed cartridge directory on disk.
func VerifyInstalledDir(dir string, keyring Keyring) (*settingspb.CartridgeManifest, *settingspb.TrustedPublisher, error) {
	manifestRaw, err := os.ReadFile(filepath.Join(dir, ManifestFilename))
	if err != nil {
		return nil, nil, fmt.Errorf("read %s: %w", ManifestFilename, err)
	}
	sigRaw, err := os.ReadFile(filepath.Join(dir, SignatureFilename))
	if err != nil {
		return nil, nil, fmt.Errorf("read %s: %w", SignatureFilename, err)
	}
	manifest := &settingspb.CartridgeManifest{}
	if err := proto.Unmarshal(manifestRaw, manifest); err != nil {
		return nil, nil, fmt.Errorf("unmarshal %s: %w", ManifestFilename, err)
	}
	if err := ValidateManifest(manifest); err != nil {
		return nil, nil, err
	}
	pub, err := keyring.Verify(manifest, manifestRaw, sigRaw)
	if err != nil {
		return nil, nil, err
	}
	for _, mf := range manifest.Files {
		p := filepath.Join(dir, filepath.FromSlash(mf.Path))
		sum, size, err := hashFile(p)
		if err != nil {
			return nil, nil, err
		}
		if size != mf.SizeBytes || sum != mf.Sha256 {
			return nil, nil, fmt.Errorf("file %q integrity mismatch", mf.Path)
		}
	}
	return manifest, pub, nil
}

func hashFile(p string) (string, uint64, error) {
	f, err := os.Open(p)
	if err != nil {
		return "", 0, fmt.Errorf("open %s: %w", p, err)
	}
	defer func() { _ = f.Close() }()

	h := sha256.New()
	n, err := io.Copy(h, f)
	if err != nil {
		return "", 0, fmt.Errorf("hash %s: %w", p, err)
	}
	return hex.EncodeToString(h.Sum(nil)), uint64(n), nil
}

type countingWriter struct {
	w io.Writer
	n int64
}

func (c *countingWriter) Write(p []byte) (int, error) {
	n, err := c.w.Write(p)
	c.n += int64(n)
	return n, err
}
