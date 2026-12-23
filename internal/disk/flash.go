package disk

import (
	"bufio"
	"compress/gzip"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"os/exec"
	"path"
	"path/filepath"
	"regexp"
	"strings"
	"time"
)

var sha256HexPattern = regexp.MustCompile(`^[0-9a-f]{64}$`)

// ImageWriter writes a raw decompressed disk image stream to a validated target disk.
type ImageWriter interface {
	WriteImage(ctx context.Context, target Assessment, r io.Reader) (int64, error)
}

// FlashOptions controls the safe SD flashing pipeline.
type FlashOptions struct {
	TargetDisk     string
	ConfirmDisk    string
	ImageFilename  string
	ImageURL       string
	ImagePath      string
	ExpectedSHA256 string
	CacheDir       string
	Policy         Policy
}

// FlashResult summarizes a completed dry-run or live flash operation.
type FlashResult struct {
	DryRun       bool
	Target       Assessment
	ImagePath    string
	ImageSHA256  string
	Compressed   bool
	BytesWritten int64
}

// Flasher orchestrates target verification, image download/SHA-256 verification,
// dry-run reporting, and confirmed raw SD card writes.
type Flasher struct {
	Runner     Runner
	HTTPClient *http.Client
	Writer     ImageWriter
	Out        io.Writer
}

// Flash executes the safe SD flash workflow. Unless opts.ConfirmDisk matches
// the resolved eligible target disk, Flash runs in dry-run mode and never writes.
func (f *Flasher) Flash(ctx context.Context, opts FlashOptions) (FlashResult, error) {
	out := f.Out
	if out == nil {
		out = io.Discard
	}
	runner := f.Runner
	if runner == nil {
		runner = ExecRunner{}
	}

	expectedSHA := strings.ToLower(strings.TrimSpace(opts.ExpectedSHA256))
	if !sha256HexPattern.MatchString(expectedSHA) {
		return FlashResult{}, fmt.Errorf("a valid 64-char hex SHA-256 checksum is required before flashing (got %q)", opts.ExpectedSHA256)
	}

	assessments, err := Detect(ctx, runner, opts.Policy)
	if err != nil {
		return FlashResult{}, err
	}

	target, err := selectTargetDisk(assessments, opts.TargetDisk)
	if err != nil {
		return FlashResult{}, err
	}

	if opts.ConfirmDisk != "" && opts.ConfirmDisk != target.DeviceID {
		return FlashResult{}, fmt.Errorf("--confirm=%s does not match target disk %s; refusing to write", opts.ConfirmDisk, target.DeviceID)
	}

	imagePath, err := f.resolveImage(ctx, opts, expectedSHA, out)
	if err != nil {
		return FlashResult{}, err
	}

	actualSHA, err := fileSHA256(imagePath)
	if err != nil {
		return FlashResult{}, err
	}
	if actualSHA != expectedSHA {
		return FlashResult{}, fmt.Errorf("SHA-256 mismatch for %s: got %s, want %s", imagePath, actualSHA, expectedSHA)
	}

	compressed, err := isGzipFile(imagePath)
	if err != nil {
		return FlashResult{}, err
	}

	res := FlashResult{
		DryRun:      opts.ConfirmDisk == "",
		Target:      target,
		ImagePath:   imagePath,
		ImageSHA256: actualSHA,
		Compressed:  compressed,
	}

	writePlan(out, res)

	if res.DryRun {
		return res, nil
	}

	writer := f.Writer
	if writer == nil {
		writer = MacOSRawWriter{Runner: runner, Out: out}
	}

	written, err := writeVerifiedImage(ctx, writer, target, imagePath, compressed)
	if err != nil {
		return res, err
	}
	res.BytesWritten = written
	return res, nil
}

