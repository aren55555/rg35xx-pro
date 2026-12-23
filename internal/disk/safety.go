// Package disk implements safe removable microSD detection, policy guards, and image flashing.
package disk

import (
	"fmt"
	"regexp"
	"strings"

	"github.com/aren55555/rg35xx-pro/internal/config"
)

const (
	// anbernicOEMUUIDPrefix matches the sequential DiskUUID prefix observed on
	// factory-supplied Anbernic RG35XX Pro TF1 cards (docs/oem-card-snapshot/).
	anbernicOEMUUIDPrefix = "A0085546-4166-744A-A353-FCA9272B8E4"
)

var wholeDiskIDPattern = regexp.MustCompile(`^disk\d+$`)

// Policy captures the safety constraints enforced before any disk write.
type Policy struct {
	MaxDiskSizeBytes int64
	RequireRemovable bool
	RequireExternal  bool
}

// PolicyFromConfig converts config.SafetySpec into a disk Policy.
func PolicyFromConfig(s config.SafetySpec) Policy {
	return Policy{
		MaxDiskSizeBytes: s.MaxDiskSizeBytes(),
		RequireRemovable: s.RequireRemovable,
		RequireExternal:  s.RequireExternal,
	}
}

// Assessment is the complete safety classification of one macOS disk.
type Assessment struct {
	DeviceID      string
	DeviceNode    string
	RawDeviceNode string
	MediaName     string
	BusProtocol   string
	Content       string
	SizeBytes     int64
	Partitions    []Partition
	APFSVolumes   []APFSVolume
	Eligible      bool
	IsStockOEM    bool
	Reasons       []string
}

// ValidateWholeDiskID verifies diskID is a whole macOS disk identifier like "disk4".
func ValidateWholeDiskID(diskID string) error {
	if !wholeDiskIDPattern.MatchString(diskID) {
		return fmt.Errorf("invalid whole disk identifier %q (expected form diskN, e.g. disk4)", diskID)
	}
	return nil
}

// RawDevicePath returns /dev/rdiskN for a validated whole disk ID.
func RawDevicePath(diskID string) (string, error) {
	if err := ValidateWholeDiskID(diskID); err != nil {
		return "", err
	}
	return "/dev/r" + diskID, nil
}

// Evaluate applies all mandatory disk safety rules without short-circuiting so
// callers see every reason a disk was refused.
func Evaluate(entry ListEntry, info Info, policy Policy) Assessment {
	diskID := info.DeviceIdentifier
	if diskID == "" {
		diskID = entry.DeviceIdentifier
	}

	sizeBytes := info.TotalSize
	if sizeBytes <= 0 {
		sizeBytes = info.Size
	}
	if sizeBytes <= 0 {
		sizeBytes = entry.Size
	}

	deviceNode := info.DeviceNode
	if deviceNode == "" && wholeDiskIDPattern.MatchString(diskID) {
		deviceNode = "/dev/" + diskID
	}

	rawNode := ""
	if wholeDiskIDPattern.MatchString(diskID) {
		rawNode = "/dev/r" + diskID
	}

	content := info.Content
	if content == "" {
		content = entry.Content
	}

	mediaName := info.MediaName
	if mediaName == "" {
		mediaName = info.IORegistryEntryName
	}

	a := Assessment{
		DeviceID:      diskID,
		DeviceNode:    deviceNode,
		RawDeviceNode: rawNode,
		MediaName:     mediaName,
		BusProtocol:   info.BusProtocol,
		Content:       content,
		SizeBytes:     sizeBytes,
		Partitions:    entry.Partitions,
		APFSVolumes:   entry.APFSVolumes,
	}

	if !wholeDiskIDPattern.MatchString(diskID) {
		a.Reasons = append(a.Reasons, fmt.Sprintf("device identifier %q is not a whole disk (diskN)", diskID))
	}

	if !info.WholeDisk {
		a.Reasons = append(a.Reasons, "not a whole disk (WholeDisk=false)")
	}
	if info.ParentWholeDisk != "" && diskID != "" && info.ParentWholeDisk != diskID {
		a.Reasons = append(a.Reasons, fmt.Sprintf("partition of parent disk %s", info.ParentWholeDisk))
	}

	if !strings.EqualFold(info.VirtualOrPhysical, "Physical") {
		vop := info.VirtualOrPhysical
		if vop == "" {
			vop = "unknown"
		}
		a.Reasons = append(a.Reasons, fmt.Sprintf("not a physical disk (VirtualOrPhysical=%s)", vop))
	}

	if info.SystemImage {
		a.Reasons = append(a.Reasons, "macOS system image (SystemImage=true)")
	}

	if policy.RequireExternal {
		if info.Internal || info.OSInternalMedia || entry.OSInternal {
			a.Reasons = append(a.Reasons, "internal/OS-internal disk")
		}
	}

	if policy.RequireRemovable {
		if !info.RemovableMediaOrExternalDevice {
			a.Reasons = append(a.Reasons, "not removable or external media")
		}
		if !info.Ejectable {
			a.Reasons = append(a.Reasons, "not ejectable (Ejectable=false)")
		}
	}

	if !info.Writable || !info.WritableMedia {
		a.Reasons = append(a.Reasons, "disk or media is read-only")
	}

	if sizeBytes <= 0 {
		a.Reasons = append(a.Reasons, "disk capacity is zero or unknown")
	} else if policy.MaxDiskSizeBytes > 0 && sizeBytes > policy.MaxDiskSizeBytes {
		a.Reasons = append(a.Reasons, fmt.Sprintf("size %s exceeds safety limit %s",
			FormatBytes(sizeBytes), FormatBytes(policy.MaxDiskSizeBytes)))
	}

	if hasAPFSOrSystemVolume(entry, info) {
		a.Reasons = append(a.Reasons, "contains APFS container or macOS system volume")
	}

	if isStockAnbernicOEM(entry) {
		a.IsStockOEM = true
		a.Reasons = append(a.Reasons, "matches stock Anbernic OEM TF1 card signature (NEVER flash stock OEM cards)")
	}

	a.Eligible = len(a.Reasons) == 0
	return a
}

