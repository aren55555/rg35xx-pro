package disk

import (
	"context"
	"fmt"
	"os/exec"
)

// Runner abstracts command execution so diskutil parsing and detection are 100% unit-testable.
type Runner interface {
	Run(ctx context.Context, name string, args ...string) ([]byte, error)
}

// ExecRunner executes real system commands via os/exec.
type ExecRunner struct{}

// Run executes name with args and returns stdout (or an error including stderr).
func (ExecRunner) Run(ctx context.Context, name string, args ...string) ([]byte, error) {
	cmd := exec.CommandContext(ctx, name, args...)
	out, err := cmd.Output()
	if err != nil {
		if ee, ok := err.(*exec.ExitError); ok {
			return nil, fmt.Errorf("run %s %v: %w: %s", name, args, err, string(ee.Stderr))
		}
		return nil, fmt.Errorf("run %s %v: %w", name, args, err)
	}
	return out, nil
}

// ListOutput represents the parsed output of `diskutil list -plist`.
type ListOutput struct {
	AllDisks              []string
	WholeDisks            []string
	AllDisksAndPartitions []DiskListEntry
	VolumesFromDisks      []string
}

// DiskListEntry represents one whole-disk entry under AllDisksAndPartitions.
type DiskListEntry struct {
	DeviceIdentifier   string
	Content            string
	Size               int64
	OSInternal         bool
	Partitions         []Partition
	APFSVolumes        []APFSVolume
	APFSPhysicalStores []APFSStore
}

// Partition represents a single partition slice on a disk.
type Partition struct {
	DeviceIdentifier string
	Content          string
	VolumeName       string
	MountPoint       string
	DiskUUID         string
	VolumeUUID       string
	Size             int64
}

// APFSVolume represents a logical volume inside a synthesized APFS container.
type APFSVolume struct {
	DeviceIdentifier string
	VolumeName       string
	MountPoint       string
	VolumeUUID       string
	Size             int64
	OSInternal       bool
}

// APFSStore represents a physical backing store for an APFS container.
type APFSStore struct {
	DeviceIdentifier string
}

// DiskInfo represents the parsed output of `diskutil info -plist <disk>`.
type DiskInfo struct {
	DeviceIdentifier               string
	DeviceNode                     string
	ParentWholeDisk                string
	WholeDisk                      bool
	Internal                       bool
	OSInternalMedia                bool
	Removable                      bool
	RemovableMedia                 bool
	RemovableMediaOrExternalDevice bool
	Ejectable                      bool
	VirtualOrPhysical              string
	BusProtocol                    string
	MediaName                      string
	IORegistryEntryName            string
	Content                        string
	FilesystemType                 string
	MountPoint                     string
	VolumeName                     string
	Size                           int64
	TotalSize                      int64
	DeviceBlockSize                int64
	Writable                       bool
	WritableMedia                  bool
	SystemImage                    bool
}

// ParseDiskutilList parses the XML plist emitted by `diskutil list -plist`.
func ParseDiskutilList(data []byte) (ListOutput, error) {
	root, err := parsePlistXML(data)
	if err != nil {
		return ListOutput{}, fmt.Errorf("parse diskutil list plist: %w", err)
	}

	out := ListOutput{
		AllDisks:         root.strings("AllDisks"),
		WholeDisks:       root.strings("WholeDisks"),
		VolumesFromDisks: root.strings("VolumesFromDisks"),
	}

	for _, d := range root.dicts("AllDisksAndPartitions") {
		entry := DiskListEntry{
			DeviceIdentifier: d.str("DeviceIdentifier"),
			Content:          d.str("Content"),
			Size:             d.int64Val("Size"),
			OSInternal:       d.boolVal("OSInternal"),
		}
		for _, p := range d.dicts("Partitions") {
			entry.Partitions = append(entry.Partitions, Partition{
				DeviceIdentifier: p.str("DeviceIdentifier"),
				Content:          p.str("Content"),
				VolumeName:       p.str("VolumeName"),
				MountPoint:       p.str("MountPoint"),
				DiskUUID:         p.str("DiskUUID"),
				VolumeUUID:       p.str("VolumeUUID"),
				Size:             p.int64Val("Size"),
			})
		}
		for _, v := range d.dicts("APFSVolumes") {
			entry.APFSVolumes = append(entry.APFSVolumes, APFSVolume{
				DeviceIdentifier: v.str("DeviceIdentifier"),
				VolumeName:       v.str("VolumeName"),
				MountPoint:       v.str("MountPoint"),
				VolumeUUID:       v.str("VolumeUUID"),
				Size:             v.int64Val("Size"),
				OSInternal:       v.boolVal("OSInternal"),
			})
		}
		for _, s := range d.dicts("APFSPhysicalStores") {
			entry.APFSPhysicalStores = append(entry.APFSPhysicalStores, APFSStore{
				DeviceIdentifier: s.str("DeviceIdentifier"),
			})
		}
		out.AllDisksAndPartitions = append(out.AllDisksAndPartitions, entry)
	}

	return out, nil
}

