# ASUS BIOS Update Tool

Automated BIOS download and USB preparation script for the **ASUS ROG Crosshair X870E Hero** motherboard on Linux.

Built to fix the `RDSEED32 is broken. Disabling the corresponding CPUID bit.` error that appears at boot on AMD Zen 5 CPUs (Ryzen 9000 series), but useful for any BIOS update on this board.

## The RDSEED32 Bug

AMD Zen 5 processors (Ryzen 9800X3D, 9900X, 9950X, etc.) have a hardware bug where the `RDSEED` instruction can return incorrect 32-bit random values. The Linux kernel detects this and disables the instruction at boot, printing:

```
RDSEED32 is broken. Disabling the corresponding CPUID bit.
```

This is a **kernel workaround** — it's not causing real problems, but a BIOS update with newer AMD AGESA microcode fixes the underlying hardware bug so the message goes away and `RDSEED` works correctly again.

## Available BIOS Versions

Sourced from the [ASUS ROG Crosshair X870E Hero support page](https://rog.asus.com/motherboards/rog-crosshair/rog-crosshair-x870e-hero/helpdesk_bios/).

| Version | Type | Release Date | AGESA | Key Changes |
|---------|------|-------------|-------|-------------|
| **2102** | Beta | 2026-02-25 | ComboAM5 PI 1.3.0.0a | Latest AGESA with RDSEED fix, BitLocker recovery fix, Ryzen 9000 stability improvements, DDR5 high-frequency training margin |
| **1805** | Stable | 2025-11-27 | ComboAM5 PI 1.2.7.0 | Improved CPU/device compatibility, cannot rollback to older versions |
| **1605** | Stable | 2025-07-22 | ComboAM5 PI 1.3.0.0a | DDR5 training stability, Ryzen 9000 boot failure fix, BitLocker recovery fix |

**Recommended:** Version **2102** has the latest AGESA microcode (1.3.0.0a) which includes the AMD RDSEED fix. It's marked as beta but has been widely tested.

### BIOS Version History Summary

| Version | Date | AGESA | Notes |
|---------|------|-------|-------|
| 2102 | 2026-02-25 | 1.3.0.0a | Beta — latest, RDSEED fix, stability |
| 2101 | 2026-02-11 | 1.3.0.0a | Beta — initial 1.3.0.0a release |
| 1901 | 2026-01-xx | 1.2.8.0 | Beta — intermediate AGESA update |
| 1805 | 2025-11-27 | 1.2.7.0 | Stable — compatibility improvements |
| 1715 | 2025-09-xx | 1.2.6.x | Stable — various fixes |
| 1605 | 2025-07-22 | 1.3.0.0a | Stable — DDR5 training, boot fixes |
| 1001 | 2025-01-10 | 1.2.0.x | Launch BIOS |

## Hardware

| Component | Detail |
|-----------|--------|
| Motherboard | ASUS ROG Crosshair X870E Hero |
| Chipset | AMD X870E |
| Socket | AM5 |
| BIOS Chip | 32MB SPI Flash |
| Flash Method | EZ Flash 3 (from BIOS) or USB BIOS Flashback (no boot needed) |
| Flashback CAP Name | `A5558.CAP` |
| Flashback USB Port | Rear I/O — marked with "BIOS" label (see manual) |

## Install

```bash
git clone https://github.com/rompasaurus/asus-bios-update.git
cd asus-bios-update
./update-bios.sh
```

Or specify a version directly:

```bash
./update-bios.sh 1805    # stable release
./update-bios.sh 2102    # latest beta (default)
```

## What the Script Does

### Preflight

- Reads board identity from `/sys/class/dmi/id/board_name` and warns if it doesn't match the ROG Crosshair X870E Hero
- Shows current BIOS version, board vendor, and AMD microcode revision
- Scans `journalctl -b -k` for the `RDSEED32 is broken` kernel message so you can confirm the bug is present before updating

### Version Selection

- Displays a table of available BIOS versions with type (Stable/Beta), release date, and AGESA version
- Prompts you to pick a version (defaults to 2102, the latest)
- Can also be passed as a CLI argument: `./update-bios.sh 1805`
- Compares your current BIOS against the selected version and warns if you're already up to date

### Step 1 — Download BIOS

- Fetches a signed download token from the ASUS CDN API (`cdnta.asus.com`)
- Downloads the BIOS ZIP file (~35MB) from ASUS servers using the signed URL
- Caches the download in `/tmp/asus-bios-update/` so re-runs don't re-download
- Falls back to manual download instructions if the CDN is unavailable

### Step 2 — Extract CAP File

- Extracts the `.CAP` firmware image from the ZIP using `unzip` or `bsdtar`
- Searches recursively in case the CAP is nested inside subdirectories
- Shows the filename and size for confirmation

### Step 3 — Prepare Files

- Creates two copies of the CAP file in `/tmp/asus-bios-update/usb-ready/`:
  - **Original name** (e.g., `ROG-CROSSHAIR-X870E-HERO-ASUS-2102.CAP`) — for EZ Flash from the BIOS menu
  - **`A5558.CAP`** — the required filename for USB BIOS Flashback on this board

### Step 4 — USB Drive Setup

- Lists connected USB drives via `lsblk`
- Prompts you to select a drive or skip (for manual copy)
- Safety checks: verifies the device is actually USB transport, warns if not
- Checks filesystem type — BIOS Flashback requires FAT32
- Optionally formats the USB partition as FAT32 (with explicit confirmation, warns about data loss)
- Copies both CAP files to the USB, runs `sync`, and safely unmounts
- Prints step-by-step flashing instructions for both EZ Flash and Flashback methods

## Flashing the BIOS

### Option A — EZ Flash (recommended)

1. Insert the USB drive
2. Reboot and press **DEL** at POST to enter BIOS
3. Go to **Tool > ASUS EZ Flash 3 Utility**
4. Select the `.CAP` file from the USB drive
5. Follow the prompts — **do not power off during flash**
6. After reboot, enter BIOS and **load optimized defaults**

### Option B — USB BIOS Flashback (no boot required)

1. **Power off** the PC completely (not sleep/hibernate)
2. Insert USB drive with `A5558.CAP` into the **BIOS Flashback USB port** (labeled on rear I/O, check your manual)
3. **Hold the BIOS Flashback button** on the rear I/O for 3 seconds
4. The LED will flash — wait until it stops (~3-5 minutes)
5. Power on normally
6. Enter BIOS and **load optimized defaults**

### After Flashing

- Load optimized BIOS defaults
- Re-enable your XMP/EXPO memory profile
- Re-apply any custom fan curves, boot order, or overclocking settings
- Boot into Linux — the RDSEED32 message should be gone

## Verification

After updating and rebooting into Linux:

```bash
# Confirm new BIOS version
cat /sys/class/dmi/id/bios_version

# Check RDSEED32 message is gone
journalctl -b -k | grep RDSEED

# Check microcode version (should be newer)
cat /sys/devices/system/cpu/cpu0/microcode/version
```

## Sources

- [ASUS ROG Crosshair X870E Hero — BIOS Downloads](https://rog.asus.com/motherboards/rog-crosshair/rog-crosshair-x870e-hero/helpdesk_bios/)
- [ASUS ROG Forum — BIOS 1805 Release Thread](https://rog-forum.asus.com/t5/amd-800-series/rog-crosshair-x870e-hero-bios-version-1805-released/td-p/1127506)
- [Fedora Discussion — RDSEED32 Failure on AMD Processors](https://discussion.fedoraproject.org/t/rdseed32-is-broken-disabling-the-corresponding-cpuid-bit-rdseed-failure-on-amd-processors/173204)
- [Arch Linux Forums — RDSEED32 Discussion](https://bbs.archlinux.org/viewtopic.php?id=310214)
- [WCCFTech — ASUS AGESA 1.3.0.0a BIOS](https://wccftech.com/asus-releases-latest-bios-for-am5-motherboards-featuring-agesa-1-3-0-0a-firmware/)

## License

MIT
