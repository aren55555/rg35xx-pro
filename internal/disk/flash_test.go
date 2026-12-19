package disk

import (
	"bytes"
	"compress/gzip"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

type roundTripFunc func(*http.Request) (*http.Response, error)

func (f roundTripFunc) RoundTrip(req *http.Request) (*http.Response, error) {
	return f(req)
}

type spyWriter struct {
	called  bool
	target  Assessment
	written bytes.Buffer
}

func (s *spyWriter) WriteImage(_ context.Context, target Assessment, r io.Reader) (int64, error) {
	s.called = true
	s.target = target
	return io.Copy(&s.written, r)
}

func singleKingstonRunner() fakeRunner {
	listPlist := `<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
	<key>WholeDisks</key>
	<array>
		<string>disk0</string>
		<string>disk6</string>
		<string>disk7</string>
	</array>
	<key>AllDisksAndPartitions</key>
	<array>
		<dict>
			<key>DeviceIdentifier</key><string>disk0</string>
			<key>OSInternal</key><true/>
			<key>Size</key><integer>1000555581440</integer>
		</dict>
		<dict>
			<key>DeviceIdentifier</key><string>disk6</string>
			<key>Size</key><integer>62534975488</integer>
			<key>Partitions</key>
			<array>
				<dict>
					<key>DeviceIdentifier</key><string>disk6s1</string>
					<key>DiskUUID</key><string>A0085546-4166-744A-A353-FCA9272B8E45</string>
					<key>VolumeName</key><string>NO NAME</string>
				</dict>
				<dict>
					<key>DeviceIdentifier</key><string>disk6s2</string>
					<key>DiskUUID</key><string>A0085546-4166-744A-A353-FCA9272B8E46</string>
					<key>VolumeName</key><string>Volumn</string>
				</dict>
			</array>
		</dict>
		<dict>
			<key>DeviceIdentifier</key><string>disk7</string>
			<key>Content</key><string>FDisk_partition_scheme</string>
			<key>Size</key><integer>63864569856</integer>
			<key>Partitions</key>
			<array>
				<dict>
					<key>DeviceIdentifier</key><string>disk7s1</string>
					<key>Content</key><string>Windows_NTFS</string>
					<key>VolumeName</key><string>KINGSTON</string>
				</dict>
			</array>
		</dict>
	</array>
</dict>
</plist>`

	return fakeRunner{
		responses: map[string][]byte{
			"diskutil list -plist":       []byte(listPlist),
			"diskutil info -plist disk0": []byte(makeInfoPlist("disk0", true, false, false, "Physical", "Apple Fabric", "APPLE SSD", 1000555581440, true)),
			"diskutil info -plist disk6": []byte(makeInfoPlist("disk6", false, true, true, "Physical", "USB", "STORAGE DEVICE", 62534975488, true)),
			"diskutil info -plist disk7": []byte(makeInfoPlist("disk7", false, true, true, "Physical", "USB", "STORAGE DEVICE", 63864569856, true)),
		},
	}
}

func makeGzipFixture(t *testing.T, payload []byte) (string, string) {
	t.Helper()
	var buf bytes.Buffer
	gz := gzip.NewWriter(&buf)
	if _, err := gz.Write(payload); err != nil {
		t.Fatalf("gzip write: %v", err)
	}
	if err := gz.Close(); err != nil {
		t.Fatalf("gzip close: %v", err)
	}
	p := filepath.Join(t.TempDir(), "muos-rg35xxpro.img.gz")
	if err := os.WriteFile(p, buf.Bytes(), 0o644); err != nil {
		t.Fatalf("write fixture: %v", err)
	}
	sum := sha256.Sum256(buf.Bytes())
	return p, hex.EncodeToString(sum[:])
}

func TestFlashDryRunDefault(t *testing.T) {
	imgPath, imgSHA := makeGzipFixture(t, []byte("muos-fake-image-payload"))
	writer := &spyWriter{}
	var out bytes.Buffer

	flasher := &Flasher{
		Runner: singleKingstonRunner(),
		Writer: writer,
		Out:    &out,
	}

	res, err := flasher.Flash(context.Background(), FlashOptions{
		ImagePath:      imgPath,
		ExpectedSHA256: imgSHA,
		Policy:         defaultPolicy(),
	})
	if err != nil {
		t.Fatalf("dry-run Flash failed: %v", err)
	}
	if !res.DryRun {
		t.Fatal("expected DryRun=true when ConfirmDisk is empty")
	}
	if writer.called {
		t.Fatal("Writer.WriteImage must NEVER be called during dry-run")
	}
	if res.Target.DeviceID != "disk7" {
		t.Errorf("got target %q, want disk7", res.Target.DeviceID)
	}
	if !res.Compressed {
		t.Error("expected Compressed=true for .img.gz fixture")
	}
	if !strings.Contains(out.String(), "--confirm=disk7") {
		t.Errorf("expected dry-run plan to show --confirm=disk7, got:\n%s", out.String())
	}
}

func TestFlashConfirmedGzipStreamsDecompressed(t *testing.T) {
	wantPayload := []byte("HELLO-RG35XX-PRO-MUOS-IMAGE-BYTES")
	imgPath, imgSHA := makeGzipFixture(t, wantPayload)
	writer := &spyWriter{}

	flasher := &Flasher{
		Runner: singleKingstonRunner(),
		Writer: writer,
		Out:    &bytes.Buffer{},
	}

	res, err := flasher.Flash(context.Background(), FlashOptions{
		TargetDisk:     "disk7",
		ConfirmDisk:    "disk7",
		ImagePath:      imgPath,
		ExpectedSHA256: imgSHA,
		Policy:         defaultPolicy(),
	})
	if err != nil {
		t.Fatalf("confirmed Flash failed: %v", err)
	}
	if res.DryRun {
		t.Fatal("expected DryRun=false when confirmed")
	}
	if !writer.called {
		t.Fatal("expected Writer.WriteImage to be called")
	}
	if !bytes.Equal(writer.written.Bytes(), wantPayload) {
		t.Errorf("written bytes = %q, want %q", writer.written.Bytes(), wantPayload)
	}
	if res.BytesWritten != int64(len(wantPayload)) {
		t.Errorf("BytesWritten = %d, want %d", res.BytesWritten, len(wantPayload))
	}
}

func TestFlashRefusesSafetyViolations(t *testing.T) {
	imgPath, imgSHA := makeGzipFixture(t, []byte("payload"))
	badSHA := strings.Repeat("a", 64)

	tests := []struct {
		name    string
		opts    FlashOptions
		wantErr string
	}{
		{
			name: "refuses OEM card even when explicitly targeted and confirmed",
			opts: FlashOptions{
				TargetDisk:     "disk6",
				ConfirmDisk:    "disk6",
				ImagePath:      imgPath,
				ExpectedSHA256: imgSHA,
				Policy:         defaultPolicy(),
			},
			wantErr: "stock Anbernic OEM",
		},
		{
			name: "refuses internal SSD even when explicitly confirmed",
			opts: FlashOptions{
				TargetDisk:     "disk0",
				ConfirmDisk:    "disk0",
				ImagePath:      imgPath,
				ExpectedSHA256: imgSHA,
				Policy:         defaultPolicy(),
			},
			wantErr: "internal/OS-internal",
		},
		{
			name: "refuses confirm mismatch",
			opts: FlashOptions{
				TargetDisk:     "disk7",
				ConfirmDisk:    "disk9",
				ImagePath:      imgPath,
				ExpectedSHA256: imgSHA,
				Policy:         defaultPolicy(),
			},
			wantErr: "does not match target disk",
		},
		{
			name: "refuses SHA-256 mismatch",
			opts: FlashOptions{
				TargetDisk:     "disk7",
				ConfirmDisk:    "disk7",
				ImagePath:      imgPath,
				ExpectedSHA256: badSHA,
				Policy:         defaultPolicy(),
			},
			wantErr: "SHA-256 mismatch",
		},
		{
			name: "refuses missing SHA-256",
			opts: FlashOptions{
				TargetDisk:  "disk7",
				ConfirmDisk: "disk7",
				ImagePath:   imgPath,
				Policy:      defaultPolicy(),
			},
			wantErr: "SHA-256 checksum is required",
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			writer := &spyWriter{}
			flasher := &Flasher{
				Runner: singleKingstonRunner(),
				Writer: writer,
				Out:    &bytes.Buffer{},
			}
			_, err := flasher.Flash(context.Background(), tc.opts)
			if err == nil {
				t.Fatalf("expected error containing %q, got nil", tc.wantErr)
			}
			if !strings.Contains(err.Error(), tc.wantErr) {
				t.Errorf("got error %q, want substring %q", err.Error(), tc.wantErr)
			}
			if writer.called {
				t.Fatal("Writer.WriteImage MUST NOT be called when safety check fails")
			}
		})
	}
}

