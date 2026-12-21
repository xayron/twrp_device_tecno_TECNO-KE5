---
layout: default
title: TECNO KE5 (KE5-GL) — TWRP 11 & LineageOS 20 GSI Guide
---

# TECNO KE5 (KE5-GL) — Complete Backup, Treble GSI Preparation & Reproduction Guide

> **AI Disclaimer:** Everything documented in this repository and guide—including partition backups, TWRP 11 device tree configuration and kernel/USB bring-up fixes, LineageOS 20 GSI flashing, the Wi-Fi WPA3-SAE RRO overlay, minimal GApps packaging, Magisk root steps, and this documentation—was planned, executed, debugged, and written by an AI assistant. Review commands and verify device-specific details before running them on your own hardware.

**Date:** 2026-12-20  
**Device Serial:** `<DEVICE_SERIAL>`  
**Workspace:** `$WORK_DIR`

---

## 1. Host Environment & Verified Tooling

| Component | Path / Version | Notes |
| :--- | :--- | :--- |
| **Host OS** | macOS (`Darwin 27.3.0 arm64`) | ~53 GiB free on `/System/Volumes/Data` at backup time |
| **ADB** | `$ANDROID_SDK/platform-tools/adb` | Version `1.0.41` (`37.0.1-15733141`) |
| **Fastboot** | `$ANDROID_SDK/platform-tools/fastboot` | Version `37.0.1-15733141` (`--disable-verity`, `--disable-verification`, `fastbootd` logical partition commands verified) |
| **mke2fs** | `$ANDROID_SDK/platform-tools/mke2fs` | `1.47.2` (used to build `product_empty_4m.img`) |
| **macFUSE** | `/Library/Filesystems/macfuse.fs` | Installed (note: `ext4fuse` / `fuse-ext2` are **not** currently installed if you wish to mount raw `.img` ext4 partitions on macOS) |
| **Compression / Python** | `/opt/homebrew/bin/xz`, `/opt/homebrew/bin/lz4`, `/usr/local/bin/python3` (`3.13.7`) | Used for decompressing `.img.xz` GSIs and inspecting headers |

### Quick Shell Environment Setup

Before running any commands manually in a terminal, export the SDK `platform-tools` path so `adb` and `fastboot` resolve to the verified v37.0.1 binaries:

```zsh
export PATH="$ANDROID_SDK/platform-tools:$PATH"
export WORK_DIR="$WORK_DIR"
export BACKUP_DIR="$WORK_DIR/backups/2026-12-20_KE5-GL"
```

---

## 2. Verified Device Hardware & Software Baseline

All values below were captured directly from the live device and stored under `backups/2026-12-20_KE5-GL/device_info/`.

### 2.1 Identity & Build Props (`getprop.txt`)
- **Manufacturer / Brand / Model:** `TECNO MOBILE LIMITED` / `TECNO` / `TECNO KE5`
- **Product / Device / Board:** `KE5-GL` / `TECNO-KE5` / `TECNO-KE5` (`full_ke5_h6123go-user`)
- **Stock Display ID:** `KE5-H6123ABC-QGo-GL-220822V553`
- **Fingerprint:** `TECNO/KE5-GL/TECNO-KE5:10/QP1A.190711.020/ABC-GL-220822V553:user/release-keys`
- **Stock Android Version / Patch:** Android `10` (SDK `29`, `first_api_level=29`), Security Patch `2022-08-01`
- **SoC / Hardware:** MediaTek **MT6761** (`MT6761V/WE`, Helio A22, 4× ARM Cortex-A53 `0xd03`)
- **RAM:** `1,876,404 kB` (~2 GB), `ro.vendor.mtk_config_max_dram_size=0x80000000`, `ro.config.low_ram=true` (Android Go)

### 2.2 ABI, Kernel & Treble Architecture (`kernel_config.gz`, `cmdline.txt`)
- **Kernel:** `Linux 4.9.190+ #2 SMP PREEMPT Mon Aug 22 21:25:13 CST 2022 armv7l` (`CONFIG_ARM=y` — **32-bit kernel**)
- **Userspace ABI:** `armeabi-v7a,armeabi` (`ro.product.cpu.abilist64` is empty; `/system/bin/app_process -> app_process32`)
- **Binder IPC:** **64-bit Binder** (`# CONFIG_ANDROID_BINDER_IPC_32BIT is not set`)
- **Treble / VNDK:** `ro.treble.enabled=true`, `ro.vndk.version=29`, `ro.vndk.lite` unset (full VNDK 29), VINTF `target-level="4"`
- **Partition Scheme:** **A-only** (`ro.build.ab_update` unset), **Dynamic Partitions** (`ro.boot.dynamic_partitions=true`), `ro.build.system_root_image=false` (first-stage init ramdisk in `boot` mounts logical `system` at `/`)
- **Boot Image Header:** Version `2` (`page_size=2048`, `kernel_sz=8719167`, `dtb_sz=105687`, `dtb_addr=0x47880000`, `cmdline="bootopt=64S3,32S1,32S1 buildvariant=user"`)
- **AVB & Bootloader State:**
  - `ro.boot.flash.locked=0`
  - `ro.boot.vbmeta.device_state=unlocked`
  - `ro.boot.verifiedbootstate=orange`
  - `ro.boot.veritymode=enforcing`
  - `vbmeta`, `vbmeta_system`, `vbmeta_vendor`: AVB `1.0` (`avbtool 1.1.0`, `alg=1`, `rollback=0`, `flags=0`)
