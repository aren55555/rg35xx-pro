package disk

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func defaultPolicy() Policy {
	return Policy{
		MaxDiskSizeBytes: 128 << 30, // 128 GiB
		RequireRemovable: true,
		RequireExternal:  true,
	}
}

func TestRealOEMCardFixtureRefused(t *testing.T) {
	snapshotDir := filepath.Join("..", "..", "docs", "oem-card-snapshot")
	listBytes, err := os.ReadFile(filepath.Join(snapshotDir, "diskutil-list-disk6.plist"))
	if err != nil {
		t.Fatalf("read OEM list fixture: %v", err)
	}
	infoBytes, err := os.ReadFile(filepath.Join(snapshotDir, "diskutil-info-disk6.plist"))
	if err != nil {
		t.Fatalf("read OEM info fixture: %v", err)
	}

	runner := fakeRunner{
		responses: map[string][]byte{
			"diskutil list -plist":       listBytes,
			"diskutil info -plist disk6": infoBytes,
		},
	}

	assessments, err := Detect(context.Background(), runner, defaultPolicy())
	if err != nil {
		t.Fatalf("Detect failed: %v", err)
	}
	if len(assessments) != 1 {
		t.Fatalf("got %d assessments, want 1", len(assessments))
	}

	a := assessments[0]
	if a.DeviceID != "disk6" {
		t.Errorf("got DeviceID = %q, want disk6", a.DeviceID)
	}
	if len(a.Partitions) != 7 {
		t.Errorf("got %d partitions, want 7", len(a.Partitions))
	}
	if a.Eligible {
		t.Fatal("stock Anbernic OEM TF1 card MUST NOT be eligible")
	}
	if !a.IsStockOEM {
		t.Fatal("expected IsStockOEM = true for real OEM fixture")
	}
	if !hasReasonContaining(a.Reasons, "stock Anbernic OEM TF1 card") {
		t.Errorf("expected stock OEM refusal reason, got %v", a.Reasons)
	}
}