// ParseDiskutilInfo parses the XML plist emitted by `diskutil info -plist <disk>`.
func ParseDiskutilInfo(data []byte) (DiskInfo, error) {
	d, err := parsePlistXML(data)
	if err != nil {
		return DiskInfo{}, fmt.Errorf("parse diskutil info plist: %w", err)
	}

	return DiskInfo{
		DeviceIdentifier:               d.str("DeviceIdentifier"),
		DeviceNode:                     d.str("DeviceNode"),
		ParentWholeDisk:                d.str("ParentWholeDisk"),
		WholeDisk:                      d.boolVal("WholeDisk"),
		Internal:                       d.boolVal("Internal"),
		OSInternalMedia:                d.boolVal("OSInternalMedia"),
		Removable:                      d.boolVal("Removable"),
		RemovableMedia:                 d.boolVal("RemovableMedia"),
		RemovableMediaOrExternalDevice: d.boolVal("RemovableMediaOrExternalDevice"),
		Ejectable:                      d.boolVal("Ejectable"),
		VirtualOrPhysical:              d.str("VirtualOrPhysical"),
		BusProtocol:                    d.str("BusProtocol"),
		MediaName:                      d.str("MediaName"),
		IORegistryEntryName:            d.str("IORegistryEntryName"),
		Content:                        d.str("Content"),
		FilesystemType:                 d.str("FilesystemType"),
		MountPoint:                     d.str("MountPoint"),
		VolumeName:                     d.str("VolumeName"),
		Size:                           d.int64Val("Size"),
		TotalSize:                      d.int64Val("TotalSize"),
		DeviceBlockSize:                d.int64Val("DeviceBlockSize"),
		Writable:                       d.boolVal("Writable"),
		WritableMedia:                  d.boolVal("WritableMedia"),
		SystemImage:                    d.boolVal("SystemImage"),
	}, nil
}

// Detect inspects all macOS whole disks via diskutil (100% read-only) and classifies
// each against policy.
func Detect(ctx context.Context, runner Runner, policy Policy) ([]Assessment, error) {
	listData, err := runner.Run(ctx, "diskutil", "list", "-plist")
	if err != nil {
		return nil, fmt.Errorf("list disks: %w", err)
	}
	listed, err := ParseDiskutilList(listData)
	if err != nil {
		return nil, err
	}

	entriesByID := make(map[string]DiskListEntry, len(listed.AllDisksAndPartitions))
	for _, entry := range listed.AllDisksAndPartitions {
		entriesByID[entry.DeviceIdentifier] = entry
	}

	wholeDisks := listed.WholeDisks
	if len(wholeDisks) == 0 {
		for _, entry := range listed.AllDisksAndPartitions {
			wholeDisks = append(wholeDisks, entry.DeviceIdentifier)
		}
	}

	assessments := make([]Assessment, 0, len(wholeDisks))
	for _, diskID := range wholeDisks {
		infoData, err := runner.Run(ctx, "diskutil", "info", "-plist", diskID)
		if err != nil {
			return nil, fmt.Errorf("inspect disk %s: %w", diskID, err)
		}
		info, err := ParseDiskutilInfo(infoData)
		if err != nil {
			return nil, fmt.Errorf("parse info for %s: %w", diskID, err)
		}
		entry := entriesByID[diskID]
		assessments = append(assessments, Evaluate(entry, info, policy))
	}

	return assessments, nil
}