func selectTargetDisk(assessments []Assessment, requested string) (Assessment, error) {
	if requested != "" {
		if err := ValidateWholeDiskID(requested); err != nil {
			return Assessment{}, err
		}
		for _, a := range assessments {
			if a.DeviceID == requested {
				if !a.Eligible {
					return Assessment{}, fmt.Errorf("refusing to flash ineligible disk %s: %s", a.DeviceID, strings.Join(a.Reasons, "; "))
				}
				return a, nil
			}
		}
		return Assessment{}, fmt.Errorf("target disk %s was not found in diskutil output", requested)
	}

	var eligible []Assessment
	for _, a := range assessments {
		if a.Eligible {
			eligible = append(eligible, a)
		}
	}

	switch len(eligible) {
	case 0:
		return Assessment{}, errors.New("no eligible removable microSD card detected (insert a spare Kingston card and re-run)")
	case 1:
		return eligible[0], nil
	default:
		ids := make([]string, len(eligible))
		for i, a := range eligible {
			ids[i] = a.DeviceID
		}
		return Assessment{}, fmt.Errorf("multiple eligible disks detected (%s); specify --disk=<diskN> explicitly", strings.Join(ids, ", "))
	}
}

func (f *Flasher) resolveImage(ctx context.Context, opts FlashOptions, expectedSHA string, out io.Writer) (string, error) {
	if opts.ImagePath != "" {
		if _, err := os.Stat(opts.ImagePath); err != nil {
			return "", fmt.Errorf("stat local image %s: %w", opts.ImagePath, err)
		}
		return opts.ImagePath, nil
	}

	cacheDir := opts.CacheDir
	if cacheDir == "" {
		cacheDir = filepath.Join(".build", "cache")
	}

	filename := strings.TrimSpace(opts.ImageFilename)
	if filename == "" && strings.TrimSpace(opts.ImageURL) != "" {
		var err error
		filename, err = filenameFromURL(opts.ImageURL)
		if err != nil {
			return "", err
		}
	}

	if filename != "" {
		dest := filepath.Join(cacheDir, filename)
		if _, err := os.Stat(dest); err == nil {
			_, _ = fmt.Fprintf(out, "Using cached image: %s\n", dest)
			return dest, nil
		}
	}

	if strings.TrimSpace(opts.ImageURL) == "" {
		return "", errors.New("no OS image configured: set os.image_url and os.image_sha256 in config/device.toml or pass --image and --sha256")
	}

	if !isDirectImageURL(opts.ImageURL) {
		destHint := filepath.Join(cacheDir, filename)
		if filename == "" {
			destHint = cacheDir
		}
		return "", fmt.Errorf(
			"image not found at %s and os.image_url (%s) is a release page rather than a direct .img/.img.gz URL; download %s from %s into %s (or pass --image <path>) and re-run",
			destHint, opts.ImageURL, filename, opts.ImageURL, destHint,
		)
	}

	if err := os.MkdirAll(cacheDir, 0o755); err != nil {
		return "", fmt.Errorf("create image cache dir %s: %w", cacheDir, err)
	}
	dest := filepath.Join(cacheDir, filename)

	_, _ = fmt.Fprintf(out, "Downloading %s -> %s\n", opts.ImageURL, dest)
	if err := f.downloadFile(ctx, opts.ImageURL, dest, expectedSHA); err != nil {
		return "", err
	}
	return dest, nil
}

func isDirectImageURL(rawURL string) bool {
	u, err := url.Parse(rawURL)
	if err != nil || u.Scheme != "https" || u.Host == "" {
		return false
	}
	lower := strings.ToLower(u.Path)
	return strings.HasSuffix(lower, ".img") || strings.HasSuffix(lower, ".img.gz")
}