func hasAPFSOrSystemVolume(entry ListEntry, info Info) bool {
	if containsAPFS(info.Content) || containsAPFS(entry.Content) || strings.EqualFold(info.FilesystemType, "apfs") {
		return true
	}
	if len(entry.APFSVolumes) > 0 || len(entry.APFSPhysicalStores) > 0 {
		return true
	}
	if isMacOSSystemMount(info.MountPoint) {
		return true
	}
	for _, p := range entry.Partitions {
		if containsAPFS(p.Content) || isMacOSSystemMount(p.MountPoint) {
			return true
		}
	}
	for _, v := range entry.APFSVolumes {
		if v.OSInternal || isMacOSSystemMount(v.MountPoint) {
			return true
		}
	}
	return false
}

func containsAPFS(s string) bool {
	return strings.Contains(strings.ToUpper(s), "APFS")
}

func isMacOSSystemMount(mp string) bool {
	if mp == "" {
		return false
	}
	return mp == "/" || strings.HasPrefix(mp, "/System/Volumes/")
}

func isStockAnbernicOEM(entry ListEntry) bool {
	hasVolumn := false
	hasBaseUUID := false
	hasMustardMarker := false

	for _, p := range entry.Partitions {
		uuid := strings.ToUpper(strings.TrimSpace(p.DiskUUID))
		vol := strings.TrimSpace(p.VolumeName)

		// Partitions s5-s7 on stock Anbernic OEM cards carry sequential UUIDs
		// ...8E49..4B. MustardOS reuses s1-s4 (...8E45..48) for H700 boot,
		// but replaces s5+ with its own rootfs and MustardOS/BOOT volumes.
		if uuid == "A0085546-4166-744A-A353-FCA9272B8E49" ||
			uuid == "A0085546-4166-744A-A353-FCA9272B8E4A" ||
			uuid == "A0085546-4166-744A-A353-FCA9272B8E4B" {
			return true
		}
		if strings.HasPrefix(uuid, anbernicOEMUUIDPrefix) {
			hasBaseUUID = true
		}
		if strings.EqualFold(vol, "Volumn") {
			hasVolumn = true
		}
		if strings.EqualFold(vol, "MustardOS") || strings.EqualFold(vol, "BOOT") {
			hasMustardMarker = true
		}
	}

	// Anbernic's stock TF1 layout includes a multi-partition GPT table with a
	// uniquely misspelled "Volumn" boot-assets partition.
	if hasVolumn && len(entry.Partitions) >= 2 {
		return true
	}
	return hasBaseUUID && !hasMustardMarker
}

// FormatBytes formats a byte count using decimal SI units matching macOS diskutil.
func FormatBytes(n int64) string {
	const (
		kb = 1000.0
		mb = kb * 1000
		gb = mb * 1000
		tb = gb * 1000
	)
	f := float64(n)
	switch {
	case f >= tb:
		return fmt.Sprintf("%.2f TB", f/tb)
	case f >= gb:
		return fmt.Sprintf("%.1f GB", f/gb)
	case f >= mb:
		return fmt.Sprintf("%.1f MB", f/mb)
	case f >= kb:
		return fmt.Sprintf("%.1f KB", f/kb)
	default:
		return fmt.Sprintf("%d B", n)
	}
}