func TestEvaluateDiskScenarios(t *testing.T) {
	policy := defaultPolicy()

	tests := []struct {
		name           string
		entry          DiskListEntry
		info           DiskInfo
		wantEligible   bool
		wantStockOEM   bool
		wantReasonPart string
	}{
		{
			name: "valid new 64GB Kingston Canvas Select Plus",
			entry: DiskListEntry{
				DeviceIdentifier: "disk7",
				Content:          "FDisk_partition_scheme",
				Size:             63864569856,
				Partitions: []Partition{
					{
						DeviceIdentifier: "disk7s1",
						Content:          "Windows_NTFS",
						VolumeName:       "KINGSTON",
						MountPoint:       "/Volumes/KINGSTON",
						Size:             63847792640,
					},
				},
			},
			info: DiskInfo{
				DeviceIdentifier:               "disk7",
				DeviceNode:                     "/dev/disk7",
				ParentWholeDisk:                "disk7",
				WholeDisk:                      true,
				Internal:                       false,
				Removable:                      true,
				RemovableMedia:                 true,
				RemovableMediaOrExternalDevice: true,
				Ejectable:                      true,
				VirtualOrPhysical:              "Physical",
				BusProtocol:                    "USB",
				MediaName:                      "STORAGE DEVICE",
				TotalSize:                      63864569856,
				Writable:                       true,
				WritableMedia:                  true,
			},
			wantEligible: true,
		},
		{
			name: "valid previously flashed muOS 2606.0 Andromeda 64GB Kingston card",
			entry: DiskListEntry{
				DeviceIdentifier: "disk18",
				Content:          "GUID_partition_scheme",
				Size:             62537072640,
				Partitions: []Partition{
					{DeviceIdentifier: "disk18s1", Content: "EFI", DiskUUID: "A0085546-4166-744A-A353-FCA9272B8E45", Size: 8388608},
					{DeviceIdentifier: "disk18s2", Content: "EFI", DiskUUID: "A0085546-4166-744A-A353-FCA9272B8E46", VolumeName: "BOOT", Size: 33554432},
					{DeviceIdentifier: "disk18s3", Content: "EFI", DiskUUID: "A0085546-4166-744A-A353-FCA9272B8E47", Size: 16777216},
					{DeviceIdentifier: "disk18s4", Content: "EFI", DiskUUID: "A0085546-4166-744A-A353-FCA9272B8E48", Size: 67108864},
					{DeviceIdentifier: "disk18s5", Content: "EFI", DiskUUID: "FDC8B2CA-11C9-4425-98C5-06614BA15FA3", Size: 8589934592},
					{DeviceIdentifier: "disk18s6", Content: "Microsoft Basic Data", DiskUUID: "35E86175-2D68-4610-9485-BB49A9F69576", VolumeName: "MustardOS", Size: 4194304},
				},
			},
			info: DiskInfo{
				DeviceIdentifier:               "disk18",
				DeviceNode:                     "/dev/disk18",
				ParentWholeDisk:                "disk18",
				WholeDisk:                      true,
				Internal:                       false,
				RemovableMediaOrExternalDevice: true,
				Ejectable:                      true,
				VirtualOrPhysical:              "Physical",
				BusProtocol:                    "USB",
				MediaName:                      "STORAGE DEVICE",
				TotalSize:                      62537072640,
				Writable:                       true,
				WritableMedia:                  true,
			},
			wantEligible: true,
		},
		{
			name: "internal Apple SSD refused",
			entry: DiskListEntry{
				DeviceIdentifier: "disk0",
				Content:          "GUID_partition_scheme",
				Size:             1000555581440,
				OSInternal:       true,
				Partitions: []Partition{
					{DeviceIdentifier: "disk0s1", Content: "Apple_APFS_ISC", Size: 524288000},
					{DeviceIdentifier: "disk0s2", Content: "Apple_APFS", Size: 994662584320},
				},
			},
			info: DiskInfo{
				DeviceIdentifier:               "disk0",
				DeviceNode:                     "/dev/disk0",
				ParentWholeDisk:                "disk0",
				WholeDisk:                      true,
				Internal:                       true,
				OSInternalMedia:                true,
				RemovableMediaOrExternalDevice: false,
				Ejectable:                      false,
				VirtualOrPhysical:              "Physical",
				BusProtocol:                    "Apple Fabric",
				MediaName:                      "APPLE SSD AP1024Z",
				TotalSize:                      1000555581440,
				Writable:                       true,
				WritableMedia:                  true,
			},
			wantEligible:   false,
			wantReasonPart: "internal/OS-internal disk",
		},
		{
			name: "synthesized APFS container refused",
			entry: DiskListEntry{
				DeviceIdentifier: "disk3",
				Content:          "Apple_APFS_Container",
				Size:             994662584320,
				APFSPhysicalStores: []APFSStore{
					{DeviceIdentifier: "disk0s2"},
				},
				APFSVolumes: []APFSVolume{
					{DeviceIdentifier: "disk3s1s1", VolumeName: "Macintosh HD", MountPoint: "/", OSInternal: true},
					{DeviceIdentifier: "disk3s5", VolumeName: "Data", MountPoint: "/System/Volumes/Data"},
				},
			},
			info: DiskInfo{
				DeviceIdentifier:  "disk3",
				DeviceNode:        "/dev/disk3",
				ParentWholeDisk:   "disk3",
				WholeDisk:         true,
				Internal:          true,
				VirtualOrPhysical: "Virtual",
				Content:           "Apple_APFS_Container",
				TotalSize:         994662584320,
				Writable:          true,
				WritableMedia:     true,
			},
			wantEligible:   false,
			wantReasonPart: "not a physical disk",
		},
		{
			name: "iOS Simulator disk image refused",
			entry: DiskListEntry{
				DeviceIdentifier: "disk4",
				Content:          "GUID_partition_scheme",
				Size:             19327352832,
				Partitions: []Partition{
					{DeviceIdentifier: "disk4s1", Content: "Apple_APFS", Size: 19320000000},
				},
			},
			info: DiskInfo{
				DeviceIdentifier:               "disk4",
				DeviceNode:                     "/dev/disk4",
				ParentWholeDisk:                "disk4",
				WholeDisk:                      true,
				Internal:                       false,
				RemovableMediaOrExternalDevice: true,
				Ejectable:                      true,
				VirtualOrPhysical:              "Virtual",
				BusProtocol:                    "Disk Image",
				MediaName:                      "Apple Disk Image Media",
				SystemImage:                    true,
				TotalSize:                      19327352832,
				Writable:                       false,
				WritableMedia:                  false,
			},
			wantEligible:   false,
			wantReasonPart: "not a physical disk",
		},
		{
			name: "oversized 1TB external backup SSD refused",
			entry: DiskListEntry{
				DeviceIdentifier: "disk8",
				Content:          "GUID_partition_scheme",
				Size:             1000204886016,
				Partitions: []Partition{
					{DeviceIdentifier: "disk8s1", Content: "Microsoft Basic Data", VolumeName: "Backups", Size: 1000000000000},
				},
			},
			info: DiskInfo{
				DeviceIdentifier:               "disk8",
				DeviceNode:                     "/dev/disk8",
				ParentWholeDisk:                "disk8",
				WholeDisk:                      true,
				Internal:                       false,
				RemovableMediaOrExternalDevice: true,
				Ejectable:                      true,
				VirtualOrPhysical:              "Physical",
				BusProtocol:                    "USB",
				MediaName:                      "Samsung T7",
				TotalSize:                      1000204886016,
				Writable:                       true,
				WritableMedia:                  true,
			},
			wantEligible:   false,
			wantReasonPart: "exceeds safety limit",
		},
		{
			name: "OEM card caught by Volumn layout even without UUIDs",
			entry: DiskListEntry{
				DeviceIdentifier: "disk9",
				Content:          "GUID_partition_scheme",
				Size:             62534975488,
				Partitions: []Partition{
					{DeviceIdentifier: "disk9s1", VolumeName: "NO NAME"},
					{DeviceIdentifier: "disk9s2", VolumeName: "Volumn"},
				},
			},
			info: DiskInfo{
				DeviceIdentifier:               "disk9",
				DeviceNode:                     "/dev/disk9",
				ParentWholeDisk:                "disk9",
				WholeDisk:                      true,
				Internal:                       false,
				RemovableMediaOrExternalDevice: true,
				Ejectable:                      true,
				VirtualOrPhysical:              "Physical",
				BusProtocol:                    "USB",
				MediaName:                      "STORAGE DEVICE",
				TotalSize:                      62534975488,
				Writable:                       true,
				WritableMedia:                  true,
			},
			wantEligible:   false,
			wantStockOEM:   true,
			wantReasonPart: "stock Anbernic OEM",
		},
		{
			name: "partition slice instead of whole disk refused",
			entry: DiskListEntry{
				DeviceIdentifier: "disk7s1",
				Size:             63847792640,
			},
			info: DiskInfo{
				DeviceIdentifier:               "disk7s1",
				DeviceNode:                     "/dev/disk7s1",
				ParentWholeDisk:                "disk7",
				WholeDisk:                      false,
				Internal:                       false,
				RemovableMediaOrExternalDevice: true,
				Ejectable:                      true,
				VirtualOrPhysical:              "Physical",
				TotalSize:                      63847792640,
				Writable:                       true,
				WritableMedia:                  true,
			},
			wantEligible:   false,
			wantReasonPart: "not a whole disk",
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			got := Evaluate(tc.entry, tc.info, policy)
			if got.Eligible != tc.wantEligible {
				t.Errorf("Eligible = %v, want %v (reasons=%v)", got.Eligible, tc.wantEligible, got.Reasons)
			}
			if got.IsStockOEM != tc.wantStockOEM {
				t.Errorf("IsStockOEM = %v, want %v", got.IsStockOEM, tc.wantStockOEM)
			}
			if tc.wantReasonPart != "" && !hasReasonContaining(got.Reasons, tc.wantReasonPart) {
				t.Errorf("expected reason containing %q, got %v", tc.wantReasonPart, got.Reasons)
			}
		})
	}
}

