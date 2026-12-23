package main

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/aren55555/rg35xx-pro/internal/disk"
)

type stubRunner struct {
	responses map[string][]byte
}

func (s stubRunner) Run(_ context.Context, name string, args ...string) ([]byte, error) {
	key := name + " " + strings.Join(args, " ")
	out, ok := s.responses[key]
	if !ok {
		return nil, fmt.Errorf("unexpected command: %s", key)
	}
	return out, nil
}

type spyImageWriter struct {
	called bool
	data   bytes.Buffer
}

func (w *spyImageWriter) WriteImage(_ context.Context, _ disk.Assessment, r io.Reader) (int64, error) {
	w.called = true
	return io.Copy(&w.data, r)
}

func repoConfigDir() string {
	return filepath.Join("..", "..", "config")
}

func TestConfigValidateCommand(t *testing.T) {
	var stdout, stderr bytes.Buffer
	code := run(context.Background(), []string{"config", "validate", "--config-dir", repoConfigDir()}, deps{}, &stdout, &stderr)
	if code != 0 {
		t.Fatalf("expected exit 0, got %d (stderr=%s)", code, stderr.String())
	}
	if !strings.Contains(stdout.String(), "Config valid.") || !strings.Contains(stdout.String(), "mount-diablo") {
		t.Errorf("unexpected stdout:\n%s", stdout.String())
	}
}

func TestSDDetectCommandTextAndJSON(t *testing.T) {
	runner := mockDiskRunner(t)

	// Text mode with --all
	var stdout, stderr bytes.Buffer
	code := run(context.Background(), []string{"sd", "detect", "--config-dir", repoConfigDir(), "--all"}, deps{runner: runner}, &stdout, &stderr)
	if code != 0 {
		t.Fatalf("expected exit 0, got %d (stderr=%s)", code, stderr.String())
	}
	out := stdout.String()
	if !strings.Contains(out, "[ELIGIBLE] disk7") {
		t.Errorf("expected disk7 eligible in output:\n%s", out)
	}
	if !strings.Contains(out, "[STOCK OEM] disk6") {
		t.Errorf("expected disk6 tagged as STOCK OEM in output:\n%s", out)
	}

	// JSON mode
	stdout.Reset()
	stderr.Reset()
	code = run(context.Background(), []string{"sd", "detect", "--config-dir", repoConfigDir(), "--json"}, deps{runner: runner}, &stdout, &stderr)
	if code != 0 {
		t.Fatalf("expected exit 0 for --json, got %d (stderr=%s)", code, stderr.String())
	}
	var got []disk.Assessment
	if err := json.Unmarshal(stdout.Bytes(), &got); err != nil {
		t.Fatalf("unmarshal json output: %v", err)
	}
	if len(got) != 2 {
		t.Fatalf("expected 2 assessments, got %d", len(got))
	}
}

func TestSDFlashCommandDryRunAndConfirm(t *testing.T) {
	runner := mockDiskRunner(t)
	payload := []byte("fake-raw-muos-image")
	imgPath := filepath.Join(t.TempDir(), "test.img")
	if err := os.WriteFile(imgPath, payload, 0o644); err != nil {
		t.Fatalf("write temp image: %v", err)
	}
	sum := sha256.Sum256(payload)
	sha := hex.EncodeToString(sum[:])

	// Default dry-run never writes.
	writer := &spyImageWriter{}
	var stdout, stderr bytes.Buffer
	code := run(context.Background(), []string{
		"sd", "flash",
		"--config-dir", repoConfigDir(),
		"--image", imgPath,
		"--sha256", sha,
	}, deps{runner: runner, writer: writer}, &stdout, &stderr)
	if code != 0 {
		t.Fatalf("dry-run exit %d (stderr=%s)", code, stderr.String())
	}
	if writer.called {
		t.Fatal("writer must not be called in dry-run")
	}
	if !strings.Contains(stdout.String(), "DRY-RUN") {
		t.Errorf("expected DRY-RUN banner, got:\n%s", stdout.String())
	}

	// Combining --dry-run and --confirm fails.
	stdout.Reset()
	stderr.Reset()
	code = run(context.Background(), []string{
		"sd", "flash",
		"--config-dir", repoConfigDir(),
		"--dry-run",
		"--confirm", "disk7",
		"--image", imgPath,
		"--sha256", sha,
	}, deps{runner: runner, writer: writer}, &stdout, &stderr)
	if code == 0 {
		t.Fatal("expected failure when combining --dry-run and --confirm")
	}

	// Confirmed write streams verified bytes.
	stdout.Reset()
	stderr.Reset()
	code = run(context.Background(), []string{
		"sd", "flash",
		"--config-dir", repoConfigDir(),
		"--confirm", "disk7",
		"--image", imgPath,
		"--sha256", sha,
	}, deps{runner: runner, writer: writer}, &stdout, &stderr)
	if code != 0 {
		t.Fatalf("confirmed flash exit %d (stderr=%s)", code, stderr.String())
	}
	if !writer.called {
		t.Fatal("expected writer to be called on confirmed flash")
	}
	if !bytes.Equal(writer.data.Bytes(), payload) {
		t.Errorf("written bytes = %q, want %q", writer.data.Bytes(), payload)
	}
}

func mockDiskRunner(t *testing.T) stubRunner {
	t.Helper()
	snapshotDir := filepath.Join("..", "..", "docs", "oem-card-snapshot")
	oemInfo, err := os.ReadFile(filepath.Join(snapshotDir, "diskutil-info-disk6.plist"))
	if err != nil {
		t.Fatalf("read OEM info fixture: %v", err)
	}

	listPlist := `<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
	<key>WholeDisks</key>
	<array>
		<string>disk6</string>
		<string>disk7</string>
	</array>
	<key>AllDisksAndPartitions</key>
	<array>
		<dict>
			<key>DeviceIdentifier</key><string>disk6</string>
			<key>Content</key><string>GUID_partition_scheme</string>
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

	kingstonInfo := `<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
	<key>DeviceIdentifier</key><string>disk7</string>
	<key>DeviceNode</key><string>/dev/disk7</string>
	<key>ParentWholeDisk</key><string>disk7</string>
	<key>WholeDisk</key><true/>
	<key>Internal</key><false/>
	<key>OSInternalMedia</key><false/>
	<key>RemovableMediaOrExternalDevice</key><true/>
	<key>Ejectable</key><true/>
	<key>VirtualOrPhysical</key><string>Physical</string>
	<key>BusProtocol</key><string>USB</string>
	<key>MediaName</key><string>STORAGE DEVICE</string>
	<key>TotalSize</key><integer>63864569856</integer>
	<key>Writable</key><true/>
	<key>WritableMedia</key><true/>
</dict>
</plist>`

	return stubRunner{
		responses: map[string][]byte{
			"diskutil list -plist":       []byte(listPlist),
			"diskutil info -plist disk6": oemInfo,
			"diskutil info -plist disk7": []byte(kingstonInfo),
		},
	}
}
