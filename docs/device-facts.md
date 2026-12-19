# RG35XX Pro Device & muOS Environment Facts

Captured during **Stage 1** from the official **MustardOS (muOS) 2606.0 Andromeda (`db2a3bd0`)** image (`MustardOS_RG35XX-PRO_2606.0_ANDROMEDA-db2a3bd0.img.gz`) for **Anbernic RG35XX Pro** (`rg35xx-pro`).

## 1. OS, Kernel & Userspace ABI
- **Base OS:** MustardOS (muOS) `2606.0 Andromeda` (`db2a3bd0`; `/etc/os-release` still identifies base rootfs as `muOS 2410 Banana`)
- **Architecture:** 64-bit `aarch64` (`linux/arm64`), 4× Cortex-A53 cores (`288 MHz`–`1800 MHz`, default governor `schedutil`; Mali-G31 MP2 GPU up to `816 MHz`)
- **Linux kernel:** `4.9.170` (`/lib/modules/4.9.170/`)
- **Init / shell:** BusyBox (`/init -> bin/busybox`, POSIX `/bin/sh`)
- **glibc:** Supports up to `GLIBC_2.44` (`/lib/libc.so.6`, `/lib64 -> lib`)
  - Any `CGO_ENABLED=0` `GOOS=linux GOARCH=arm64` Go binary (using `purego` `dlopen` of `libSDL2-2.0.so.0`) or any `linux/arm64` CGo binary linked against older glibc (e.g. Debian/Ubuntu `arm64`) is ABI-compatible.

## 2. Partition Layout (TF1 / `mmcblk0`)

| Partition | Linux Device | GPT Partlabel | Filesystem | Mount Point | Size (Pre-Install) | Purpose |
| --- | --- | --- | --- | --- | --- | --- |
| `s1` | `/dev/mmcblk0p1` | `spare` | `exfat` | — | `8 MB` | Spare / Allwinner H700 boot slot |
| `s2` | `/dev/mmcblk0p2` | `boot-resource` (`BOOT`) | `vfat` | `/mnt/boot` | `32 MB` | Boot splash (`bootlogo.bmp`, `921,738` B = 640×480 24-bit BMP) |
| `s3` | `/dev/mmcblk0p3` | `env` | raw | — | `16 MB` | U-Boot environment |
| `s4` | `/dev/mmcblk0p4` | `boot` | raw | — | `64 MB` | Linux kernel & DTB |
| `s5` | `/dev/mmcblk0p5` | `rootfs` (`ROOTFS`) | `ext4` | `/` | `8 GB` | muOS Linux rootfs + `/opt/muos/` |
| `s6` | `/dev/mmcblk0p6` | `roms` (`MustardOS`) | `exfat` | `/mnt/mmc` | `4 MB` -> expanded to ~`53.8 GB` on first-boot Install | User partition (`MUOS/`, `ROMS/`, `MUOS/application/`, `MUOS/init/`, `MUOS/log/`) |

- **Storage mount options (verified live):** `/dev/mmcblk0p6` mounted on `/mnt/mmc` and bind-mounted to `/run/muos/storage/{application,init,save,bios,music,theme,...}` as `exfat (rw,noatime,fmask=0022,dmask=0022,iocharset=utf8)` — all files on exFAT carry `0755` (`+x` executable).
- **Stage 2 live hardware smoke verification (`2026-12-18`):**
  - `ldd /tmp/rg-runtime`: resolves `libSDL2-2.0.so.0 => /usr/lib/libSDL2-2.0.so.0`, `libc.so.6 => /lib/libc.so.6`, `libm.so.6 => /lib/libm.so.6`.
  - Measured on Black RG35XX Pro: `frames=1906 elapsed=30.952s avg_fps=61.6 audio_ready=true audio_samples=1366365 controllers=1 EXIT=0`.
  - Observed live Bluetooth daemons in `/run/muos`: `bluetoothd.pid`, `bt_monitor.pid`, `hciattach.pid` (confirming Stage 5 offline lockdown targets).

## 3. Display, GPU & SDL2
- **Internal display:** `640×480` @ `59.935 Hz` (`/dev/fb0`, `rotate=0`, `zoom=1.0`, brightness `0..255`)
- **External Mini-HDMI:** `1280×720`, hotplug state at `/sys/class/extcon/hdmi/cable.0/state`
- **SDL2 libraries (64-bit `/usr/lib/`):**
  - `/usr/lib/libSDL2-2.0.so.0.2800.5` (**SDL 2.28.5**), symlinked as `libSDL2.so` and `libSDL2-2.0.so.0`
  - Also bundled: `libSDL2_image` (2.8.2), `libSDL2_mixer` (2.6.3), `libSDL2_ttf` (2.22.0), `libSDL2_gfx` (1.0.2), `libSDL2_net` (2.2.0)
- **Compiled SDL2 backends:** `mali` video driver (`mali_kbase.ko`), `alsa` audio driver (routed through PipeWire `S80pipewire.sh`)
- **SDL config vars (`/opt/muos/device/config/sdl/`):** `name=muOS-Keys`, `blitter_disabled=1`, `rotation=0`, `scaler=0`