func (f *Flasher) downloadFile(ctx context.Context, rawURL, dest, expectedSHA string) error {
	client := f.HTTPClient
	if client == nil {
		client = &http.Client{Timeout: 30 * time.Minute}
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, rawURL, http.NoBody)
	if err != nil {
		return fmt.Errorf("build download request: %w", err)
	}
	resp, err := client.Do(req)
	if err != nil {
		return fmt.Errorf("download %s: %w", rawURL, err)
	}
	defer func() { _ = resp.Body.Close() }()

	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("download %s: unexpected HTTP status %s", rawURL, resp.Status)
	}

	tmp, err := os.CreateTemp(filepath.Dir(dest), ".gaymboiii-tool-img-*.tmp")
	if err != nil {
		return fmt.Errorf("create temp download file: %w", err)
	}
	tmpPath := tmp.Name()
	cleanup := true
	defer func() {
		if cleanup {
			_ = os.Remove(tmpPath)
		}
	}()

	hasher := sha256.New()
	if _, err := io.Copy(io.MultiWriter(tmp, hasher), resp.Body); err != nil {
		_ = tmp.Close()
		return fmt.Errorf("write downloaded image: %w", err)
	}
	if err := tmp.Close(); err != nil {
		return fmt.Errorf("close downloaded image: %w", err)
	}

	gotSHA := hex.EncodeToString(hasher.Sum(nil))
	if gotSHA != expectedSHA {
		return fmt.Errorf("downloaded image SHA-256 mismatch: got %s, want %s", gotSHA, expectedSHA)
	}

	if err := os.Rename(tmpPath, dest); err != nil {
		return fmt.Errorf("move verified image into cache: %w", err)
	}
	cleanup = false
	return nil
}

func filenameFromURL(rawURL string) (string, error) {
	u, err := url.Parse(rawURL)
	if err != nil || u.Scheme != "https" || u.Host == "" {
		return "", fmt.Errorf("invalid https image URL %q", rawURL)
	}
	base := path.Base(u.Path)
	if base == "" || base == "." || base == "/" {
		return "", fmt.Errorf("image URL %q does not include a filename", rawURL)
	}
	return base, nil
}

func fileSHA256(p string) (string, error) {
	f, err := os.Open(p)
	if err != nil {
		return "", fmt.Errorf("open %s for SHA-256 verification: %w", p, err)
	}
	defer func() { _ = f.Close() }()

	h := sha256.New()
	if _, err := io.Copy(h, f); err != nil {
		return "", fmt.Errorf("hash %s: %w", p, err)
	}
	return hex.EncodeToString(h.Sum(nil)), nil
}

func isGzipFile(p string) (bool, error) {
	f, err := os.Open(p)
	if err != nil {
		return false, fmt.Errorf("open %s to inspect format: %w", p, err)
	}
	defer func() { _ = f.Close() }()

	var hdr [2]byte
	n, err := io.ReadFull(f, hdr[:])
	if err != nil && !errors.Is(err, io.ErrUnexpectedEOF) && !errors.Is(err, io.EOF) {
		return false, fmt.Errorf("read header of %s: %w", p, err)
	}
	return n == 2 && hdr[0] == 0x1f && hdr[1] == 0x8b, nil
}

func writeVerifiedImage(ctx context.Context, writer ImageWriter, target Assessment, imagePath string, compressed bool) (int64, error) {
	f, err := os.Open(imagePath)
	if err != nil {
		return 0, fmt.Errorf("open verified image %s: %w", imagePath, err)
	}
	defer func() { _ = f.Close() }()

	var stream io.Reader = bufio.NewReaderSize(f, 4*1024*1024)
	if compressed {
		gz, err := gzip.NewReader(stream)
		if err != nil {
			return 0, fmt.Errorf("open gzip stream %s: %w", imagePath, err)
		}
		defer func() { _ = gz.Close() }()
		stream = gz
	}

	return writer.WriteImage(ctx, target, stream)
}