- **Encryption:** FBE (`ro.crypto.state=encrypted`, `ro.crypto.type=file`, `fileencryption=aes-256-xts` on `f2fs` `/data`)
- **Root State at Backup:** Magisk `30.7:MAGISKSU` (installed in `boot`; `acc` module present in `/data/adb/modules`)

### 2.3 Kernel Feature Compatibility (`kernel_config.gz`)
- **Enabled (good for Android 11–13 GSIs):**
  - `CONFIG_BPF=y`, `CONFIG_BPF_SYSCALL=y`, `CONFIG_CGROUP_BPF=y`, `CONFIG_NET_CLS_BPF=y`
  - `CONFIG_NETFILTER_XT_MATCH_OWNER=y`, `CONFIG_IP6_NF_MATCH_RPFILTER=y`
  - `CONFIG_PSI=y`, `CONFIG_MEMCG=y`, `CONFIG_MEMCG_SWAP=y`
  - `CONFIG_EXT4_FS=y`, `CONFIG_F2FS_FS=y`, `CONFIG_FUSE_FS=y`, `CONFIG_OVERLAY_FS=y`, `CONFIG_DM_VERITY=y`
- **Not enabled / Missing (important constraints):**
  - **No `CONFIG_EROFS_FS`:** GSI `system.img` **must** be an `ext4` filesystem image, **not** EROFS.
  - **`# CONFIG_USERFAULTFD is not set`:** Android 14+ ART userfaultfd GC is unsupported natively by this kernel.
  - **`# CONFIG_BPF_JIT is not set`**, **`# CONFIG_NET_ACT_BPF is not set`**, **`# CONFIG_IP_NF_MATCH_RPFILTER is not set`**
  - **`# CONFIG_DM_SNAPSHOT is not set`** (irrelevant for A-only flashing, only affects Virtual A/B)

### 2.4 Required GSI Target Variant
Because of the **32-bit userspace + 64-bit Binder + Android 10 dynamic-partition first-stage mount**:
- **Architecture:** **`a64`** (`arm32_binder64`) — **NOT** `arm64` and **NOT** legacy `arm` (binder32).
- **Layout:** **`b` / `ab` (System-as-Root)** — e.g. `a64_bvN` (Vanilla), `a64_bgN` (with GApps), or `a64_bvS` / `a64_bgS` (built-in su/PHH).
- **Filesystem:** **`ext4`** raw image (check with `file system.img` after decompressing `.xz`).
- **Recommended Android versions:** **Android 11, 12, or 13 (`a64`)**, preferably **Vanilla or Go/Lite** due to 2 GB RAM and `super` size limits.

---

## 3. Backup Inventory & Verification

All backups were streamed directly from the device via `adb exec-out` using root (`su`) and verified byte-for-byte with SHA-256 on both the device block (`/dev/block/by-name/*`) and macOS (`shasum -a 256`).

### 3.1 Directory Layout

```text
$WORK_DIR/
├── TECNO_KE5_TREBLE_GSI_GUIDE.md                  # This documentation
├── gsi_prep/
│   └── product_empty_4m.img                       # 4 MiB empty ext4 image for shrinking /product if needed
└── backups/2026-12-20_KE5-GL/
    ├── sha256_verify.txt                          # Complete device-vs-Mac SHA-256 verification log (all OK)
    ├── device_info/
    │   ├── cmdline.txt                            # /proc/cmdline
    │   ├── fstab.mt6761                           # /vendor/etc/fstab.mt6761
    │   ├── getprop.txt                            # Full getprop dump
    │   ├── kernel_config.gz                       # /proc/config.gz
    │   ├── lpdump.txt                             # Dynamic partition table dump
    │   ├── proc_partitions.txt                    # /proc/partitions
    │   ├── system_vintf_manifest.xml              # /system/etc/vintf/manifest.xml
    │   └── vendor_vintf_manifest.xml              # /vendor/etc/vintf/manifest.xml
    ├── magisk_stock_boot/
    │   ├── boot.img.gz                            # Original Magisk backup from /data/magisk_backup_c5d947cb...
    │   └── boot_stock.img                         # Decompressed stock boot.img (33,554,432 bytes)
    └── partitions/                                # 38 raw partition images (~4.1 GiB total)
        ├── boot.img                               # Current Magisk 30.7 patched boot (33,554,432 bytes)
        ├── recovery.img                           # Stock recovery w/ fastbootd (40,894,464 bytes)
        ├── dtbo.img                               # Device Tree Blob Overlay (8,388,608 bytes)
        ├── vbmeta.img                             # Verified Boot metadata (8,388,608 bytes)
        ├── vbmeta_system.img                      # System AVB metadata (8,388,608 bytes)
        ├── vbmeta_vendor.img                      # Vendor AVB metadata (9,437,184 bytes)
        ├── super.img                              # Full dynamic super partition (3,682,598,912 bytes)
        ├── nvram.img, nvdata.img, nvcfg.img       # Radio/IMEI/calibration partitions (CRITICAL - DO NOT LOSE)
        ├── persist.img, proinfo.img               # Persistent calibration/device info (CRITICAL)
        ├── protect1.img, protect2.img, seccfg.img # Protected/bootloader lock state
        ├── lk.img, lk2.img, logo.img              # Little Kernel bootloader & splash
        ├── md1img.img                             # Modem firmware (104,857,600 bytes)
        ├── preloader_a.img, preloader_b.img       # MediaTek Preloader (mmcblk0boot0/1)
        └── boot_para, frp, gz1, gz2, md_udc, metadata, otp, para, scp1, scp2, sec1, spmfw, sspm_1, sspm_2, tee1, tee2, tkv
```

