# Stock OEM TF1 MicroSD Card Snapshot

Read-only metadata snapshot of the factory-supplied Anbernic RG35XX Pro 64GB TF1 microSD card as originally delivered on **2026-12-11**.

> **Safety rule:** Never modify or flash either stock OEM TF1 card. Both OEM cards remain untouched as factory fallbacks.

## Files in This Snapshot
- [`diskutil-list-disk6.plist`](./diskutil-list-disk6.plist) — Raw `diskutil list -plist` output (used as a unit-test fixture for OEM-card refusal in `internal/disk`).
- [`diskutil-info-disk6.plist`](./diskutil-info-disk6.plist) — Raw `diskutil info -plist` output for the whole physical disk.

## Disk Summary
- **Total capacity:** `62,534,975,488` bytes (~62.53 GB / 58.24 GiB)
- **Partition scheme:** `GUID_partition_scheme` (512-byte blocks, 7 partitions)
- **OEM detection signature:** 7 `Microsoft Basic Data` partitions including the 33.55 MB `Volumn` partition (Anbernic's spelling) and sequential `DiskUUID` values `A0085546-4166-744A-A353-FCA9272B8E45`–`4B`.

## Partition Layout

| Partition | Type | Volume Name | Size | Notes |
| --- | --- | --- | --- | --- |
| `s1` | Microsoft Basic Data | `NO NAME` | 47.24 GB | User/ROMs partition (44 GiB fs; 27 GiB used, 17 GiB free) |
| `s2` | Microsoft Basic Data | `Volumn` | 33.55 MB | Boot assets (`bootlogo.bmp`, `fastbootlogo.bmp`, `bat/`, fonts, `magic.bin`; 4.4 MiB used) |
| `s3` | Microsoft Basic Data | *(unnamed)* | 16.78 MB | Stock OS / bootloader partition |
| `s4` | Microsoft Basic Data | *(unnamed)* | 67.11 MB | Stock OS / kernel partition |
| `s5` | Microsoft Basic Data | *(unnamed)* | 7.52 GB | Stock OS rootfs |
| `s6` | Microsoft Basic Data | *(unnamed)* | 4.29 GB | Stock OS partition |
| `s7` | Microsoft Basic Data | *(unnamed)* | 2.68 GB | Stock OS partition |

## Mounted Directory Summary (Read-Only)

### `NO NAME` (`s1`, 27 GiB used)
| Directory | Size |
| --- | --- |
| `Roms/` | 27G |
| `anbernic/` | 405M |
| `Music/` | 243M |
| `save/` | 23M |
| `Video/` | 4.2M |
| `PDF/` | 544K |
| `EXE/` | 96K |
| `System Volume Information/` | 96K |
| `Ebook/` | 32K |
| `Emu/` | 32K |

### `Volumn` (`s2`, 4.4 MiB used)
- `bat/` (2.5M — `bat0.bmp`–`bat10.bmp`, `bat_blank.bmp`, `bat_htmp.bmp`, `bat_ltmp.bmp`, `battery.bmp`, `battery_charge.bmp`, `bempty.bmp`, `bootlogo.bmp`, `low_pwr.bmp`)
- `bootlogo.bmp` (902K)
- `fastbootlogo.bmp` (186K)
- `font24.sft` (338K)
- `font32.sft` (350K)
- `magic.bin` (2.0K)

## Local Raw Image Backup Procedure (Strictly Read-Only)

Raw full-card backups are stored **locally outside Git** (e.g., `~/Backups/rg35xx-pro/`) because the card contains ~27 GiB of factory-preloaded data on `NO NAME`, yielding a ~28–33 GiB `zstd`-compressed image.

Before running, confirm the OEM card's current `/dev/diskN` identifier via `diskutil list` (verify it matches the 7-partition `NO NAME` + `Volumn` layout above) and ensure at least ~35–40 GiB of free disk space at the destination:

```zsh
mkdir -p ~/Backups/rg35xx-pro && \
diskutil unmountDisk /dev/diskN && \
sudo dd if=/dev/rdiskN bs=4m status=progress | zstd -T0 -3 -o ~/Backups/rg35xx-pro/rg35xx-pro-oem-tf1-2026-12-11.img.zst && \
zstd -t ~/Backups/rg35xx-pro/rg35xx-pro-oem-tf1-2026-12-11.img.zst && \
shasum -a 256 ~/Backups/rg35xx-pro/rg35xx-pro-oem-tf1-2026-12-11.img.zst > ~/Backups/rg35xx-pro/rg35xx-pro-oem-tf1-2026-12-11.img.zst.sha256 && \
diskutil eject /dev/diskN
```

- **Why `unmountDisk` first:** Stops macOS Spotlight / `.fseventsd` from writing metadata to the FAT/exFAT partitions while reading raw sectors.
- **Why `if=/dev/rdiskN` only:** Uses the raw character device for faster sequential reads and never specifies an `of=` block device, keeping the operation 100% read-only.
- **Verification:** `zstd -t` validates every compressed frame's checksum; `shasum -a 256` records an offline integrity hash.