func TestFlashDownloadAndCacheVerification(t *testing.T) {
	payload := []byte("raw-muos-image-data")
	var gzBuf bytes.Buffer
	gz := gzip.NewWriter(&gzBuf)
	if _, err := gz.Write(payload); err != nil {
		t.Fatalf("gzip write: %v", err)
	}
	if err := gz.Close(); err != nil {
		t.Fatalf("gzip close: %v", err)
	}
	gzBytes := gzBuf.Bytes()
	sum := sha256.Sum256(gzBytes)
	wantSHA := hex.EncodeToString(sum[:])

	hits := 0
	client := &http.Client{
		Transport: roundTripFunc(func(_ *http.Request) (*http.Response, error) {
			hits++
			return &http.Response{
				StatusCode: http.StatusOK,
				Status:     "200 OK",
				Body:       io.NopCloser(bytes.NewReader(gzBytes)),
				Header:     make(http.Header),
			}, nil
		}),
	}

	cacheDir := t.TempDir()
	writer := &spyWriter{}
	flasher := &Flasher{
		Runner:     singleKingstonRunner(),
		HTTPClient: client,
		Writer:     writer,
		Out:        &bytes.Buffer{},
	}

	opts := FlashOptions{
		ImageURL:       "https://releases.example.com/muOS-RG35XXPRO.img.gz",
		ExpectedSHA256: wantSHA,
		CacheDir:       cacheDir,
		Policy:         defaultPolicy(),
	}

	// First dry-run downloads and caches the image.
	res1, err := flasher.Flash(context.Background(), opts)
	if err != nil {
		t.Fatalf("first flash failed: %v", err)
	}
	if hits != 1 {
		t.Fatalf("expected 1 HTTP download, got %d", hits)
	}
	if !res1.DryRun || writer.called {
		t.Fatal("first run should be dry-run")
	}

	// Second confirmed run reuses the cached file without re-downloading.
	opts.ConfirmDisk = "disk7"
	res2, err := flasher.Flash(context.Background(), opts)
	if err != nil {
		t.Fatalf("second flash failed: %v", err)
	}
	if hits != 1 {
		t.Fatalf("expected cache hit (still 1 download), got %d", hits)
	}
	if !writer.called || !bytes.Equal(writer.written.Bytes(), payload) {
		t.Errorf("unexpected written payload: %q", writer.written.Bytes())
	}
	if res2.BytesWritten != int64(len(payload)) {
		t.Errorf("BytesWritten = %d, want %d", res2.BytesWritten, len(payload))
	}
}