### 3.2 Key SHA-256 Checksums (Excerpt from `sha256_verify.txt`)

- `magisk_stock_boot/boot_stock.img` (unpatched stock): `a3b4b1e135f3eb7ed5d522363088d23a3adadae0c3f2a5191fe83c19a6328c44`
- `partitions/boot.img` (Magisk 30.7 patched): `383117b62e9069a0326c1ddc6fe776b55377a4d899e6a409d21690ebd41bd8b6`
- `partitions/recovery.img`: `8f083f5bedcda5a6df79466e31ec4b24e2347c39e01eb7175d74bcc4b05600ff`
- `partitions/dtbo.img`: `a3726421e16016cbc83fd82272a6ede9200d5991095a08039bc2f9c34fe6cc9c`
- `partitions/vbmeta.img`: `9f182ac2280d28400313020fc2b297f55cf008394e6d4b0e175166e4107fd7a7`
- `partitions/vbmeta_system.img`: `efa08865cc0709e31d19fb93dac4d9cad9231091b091d5ec52932cc09a86f0e0`
- `partitions/vbmeta_vendor.img`: `fc52e68259aecfb1c86f0233e10b576b8ebad4ae4923bc2d968d66fdf3aedfe2`
- `partitions/super.img`: `ccda876b8a077b7db9571d9a48e93d8aa3475317dacc30267c98bf3cbf06ba53`
- `gsi_prep/product_empty_4m.img`: `a1047c5010294ebca0ec5cb44f958732e7eff9585dd4dfb6b687e55298c27701`

### 3.3 Exact Commands Used to Create & Verify the Backups

```zsh
# Non-super partitions (example loop)
for p in boot boot_para dtbo frp gz1 gz2 lk lk2 logo md1img md_udc metadata \
         nvcfg nvdata nvram otp para persist preloader_a preloader_b proinfo \
         protect1 protect2 recovery scp1 scp2 sec1 seccfg spmfw sspm_1 sspm_2 \
         tee1 tee2 tkv vbmeta vbmeta_system vbmeta_vendor; do
  adb exec-out "su -c 'cat /dev/block/by-name/$p'" > "$BACKUP_DIR/partitions/${p}.img"
  DEV_HASH=$(adb shell "su -c 'sha256sum /dev/block/by-name/$p'" | awk '{print $1}' | tr -d '\r')
  MAC_HASH=$(shasum -a 256 "$BACKUP_DIR/partitions/${p}.img" | awk '{print $1}')
  [ "$DEV_HASH" = "$MAC_HASH" ] || echo "MISMATCH on $p"
done

# Super partition (streamed with 4 MiB blocks)
adb exec-out "su -c 'dd if=/dev/block/by-name/super bs=4194304 2>/dev/null'" > "$BACKUP_DIR/partitions/super.img"
```

---

## 4. Dynamic Partitions (`super`) & `fastbootd` Verification

### 4.1 Tested `fastbootd` Connectivity (Verified Live)
Rebooting via `adb reboot fastboot` enters stock userspace `fastbootd` (`system/bin/fastbootd` + `android.hardware.fastboot@1.0-impl-mtk.so` inside `recovery.img`). Confirmed live over USB on macOS:

```text
is-userspace: yes
super-partition-name: super
max-download-size: 0x10000000          # 256 MiB per transfer chunk
is-logical:system: yes
partition-size:system:  0x55C4B000     # 1,438,953,472 bytes (~1.34 GiB)
partition-size:vendor:  0x12021000     #   302,125,056 bytes (~288.1 MiB)
partition-size:product: 0x500BE000     # 1,342,955,520 bytes (~1.25 GiB)
```

### 4.2 Space Budget Inside `super` (`lpdump.txt`)
- **`super` physical size:** `3,682,598,912` bytes (`~3.43 GiB`)
- **Group `main` maximum size:** `3,680,501,760` bytes (`~3.43 GiB`)
- **Current `vendor` size:** `302,125,056` bytes (`~288.1 MiB`)
- **Current `product` size:** `1,342,955,520` bytes (`~1.25 GiB`)
- **Available space for GSI `system`:**
  - **Option A (keep stock `product` intact):** `3,680,501,760 - 302,125,056 - 1,342,955,520` = **`2,035,421,184` bytes (~1.89 GiB)** max for `system`.
  - **Option B (shrink `product` with `product_empty_4m.img`):** `3,680,501,760 - 302,125,056 - 4,194,304` = **`3,374,182,400` bytes (~3.14 GiB)** max for `system`.

> [!WARNING]
> **Do NOT delete the `product` logical partition!**  
> Look at `backups/2026-12-20_KE5-GL/device_info/fstab.mt6761`:  
> `product /product ext4 ro wait,avb,logical,first_stage_mount,`  
> Because `first_stage_mount` is set **without `nofail`**, deleting `product` completely will cause first-stage `init` to fail mounting `/product` and bootloop before Android starts. Always either keep stock `product` (Option A) or resize/flash it with `gsi_prep/product_empty_4m.img` (Option B).