func writePlan(out io.Writer, res FlashResult) {
	mode := "DRY-RUN (no data will be written)"
	if !res.DryRun {
		mode = "LIVE WRITE (CONFIRMED)"
	}
	format := "raw .img"
	if res.Compressed {
		format = "gzip-compressed .img.gz (streaming decompress)"
	}

	_, _ = fmt.Fprintf(out, "Mode:         %s\n", mode)
	_, _ = fmt.Fprintf(out, "Target disk:  %s (%s, %s, %s)\n",
		res.Target.DeviceID, res.Target.RawDeviceNode, FormatBytes(res.Target.SizeBytes), res.Target.MediaName)
	_, _ = fmt.Fprintf(out, "Image file:   %s\n", res.ImagePath)
	_, _ = fmt.Fprintf(out, "Image format: %s\n", format)
	_, _ = fmt.Fprintf(out, "SHA-256:      %s (verified)\n", res.ImageSHA256)
	if res.DryRun {
		_, _ = fmt.Fprintf(out, "Next step:    re-run with --confirm=%s to flash this card\n", res.Target.DeviceID)
	}
}

// MacOSRawWriter unmounts the target disk, streams the image into /dev/rdiskN via
// `sudo dd bs=4m`, flushes buffers, and ejects the card cleanly.
type MacOSRawWriter struct {
	Runner Runner
	Out    io.Writer
}

// WriteImage unmounts, flashes, syncs, and ejects target.
func (w MacOSRawWriter) WriteImage(ctx context.Context, target Assessment, r io.Reader) (int64, error) {
	if !target.Eligible {
		return 0, fmt.Errorf("refusing to write ineligible target %s", target.DeviceID)
	}
	rawNode, err := RawDevicePath(target.DeviceID)
	if err != nil {
		return 0, err
	}
	runner := w.Runner
	if runner == nil {
		runner = ExecRunner{}
	}
	out := w.Out
	if out == nil {
		out = io.Discard
	}

	_, _ = fmt.Fprintf(out, "Unmounting %s...\n", target.DeviceNode)
	if _, err := runner.Run(ctx, "diskutil", "unmountDisk", target.DeviceNode); err != nil {
		return 0, fmt.Errorf("unmount %s: %w", target.DeviceNode, err)
	}

	_, _ = fmt.Fprintf(out, "Streaming image to %s (sudo may prompt for password)...\n", rawNode)
	counter := &progressReader{r: r, out: out, stepBytes: 64 * 1024 * 1024}

	cmd := exec.CommandContext(ctx, "sudo", "dd", "of="+rawNode, "bs=4m")
	cmd.Stdin = counter
	cmd.Stdout = out
	cmd.Stderr = out
	if err := cmd.Run(); err != nil {
		return counter.total, fmt.Errorf("write image to %s: %w", rawNode, err)
	}

	_, _ = fmt.Fprintf(out, "Wrote %s total. Syncing and ejecting %s...\n", FormatBytes(counter.total), target.DeviceNode)
	if _, err := runner.Run(ctx, "sync"); err != nil {
		return counter.total, fmt.Errorf("sync after flash: %w", err)
	}
	if _, err := runner.Run(ctx, "diskutil", "eject", target.DeviceNode); err != nil {
		if strings.Contains(err.Error(), "Failed to find disk") {
			_, _ = fmt.Fprintf(out, "Flash complete. %s was already detached after sync.\n", target.DeviceID)
			return counter.total, nil
		}
		return counter.total, fmt.Errorf("eject %s: %w", target.DeviceNode, err)
	}
	_, _ = fmt.Fprintf(out, "Flash complete. %s safely ejected.\n", target.DeviceID)
	return counter.total, nil
}

type progressReader struct {
	r         io.Reader
	out       io.Writer
	total     int64
	nextLog   int64
	stepBytes int64
}

func (p *progressReader) Read(buf []byte) (int, error) {
	n, err := p.r.Read(buf)
	if n > 0 {
		p.total += int64(n)
		if p.nextLog == 0 {
			p.nextLog = p.stepBytes
		}
		if p.total >= p.nextLog {
			_, _ = fmt.Fprintf(p.out, "  written %s...\n", FormatBytes(p.total))
			for p.nextLog <= p.total {
				p.nextLog += p.stepBytes
			}
		}
	}
	return n, err
}