func TestFlashReleasePageUsesCachedFilenameOrGuidesUser(t *testing.T) {
	payload := []byte("cached-muos-image")
	sum := sha256.Sum256(payload)
	wantSHA := hex.EncodeToString(sum[:])

	cacheDir := t.TempDir()
	filename := "MustardOS_RG35XX-PRO_2606.0_ANDROMEDA-db2a3bd0.img.gz"

	flasher := &Flasher{
		Runner: singleKingstonRunner(),
		Writer: &spyWriter{},
		Out:    &bytes.Buffer{},
	}

	opts := FlashOptions{
		ImageFilename:  filename,
		ImageURL:       "https://muos.dev/release/current/2606_0#rg35xx-pro",
		ExpectedSHA256: wantSHA,
		CacheDir:       cacheDir,
		Policy:         defaultPolicy(),
	}

	// Missing cache file with a non-direct release URL gives clear download guidance.
	_, err := flasher.Flash(context.Background(), opts)
	if err == nil || !strings.Contains(err.Error(), "release page rather than a direct") {
		t.Fatalf("expected release page guidance error, got: %v", err)
	}

	// Once placed into cacheDir/filename, dry-run finds and verifies it automatically.
	cachedPath := filepath.Join(cacheDir, filename)
	if err := os.WriteFile(cachedPath, payload, 0o644); err != nil {
		t.Fatalf("write cached file: %v", err)
	}
	res, err := flasher.Flash(context.Background(), opts)
	if err != nil {
		t.Fatalf("expected cached file to verify cleanly, got: %v", err)
	}
	if !res.DryRun || res.ImagePath != cachedPath {
		t.Errorf("unexpected result: %+v", res)
	}
}