---

## 5. Step-by-Step Treble GSI Flashing Procedure

> [!CAUTION]
> 1. **This procedure wipes `/data` (all user apps, files, and Magisk modules).** Back up any personal files first.
> 2. **USB cable stability:** This device previously experienced USB disconnects. Use a reliable USB cable/port and do **not** bump the cable during flashing.
> 3. **No custom recovery is installed:** Keep `stock recovery` intact because it provides the `fastbootd` userspace environment required to resize/flash `super` logical partitions.

### Step 1: Prepare and Verify Your GSI Image on Mac

Download a **Treble GSI** matching:
- Architecture: **`a64`** (`arm32_binder64`)
- Type: **`bvN`** (Vanilla), **`bgN`** (GApps), or **`bvS`** / **`bgS`** (with built-in PHH `su`)
- Android target: **Android 11, 12, or 13** recommended

Decompress and verify it is `ext4` (not `erofs`) and fits your chosen `super` budget:

```zsh
# Example: decompress .img.xz
xz -dk your-gsi-a64_bvN.img.xz
GSI_IMG="your-gsi-a64_bvN.img"

# 1. Verify filesystem is ext4 (must NOT be EROFS!)
file "$GSI_IMG"

# 2. Check exact byte size
stat -f%z "$GSI_IMG"
# <= 2035421184 bytes -> Option A (keep product)
# <= 3374182400 bytes -> Option B (shrink product to 4 MiB)
```

### Step 2: Reboot into `fastbootd`

```zsh
adb devices -l
adb reboot fastboot
# Wait ~10-15 seconds for the fastbootd screen on the phone, then verify:
fastboot devices
fastboot getvar is-userspace   # Must return: is-userspace: yes
```

*(If `fastboot devices` shows nothing, wait a few seconds or replug USB while the phone is on the `fastbootd` screen.)*

### Step 3: Disable Android Verified Boot (`vbmeta`)

Flash your backed-up `vbmeta` and `vbmeta_system` with verity & verification disabled (so unsigned GSI `system` images can mount and boot):

```zsh
fastboot --disable-verity --disable-verification flash vbmeta "$BACKUP_DIR/partitions/vbmeta.img"
fastboot --disable-verity --disable-verification flash vbmeta_system "$BACKUP_DIR/partitions/vbmeta_system.img"
```

### Step 4: Flash `system` (and Optionally Shrink `product`)

**Option A — If `$GSI_IMG` is `<= 2,035,421,184` bytes (~1.89 GiB):**
```zsh
# Erase old system first so sparse/dynamic allocation is clean
fastboot erase system
# Resize system logical partition if needed or let fastboot flash resize it;
# explicitly deleting/recreating or resizing avoids fragmentation:
GSI_SIZE=$(stat -f%z "$GSI_IMG")
fastboot resize-logical-partition system "$GSI_SIZE"
fastboot flash system "$GSI_IMG"
```

**Option B — If `$GSI_IMG` is between `1.89 GiB` and `3.14 GiB` (`<= 3,374,182,400` bytes):**
```zsh
# Shrink product to 4 MiB placeholder (NEVER delete product!)
fastboot resize-logical-partition product 4194304
fastboot flash product "$WORK_DIR/gsi_prep/product_empty_4m.img"

# Flash larger GSI to system
GSI_SIZE=$(stat -f%z "$GSI_IMG")
fastboot erase system
fastboot resize-logical-partition system "$GSI_SIZE"
fastboot flash system "$GSI_IMG"
```

### Step 5: Choose Stock Boot vs. Magisk Rooted Boot

- **Recommended for first GSI boot (cleanest troubleshooting):** flash **unpatched stock boot** so Magisk hooks don't interfere with GSI init:
  ```zsh
  fastboot flash boot "$BACKUP_DIR/magisk_stock_boot/boot_stock.img"
  ```
- *(Once the GSI boots cleanly, you can re-patch `boot_stock.img` in the Magisk app or flash `partitions/boot.img` if compatible.)*

### Step 6: Wipe Userdata (`userdata` + `metadata`) & Reboot

Because stock `/data` is FBE-encrypted (`aes-256-xts`) and tied to stock Android 10 keys/packages, you **must** wipe userdata before booting the GSI:

```zsh
# Option 1: From fastbootd, enter stock recovery and select "Wipe data/factory reset"
fastboot reboot recovery
```
On the phone's recovery menu: **Wipe data/factory reset** -> **Factory data reset** -> **Reboot system now**.  
*(Alternatively, `fastboot -w` from bootloader/fastboot mode formats `userdata` + `cache`—verify `userdata` is formatted `f2fs` or `ext4` cleanly; stock recovery's "Wipe data/factory reset" is safest on MediaTek `f2fs` + `metadata` FBE devices.)*

---

## 6. Complete Rollback / Restore-to-Stock Procedure

If anything goes wrong or you want to return the phone to its exact pre-GSI stock Android 10 Go + Magisk 30.7 state:

### 6.1 Fastboot / `fastbootd` Restore (Preferred)

1. Boot into `fastbootd` (`adb reboot fastboot`, or from bootloader `fastboot reboot fastboot`, or hold **Vol Down / Vol Up** key combo for recovery -> **Enter fastboot**).
2. Restore stock `super` (restores `system`, `vendor`, `product` and their original partition table layout inside `super`):
   ```zsh
   # Note: flashing raw super.img is normally done in bootloader fastboot or via wipe-super/fastboot flash super
   fastboot reboot bootloader
   fastboot flash super "$BACKUP_DIR/partitions/super.img"
   ```
   *(If bootloader `fastboot` refuses to flash `super` or drops USB on a 3.4 GiB transfer, either extract `system.img`/`vendor.img`/`product.img` from `super.img` using `lpunpack` and flash them in `fastbootd`, or use `mtkclient` in BROM mode.)*
3. Restore `boot`, `recovery`, `dtbo`, and re-enable `vbmeta` (WITHOUT `--disable-verity`/`--disable-verification`):
   ```zsh
   fastboot flash boot "$BACKUP_DIR/partitions/boot.img"          # or magisk_stock_boot/boot_stock.img
   fastboot flash recovery "$BACKUP_DIR/partitions/recovery.img"
   fastboot flash dtbo "$BACKUP_DIR/partitions/dtbo.img"
   fastboot flash vbmeta "$BACKUP_DIR/partitions/vbmeta.img"
   fastboot flash vbmeta_system "$BACKUP_DIR/partitions/vbmeta_system.img"
   fastboot flash vbmeta_vendor "$BACKUP_DIR/partitions/vbmeta_vendor.img"
   ```
4. Boot to recovery (`fastboot reboot recovery`), select **Wipe data/factory reset**, and reboot.

### 6.2 Emergency Unbrick (`mtkclient` in BROM Mode)
If `boot`, `lk`, or `vbmeta` leaves the phone unable to reach `fastboot` or `fastbootd`:
- MediaTek MT6761 supports **BROM mode** (power off completely, hold **Vol+ & Vol-** while plugging in USB).
- Install [`mtkclient`](https://github.com/bkerler/mtkclient) on macOS (`libusb` + Python) and write back `partitions/boot.img`, `partitions/vbmeta.img`, `partitions/recovery.img`, `partitions/super.img` directly over BROM.
- **Never** overwrite `nvram`, `nvdata`, `proinfo`, or `persist` unless specifically recovering a wiped calibration partition from your verified backup.

---

## 7. Troubleshooting & Failure Analysis Reference

| Symptom | Most Likely Cause | How to Verify / Fix |
| :--- | :--- | :--- |
| **`fastboot flash system` fails with `Not enough space to resize partition`** | GSI is `> 1.89 GiB` and stock `product` (`1.25 GiB`) is still occupying `super` | Use **Option B** in Section 5 Step 4 (`product_empty_4m.img`) to free ~1.33 GiB without deleting `product` |
| **Immediate reboot / DM-Verity / Red State / Orange State hang** | `vbmeta` or `vbmeta_system` still has verity/verification enabled (`flags=0`) | Re-flash **both** `vbmeta` and `vbmeta_system` with `--disable-verity --disable-verification` |
| **Hang on TECNO logo before boot animation** | Wrong GSI arch (`arm64` instead of `a64`), EROFS GSI image (unsupported by kernel), or `product` partition was deleted | Verify `file "$GSI_IMG"` shows `ext4` (not `EROFS`), verify filename is `a64_*` (`arm32_binder64`), ensure `product` exists in `super` |
| **Bootloop on boot animation** | `/data` was not wiped (FBE key mismatch), or Magisk `boot.img` hook incompatible with GSI | Boot stock recovery -> **Wipe data/factory reset**; flash `boot_stock.img` instead of Magisk `boot.img` |
| **Android 14 GSI crashes / ART segfaults** | Kernel `4.9.190+` lacks `CONFIG_USERFAULTFD` and `CONFIG_BPF_JIT` | Drop down to **Android 11, 12, or 13 (`a64`)** GSI, or use a TrebleDroid-based GSI with 4.9 kernel compatibility flags |
| **No cellular / RIL / audio / brightness bugs after booting GSI** | MediaTek MT6761 Treble vendor HAL quirks | Enable PHH Treble Settings -> *MTK features* / *Force-disable A2DP offload* / *Set backlight scale* as needed; inspect `adb logcat -b all` |
| **USB disconnects mid-transfer** | Loose USB cable/port (observed earlier during initial ADB session) | Try a different USB-C/Micro-USB cable or Mac port; verify `adb` stability before running `fastboot flash` |

---

## 8. Downloaded & Verified GSI Image Ready to Flash

- **Source:** Andy Yan LineageOS 20 TD (`https://downloads.sourceforge.net/project/andyyan-gsi/lineage-20-td/lineage-20.0-20251021-UNOFFICIAL-a64_bvN.img.gz`)
- **Archive:** `gsi_images/lineage-20.0-20251021-UNOFFICIAL-a64_bvN.img.gz` (`769,291,722` bytes, MD5 `6cc4760da72a94ddae39cbceead5c75a`)
- **Extracted Image:** `gsi_images/lineage-20.0-20251021-UNOFFICIAL-a64_bvN.img`
  - **Size:** `1,649,119,232` bytes (~1.54 GiB) — fits under **Option A** (`<= 2,035,421,184` bytes), so `product` can remain untouched.
  - **Filesystem:** `ext4` (`extents`, `large files`, `huge files`)
  - **SHA-256:** `d4ed044bcbfbb8352fb1dd8d2ec583f3bccf7181a06b99479723f8517325c733`

### Exact Commands to Flash This Image (Option A + Stock Boot)

```zsh
export PATH="$ANDROID_SDK/platform-tools:$PATH"
export WORK_DIR="$WORK_DIR"
export BACKUP_DIR="$WORK_DIR/backups/2026-12-20_KE5-GL"
export GSI_IMG="$WORK_DIR/gsi_images/lineage-20.0-20251021-UNOFFICIAL-a64_bvN.img"

adb reboot fastboot
fastboot getvar is-userspace
fastboot --disable-verity --disable-verification flash vbmeta "$BACKUP_DIR/partitions/vbmeta.img"
fastboot --disable-verity --disable-verification flash vbmeta_system "$BACKUP_DIR/partitions/vbmeta_system.img"
fastboot erase system
fastboot resize-logical-partition system 1649119232
fastboot flash system "$GSI_IMG"
fastboot flash boot "$BACKUP_DIR/magisk_stock_boot/boot_stock.img"
fastboot reboot recovery
# In recovery: Wipe data/factory reset -> Reboot system now
```

### Verified Flash & First-Boot Result (2026-12-21)
- **Flashed in TWRP `fastbootd` (`is-userspace: yes`):** `vbmeta` + `vbmeta_system` (verity/verification disabled), `system` (`6/6` sparse chunks), and unpatched `boot_stock.img` — all `OKAY`.
- **Wiped in TWRP:** `Format Data` (`yes`) + `Cache` + `Metadata`.
- **Boot Result:** **Booted cleanly into LineageOS 20 (`lineage_a64_bvN-userdebug 13 TQ3A.230901.001`)**.
- **Wi-Fi Diagnosis (`logcat` + `dumpsys wifi`):**
  - Wi-Fi hardware (`wlan0`, `wmt_launcher`, `wificond`, `wpa_supplicant`) works and scans nearby APs normally.
  - Connecting to a **WPA2/WPA3 Mixed Mode** AP (`[WPA2-PSK-CCMP][RSN-PSK+PSK-SHA256+SAE-CCMP]`) failed with `CTRL-EVENT-ASSOC-REJECT status_code=31` (PMF policy violation) because Android 13's `/apex/com.android.wifi/priv-app/ServiceWifiResources@TQ3A.230901.001/ServiceWifiResources.apk` (`com.android.wifi.resources`, `WifiCustomization`) enables `bool/config_wifiSaeUpgradeEnabled = true` (`wpa3-sae^` auto-upgrade) while the stock Android 10 MT6761 Wi-Fi driver/HAL fails SAE PMF negotiation.

### Wi-Fi WPA3-SAE Auto-Upgrade Fix (Static RRO Overlay + `ext4` Scratch OverlayFS)
Because LineageOS 20 `system` (`dm-1`) uses ext4 `shared_blocks` and cannot be remounted `rw` directly, a static Runtime Resource Overlay (RRO) was built and installed via `/mnt/scratch` overlayfs:

1. **Built & Signed RRO (`gsi_prep/ke5-wifi-sae-fix-overlay.apk`, `8536` bytes):**
   - Source in `gsi_prep/wifi_overlay_src/` (`AndroidManifest.xml` targeting `com.android.wifi.resources` / `targetName="WifiCustomization"`, `android:isStatic="true"`, `android:priority="999"`).
   - `res/values/config.xml` overrides `config_wifiSaeUpgradeEnabled=false` and `config_wifiOweUpgradeEnabled=false`.
   - Compiled with Android SDK `build-tools/37.0.0/aapt2` (`compile` + `link` against `platforms/android-34/android.jar`), aligned with `zipalign`, and V3-signed with `apksigner` using a local keystore.
2. **Resolved `adb remount` `0 Avail` Blocker on `scratch` (`dm-3`):**
   - `/system/bin/remount system` + `adb remount` created logical partition `scratch` (`/dev/block/dm-3`, `387,338,240` bytes / `367M`) formatted as `f2fs`, which reported `367M Used / 0 Avail (100%)` due to F2FS reservation overhead on small volumes, causing `adb push` to fail with `No space left on device`.
   - Booted to TWRP (`adb reboot recovery`), reformatted `/dev/block/mapper/scratch` as `ext4` (`mke2fs -t ext4 -b 4096 -L scratch /dev/block/mapper/scratch`, yielding `342M` size / `341M` free), created the overlayfs tree (`overlay/system/{upper/product/overlay,work/work}` and `overlay/vendor/{upper,work/work}`), copied `ke5-wifi-sae-fix-overlay.apk` into `overlay/system/upper/product/overlay/` (`0644`, `0:0`), and restored SELinux labels (`u:object_r:overlayfs_file:s0` on `overlay`, `u:object_r:system_file:s0` on `overlay/system/upper`, `u:object_r:vendor_file:s0` on `overlay/vendor/upper`).
3. **Verified Fix After Reboot (`2026-12-21`):**
   - `mount`: `/dev/block/dm-3 on /mnt/scratch type ext4` (`341M Avail`), overlayfs mounted on `/system`, `/system/product/overlay/ke5-wifi-sae-fix-overlay.apk` present (`u:object_r:system_file:s0`).
   - `cmd overlay list`: `[x] com.tecno.ke5.wifi.overlay` active under `com.android.wifi.resources`.
   - `dumpsys wifi` / `cmd wifi status`: `removeAutoUpgradeSecurityParamsIfNecessary ... isAutoUpgradeEnabled: false`; connected to `"<WIFI_SSID>"` (`wpa2-psk`, `Security type: 2`, `IP: /<LAN_IP>`, `VALIDATED` internet, zero `ASSOC-REJECT status_code=31`, `ping -c 2 1.1.1.1` `0%` packet loss).

### Minimal GApps Installation (Trimmed `MindTheGapps-13.0.0-arm`)
- Full `MindTheGapps-13.0.0-arm-20231025_200806.zip` (`506 MB` uncompressed) exceeds the `341M` free space on `/mnt/scratch`, and NikGApps dropped 32-bit `arm` on Android 13.
- Extracted `system/*` into `gsi_prep/mindthegapps_core/` excluding `Velvet` (`230 MB`), `SpeechServicesByGoogle` (`47 MB`), `talkback` (`28 MB`), and `AndroidAutoStub` (`3.8 MB`), reducing it to **`187M`** (`27` files).
- In TWRP, mounted `/dev/block/mapper/scratch` (`ext4`), pushed `gsi_prep/mindthegapps_core/system/` into `/tmp/scratch/overlay/system/upper/` (`188M` used / `154M` free), set `0755`/`0644`, `0:0`, and `chcon -R u:object_r:system_file:s0`.
- **Verified after reboot:** `com.android.vending` (Play Store), `com.google.android.gms` (Play Services), `com.google.android.gsf`, `com.mtg.gmsoverlay`, `com.mtg.gmssettingsprovideroverlay`, and `[x] com.tecno.ke5.wifi.overlay` all active.

---

## 9. Custom TWRP 11 Build & Bring-Up Log for TECNO KE5 (KE5-GL)

- **Device Tree Repo:** `xayron/twrp_device_tecno_TECNO-KE5` (local copy at `twrp_device_tecno_TECNO-KE5/`)
- **Manifest:** `minimal-manifest-twrp/platform_manifest_twrp_aosp` branch `twrp-11`, lunch `twrp_ke5-eng`
- **Built Image Path:** `twrp_build/recovery.img` (`40,894,464` bytes, Boot Header v2 `0x40008000` / `0x51b00000` / `0x47880000`, `CY-KE5-H6123-A`, exact stock `4.9.190+` kernel, `dtb`, and `recovery_dtbo`)

### Build & Bring-Up Iteration Log (Why Each Fix Was Needed)

1. **GitHub Actions Runner Disk Space (`run 50638820454`):**
   - *Failure:* `System.IO.IOException: No space left on device` during `repo sync`.
   - *Fix (`977a555`):* Added `jlumbroso/free-disk-space@main` (purging tool cache, Android SDK, .NET, Haskell, large packages, Docker images, swap) and deleted `~/twrp/.repo` immediately after `repo sync`.
2. **AOSP Lunch Product Hyphen (`run 50640175175`):**
   - *Failure:* `twrp_TECNO-KE5-user: Invalid variant: KE5` — Android 11's `COMMON_LUNCH_CHOICES` parser splits on `-`.
   - *Fix (`dd47d23`):* Renamed product/device tree codename to hyphen-free `ke5` (`device/tecno/ke5`, `twrp_ke5-eng`), keeping `TARGET_BOOTLOADER_BOARD_NAME := TECNO-KE5` and `TARGET_OTA_ASSERT_DEVICE := TECNO-KE5,KE5-GL,ke5`.
3. **PowerVR GPU Kernel Panic (`run 50641815975`, `recovery.img` sha256 `c4c3b0fc...`):**
   - *Symptom:* `fastboot reboot recovery` panicked and rebooted back to Android.
   - *Root Cause (from `/sys/fs/pstore/console-ramoops` saved at `twrp_build/logs/console-ramoops-1.log`):* `twrp-11`'s `minuitwrp` unconditionally compiles `-DHAS_DRM` (`libminuitwrp_defaults.go`) and opens `/dev/dri/card0` (`pvr_drm_open`), causing `pvrsrvkm` to request `rgx.fw` via `firmware_class.path=/vendor/firmware`. Without `/vendor/firmware/rgx.fw` in the recovery ramdisk, `PVRSRVDeviceInitialise` hit `Kernel BUG()`. `NVT36xxx-ts` also requested `novatek_ts_fw.bin`.
   - *Fix (`6625ea3` + `8dbba84`, `run 50649855452`, sha256 `b231f43d...`):* Extracted `/vendor/firmware/{rgx.fw,novatek_ts_fw*.bin,ilitek_ts_fw.bin,gt1151_default_firmware2.img}` into `recovery/root/vendor/firmware/` and marked `.bin`/`.fw`/`.img` binary in `.gitattributes`.
   - *Result:* **TWRP UI booted cleanly and touch works!**
4. **USB ADB / MTP Enumeration in TWRP (`run 50657213258`):**
   - *Symptom:* TWRP UI + touch worked, but USB ADB/MTP did not enumerate.
   - *Root Cause:* `init.rc` writes `/config/usb_gadget/g1/UDC ${sys.usb.controller}`, which was unset in TWRP (stock Android sets `sys.usb.controller=musb-hdrc`), and `twrp-11` `init.recovery.usb.rc` lacks `configfs=1` triggers for `ffs.mtp` / `mtp,adb`.
   - *Fix (`e1e6988`, `bc31c10c...`):* Set `setprop sys.usb.controller "musb-hdrc"`, mounted `functionfs mtp /dev/usb-ffs/mtp`, and added `configfs=1` `mtp` + `mtp,adb` triggers in `recovery/root/init.recovery.mt6761.rc`.
5. **MediaTek `musb_hdrc` `not attached` State (`run 50657213258` -> fixed in `run 50665231313`):**
   - *Symptom:* `sys.usb.state=adb`, `adbd` running, and `UDC=musb-hdrc`, yet `/sys/class/udc/musb-hdrc/state` stayed `not attached`.
   - *Root Cause (verified in stock `init.mt6761.usb.rc` from `super.img`):* MediaTek's `musb_hdrc` driver blocks USB gadget attachment until `/sys/module/musb_hdrc/parameters/kernel_init_done` is written `1`.
   - *Fix (`df7c382`, `run 50665231313`, `twrp_build/recovery.img` sha256 `3f37a618637caf8598d17fc2d9ee3702065e6ce4ba2ba86c021baba616ba42bd`):* Added `write /sys/module/musb_hdrc/parameters/kernel_init_done 1` (`on early-init`) + `bcdDevice`/`bcdUSB`/`MaxPower` in `init.recovery.mt6761.rc`, and aligned `/mnt/vendor/*` paths in `recovery/root/system/etc/twrp.flags`.
   - *Verified Result:* Both **TWRP ADB** (`<DEVICE_SERIAL> recovery`, `state=configured`, `TWRP 3.7.0_11-0`, `fbdev 720x1600`, `/dev/block/mapper/{system,vendor,product}`, `/mnt/vendor/*` clean) and **TWRP `fastbootd`** (`is-userspace: yes`, `super-partition-name: super`, `partition-size:system: 0x55C4B000`) work cleanly.
   - *Operational Quirk:* After a warm reboot from bootloader/TWRP into TWRP or TWRP `fastbootd` with the cable already plugged in, `musb_hdrc` may not fire `mt_usb_connect` automatically — **unplug and replug the USB cable once** after entering TWRP or `fastbootd` to bring up ADB/Fastboot.

### Flashing & Testing TWRP Safely

1. Reboot to bootloader (`adb reboot bootloader`) or `fastbootd` (`adb reboot fastboot` -> **Reboot to bootloader**).
2. Disable AVB on `vbmeta` first (so `lk` accepts the custom-signed `recovery.img` without an AVB mismatch):
   ```zsh
   fastboot --disable-verity --disable-verification flash vbmeta "$BACKUP_DIR/partitions/vbmeta.img"
   fastboot flash recovery "$WORK_DIR/twrp_build/recovery.img"
   fastboot reboot recovery
   ```
3. Verify TWRP boots, touch works, ADB works, and `Reboot -> Fastboot` enters TWRP's `fastbootd`.
   - *(Note: Because `/data` uses Android 10 FBE + Microtrust TEE, `/data` may show encrypted/unreadable in TWRP, which is expected; use **Wipe -> Format Data** or MicroSD / USB-OTG / ADB sideload.)*
4. **If TWRP has a display/touch issue**, hold Power (or reboot to bootloader `Vol Down + USB` / `adb reboot bootloader` if ADB works) and restore stock recovery:
   ```zsh
   fastboot flash recovery "$BACKUP_DIR/partitions/recovery.img"
   ```

---

## 10. Root (Magisk) & FBE Encryption Notes

### Installing Magisk on LineageOS 20 GSI
- **Direct Install fails** inside Android (`/dev/block/by-name/boot` is read-only / block-protected).
- **Working Method (Patch Stock Boot + Flash via `fastbootd`):**
  1. Install the Magisk APK on LineageOS 20.
  2. Push the unpatched `boot_stock.img` (`backups/2026-12-20_KE5-GL/magisk_stock_boot/boot_stock.img`, `sha256: a3b4b1e1...`) to `/sdcard/Download/`.
  3. In the Magisk app: **Install** → **Select and Patch a File** → choose `Download/boot_stock.img`.
  4. Pull `magisk_patched-*.img` (`32M`) to the host and flash in TWRP `fastbootd`:
     ```zsh
     adb reboot fastboot
     # Unplug & replug USB cable once if fastbootd does not enumerate
     fastboot flash boot magisk_patched-31100_7WTHH.img
     fastboot reboot
     ```
  5. Verified `Sending 'boot' (32768 KB) OKAY`, `Writing 'boot' OKAY`, and rebooted into LineageOS.

### FBE Encryption in TWRP 11
- LineageOS 20 (Android 13) uses File-Based Encryption (FBE) on `/data` (`/dev/block/mmcblk0p39`), which TWRP 11 cannot decrypt—so `/sdcard` folder names appear as encrypted gibberish in TWRP.
- Patching `fstab.mt6761` (`fileencryption=aes-256-xts`) only via `/mnt/scratch/overlay/vendor/upper/etc/fstab.mt6761` + `twrp format data` still left `ro.crypto.state=encrypted` on boot (to disable FBE completely, `vendor/etc/fstab.mt6761` would need to be edited directly on the `vendor` partition via `e2fsck -E unshare_blocks` + `resize2fs` rather than `overlayfs`).
- Since `/tmp/` (`adb push ... /tmp/`), `adb sideload`, and `fastbootd` all work without `/data` decryption, keeping FBE enabled works cleanly.
