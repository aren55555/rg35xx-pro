# macOS Hardware & MicroSD Card Workflow

Practical notes and verified findings from connecting the RG35XX Pro hardware and microSD cards to macOS.

## Connecting to macOS

- **Direct USB-C to the RG35XX Pro does NOT expose storage:** Verified on macOS via `diskutil list` and `system_profiler SPUSBHostDataType`. On stock firmware, plugging the RG35XX Pro directly into a Mac over USB-C enumerates nothing (no mass storage, no ADB, no USB serial/Ethernet).
- **Verified microSD card reader:** **SanDisk MobileMate Micro** (USB 2.0) connected through a USB-C-to-USB-A adapter.
  - Enumerates on macOS as `MobileMate Micro` (`BusProtocol: USB`, `MediaName: STORAGE DEVICE`).
  - Verified working with 64GB microSDXC cards (`62.5 GB` full capacity detected cleanly).
  - Read speed is USB 2.0 (~20–35 MB/s), so full 64GB raw imaging takes ~30–40 minutes; flashing a smaller compressed muOS image takes a couple of minutes.
- **Power / charging reminder:** Charge the handheld with a standard **5V / 1.5A–2A USB-A to USB-C** adapter and cable—avoid high-wattage USB-C PD laptop chargers.

## Distinguishing Stock OEM Cards vs. Spare Kingston Cards

| Card | Purpose | Partition Layout on macOS | Touch / Flash? |
| --- | --- | --- | --- |
| **Stock OEM 64GB TF1** (×2, came preinstalled in Teal & Black units) | Untouched factory fallback | **7 GPT `Microsoft Basic Data` partitions** (`62.5 GB` total): `NO NAME` (47.2 GB), **`Volumn`** (33.6 MB), plus 5 unnamed OS partitions (`16.8 MB`, `67.1 MB`, `7.5 GB`, `4.3 GB`, `2.7 GB`). See [OEM Card Snapshot](./oem-card-snapshot/README.md). | **NEVER write or flash.** Label and store safely. |
| **Kingston 64GB Canvas Select Plus** (×2, `SDCS2/64GB`) | Dev card (#1, Black unit) & gift card (#2, Teal unit) | Brand-new factory layout: **single ~64 GB exFAT partition**. After flashing muOS: muOS boot + Linux rootfs + user exFAT partitions. | **Yes** — only cards ever flashed by `gaymboiii-tool`. |

## Disk Safety Rules Enforced in `gaymboiii-tool`

Observed on this Mac (`diskutil list`), several non-SD disks are present simultaneously:
- Internal Apple SSD (`disk0`) + synthesized APFS containers (`disk1`, `disk2`, `disk3`)
- Mounted iOS Simulator disk images (`disk4`, `disk8`, `disk10`, `disk12`, `disk14`, ~18–19 GB each) and their synthesized APFS containers (`disk5`, `disk9`, `disk11`, `disk13`, `disk15`)

Accordingly, `internal/disk` enforces **all** of the following checks before allowing any disk to be selected as a flash target:
1. `Internal == false` (rejects internal SSDs)
2. `WholeDisk == true` and `VirtualOrPhysical == "Physical"` (rejects synthesized APFS containers and `.dmg`/Simulator disk images)
3. `RemovableMediaOrExternalDevice == true` and `Ejectable == true`
4. No `APFS` partitions or macOS system mount points (`/`, `/System/Volumes/*`)
5. Disk size `<= safety.max_disk_size_gb` (128 GB cap in `config/device.toml` — blocks external backup SSDs)
6. **Stock OEM card guard:** Refuses disks matching the Anbernic stock TF1 signature (multi-partition layout containing a `Volumn` partition or the stock `A0085546-4166-744A-A353-FCA9272B8E4*` partition UUID sequence) unless explicitly bypassed—which `just flash` never enables.
7. **Default `--dry-run`:** Writing requires explicit `--confirm=diskN` plus verified SHA-256 of the base OS image.