## 4. Audio & Power / Battery
- **Audio stack:** PipeWire (`/opt/muos/script/init/S80pipewire.sh`) over ALSA:
  - Internal speaker (Mono): `alsa:pcm:0:hw:0:playback` (`alsa_output._sys_devices_platform_soc_soc_03000000_codec_mach_sound_card0.stereo-fallback`)
  - External HDMI audio: `alsa:pcm:2:hw:2:playback` (`alsa_output._sys_devices_platform_soc_soc_03000000_ahub1_mach_sound_card2.stereo-fallback`)
- **PMIC / Battery (`axp2202`):**
  - Capacity: `/sys/class/power_supply/axp2202-battery/capacity` (`3200 mAh`, `3400–4000 mV`)
  - Charger online: `/sys/class/power_supply/axp2202-usb/online`
  - Rumble motor: `/sys/class/power_supply/axp2202-battery/moto`
  - LEDs: `/sys/class/power_supply/axp2202-battery/work_led` & `lowpwr_led`

## 5. Gamepad & Input (`muOS-Keys`)
- **SDL GameController mapping (`/opt/muos/device/config/board/sdl_map`):**
  ```text
  060000006d750000080700006f730000,muOS-Keys,a:b2,b:b3,x:b4,y:b5,leftshoulder:b6,rightshoulder:b7,lefttrigger:b8,righttrigger:b9,guide:b12,start:b11,back:b10,dpup:h0.1,dpleft:h0.8,dpright:h0.2,dpdown:h0.4,volumedown:b0,volumeup:b1,leftx:a0,lefty:a1,rightx:a2,righty:a3,leftstick:b13,rightstick:b14,platform:Linux,
  ```
- **Controller DB path:** `/usr/lib/gamecontrollerdb.txt` (symlinked at boot by `/opt/muos/script/mux/sdl_map.sh`), exported via `SDL_GAMECONTROLLERCONFIG_FILE` by `SETUP_SDL_ENVIRONMENT`.
- **Dual analog sticks:** `board/stick=2` (`leftx:a0`, `lefty:a1`, `rightx:a2`, `righty:a3`, `leftstick:b13`, `rightstick:b14`).

## 6. Radios & Offline Lockdown Targets (Stage 5)
- **Wi-Fi:**
  - Interface: `wlan0` (`nl80211`)
  - Kernel module: `/lib/modules/4.9.170/kernel/drivers/net/wireless/rtl8821cs/8821cs.ko` (`network/name=8821cs`)
  - Managed by: `/opt/muos/script/init/async/S02network.sh` (`stop` / `unload`)
  - Config toggles: `device/config/board/network` (`1` -> `0`), `config/settings/network/boot`
- **Bluetooth:**
  - Kernel module: `/lib/modules/4.9.170/kernel/drivers/bluetooth/rtl_btlpm.ko` + `rtk_hciattach` (`/dev/ttyS1`) + `bluetoothd`
  - Managed by: `/opt/muos/script/init/S75bluetooth.sh` (`stop` kills `bluetoothd` + `rtk_hciattach`, runs `rfkill block bluetooth`, unloads `rtl_btlpm`)
  - Config toggle: `device/config/board/bluetooth` (`1` -> `0`)
- **Kiosk lockdown:** `/opt/muos/kiosk/enable` plus granular flags under `/opt/muos/kiosk/config/{network,bluetooth,webserv,net_proxy,netadv,connect,access}` and `/opt/muos/kiosk/launch/*`.

## 7. App Launch & Direct-Boot Hooks
- **Boot sequence:** `/opt/muos/script/init/S99muos.sh` -> starts hotkey daemon + `/opt/muos/script/mux/frontend.sh` + async init (`/opt/muos/script/init/async/S00..S09`).
- **User init hook:** `/opt/muos/script/system/user_init.sh` executes every `*.sh` in `/mnt/mmc/MUOS/init/` (logging to `/mnt/mmc/MUOS/log/user_init.log`).
- **Application runner (`frontend.sh`):**
  - Applications live in `/mnt/mmc/MUOS/application/<AppName>/mux_launch.sh` (executable, with `# HELP:`, `# ICON:`, `# GRID:` header comments).
  - When `$ACT_GO` contains `app` and `$APP_GO` contains the app directory path, `frontend.sh` calls `SETUP_APP` (sets CPU governor, `HOME`, `XDG_CONFIG_HOME`, `SDL_GAMECONTROLLERCONFIG_FILE`) and invokes `"$RUN_APP/mux_launch.sh" "$RUN_APP"`.
- **First-boot factory install:** On a fresh flash, `/opt/muos/config/boot/factory_reset` is `1`. `S99muos.sh` runs `/opt/muos/script/system/factory.sh` -> `/opt/muos/script/mux/install.sh` (the 2×3 tile installer UI). Selecting **Install** runs `/opt/muos/script/system/reset.sh`, expands `mmcblk0p6` (`MustardOS`) to fill the card, creates `/mnt/mmc/MUOS/` & `/mnt/mmc/ROMS/`, sets `factory_reset=0`, and reboots into the main menu.
  - *Bonus for Stage 6:* `factory.sh` also supports unattended `profile.conf` (`oem-install`) on `MustardOS` to skip the interactive installer automatically on fresh gift cards!