func TestDetectMixedMacOSHost(t *testing.T) {
	listPlist := `<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
	<key>WholeDisks</key>
	<array>
		<string>disk0</string>
		<string>disk3</string>
		<string>disk6</string>
		<string>disk7</string>
	</array>
	<key>AllDisksAndPartitions</key>
	<array>
		<dict>
			<key>DeviceIdentifier</key><string>disk0</string>
			<key>Content</key><string>GUID_partition_scheme</string>
			<key>OSInternal</key><true/>
			<key>Size</key><integer>1000555581440</integer>
			<key>Partitions</key>
			<array>
				<dict>
					<key>DeviceIdentifier</key><string>disk0s2</string>
					<key>Content</key><string>Apple_APFS</string>
					<key>Size</key><integer>994662584320</integer>
				</dict>
			</array>
		</dict>
		<dict>
			<key>DeviceIdentifier</key><string>disk3</string>
			<key>Content</key><string>Apple_APFS_Container</string>
			<key>Size</key><integer>994662584320</integer>
			<key>APFSVolumes</key>
			<array>
				<dict>
					<key>DeviceIdentifier</key><string>disk3s1s1</string>
					<key>MountPoint</key><string>/</string>
					<key>OSInternal</key><true/>
				</dict>
			</array>
		</dict>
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

	runner := fakeRunner{
		responses: map[string][]byte{
			"diskutil list -plist":       []byte(listPlist),
			"diskutil info -plist disk0": []byte(makeInfoPlist("disk0", true, false, false, "Physical", "Apple Fabric", "APPLE SSD", 1000555581440, true)),
			"diskutil info -plist disk3": []byte(makeInfoPlist("disk3", true, false, false, "Virtual", "", "APFS Container", 994662584320, true)),
			"diskutil info -plist disk6": []byte(makeInfoPlist("disk6", false, true, true, "Physical", "USB", "STORAGE DEVICE", 62534975488, true)),
			"diskutil info -plist disk7": []byte(makeInfoPlist("disk7", false, true, true, "Physical", "USB", "STORAGE DEVICE", 63864569856, true)),
		},
	}

	assessments, err := Detect(context.Background(), runner, defaultPolicy())
	if err != nil {
		t.Fatalf("Detect failed: %v", err)
	}

	var eligible []string
	for _, a := range assessments {
		if a.Eligible {
			eligible = append(eligible, a.DeviceID)
		}
	}
	if len(eligible) != 1 || eligible[0] != "disk7" {
		t.Fatalf("expected only [disk7] eligible, got %v", eligible)
	}
}

type fakeRunner struct {
	responses map[string][]byte
}

func (f fakeRunner) Run(_ context.Context, name string, args ...string) ([]byte, error) {
	key := name + " " + strings.Join(args, " ")
	out, ok := f.responses[key]
	if !ok {
		return nil, fmt.Errorf("unexpected command: %s", key)
	}
	return out, nil
}

func makeInfoPlist(id string, internal, removable, ejectable bool, vop, bus, media string, size int64, writable bool) string {
	boolTag := func(b bool) string {
		if b {
			return "<true/>"
		}
		return "<false/>"
	}
	return fmt.Sprintf(`<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
	<key>DeviceIdentifier</key><string>%s</string>
	<key>DeviceNode</key><string>/dev/%s</string>
	<key>ParentWholeDisk</key><string>%s</string>
	<key>WholeDisk</key><true/>
	<key>Internal</key>%s
	<key>OSInternalMedia</key>%s
	<key>RemovableMediaOrExternalDevice</key>%s
	<key>Ejectable</key>%s
	<key>VirtualOrPhysical</key><string>%s</string>
	<key>BusProtocol</key><string>%s</string>
	<key>MediaName</key><string>%s</string>
	<key>TotalSize</key><integer>%d</integer>
	<key>Writable</key>%s
	<key>WritableMedia</key>%s
</dict>
</plist>`,
		id, id, id,
		boolTag(internal), boolTag(internal),
		boolTag(removable), boolTag(ejectable),
		vop, bus, media, size,
		boolTag(writable), boolTag(writable),
	)
}

func hasReasonContaining(reasons []string, needle string) bool {
	for _, r := range reasons {
		if strings.Contains(r, needle) {
			return true
		}
	}
	return false
}
