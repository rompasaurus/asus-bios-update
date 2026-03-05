#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# ASUS ROG Crosshair X870E Hero — BIOS Update Prep Script
# =============================================================================
# Downloads the latest BIOS from ASUS CDN, extracts the CAP file, and
# prepares a USB drive for BIOS Flashback or EZ Flash update.
#
# Fixes: "RDSEED32 is broken. Disabling the corresponding CPUID bit."
#        (AMD Zen 5 hardware bug, fixed in newer AGESA microcode)
# =============================================================================

BOARD_NAME="ROG CROSSHAIR X870E HERO"
FLASHBACK_CAP="A5558.CAP"
WORK_DIR="/tmp/asus-bios-update"

# Available BIOS versions (newest first)
declare -A BIOS_DB
BIOS_DB[2102]="Beta|2026-02-25|AGESA ComboAM5 PI 1.3.0.0a"
BIOS_DB[1805]="Stable|2025-11-27|AGESA ComboAM5 PI 1.2.7.0"
BIOS_DB[1605]="Stable|2025-07-22|AGESA ComboAM5 PI 1.3.0.0a"

echo "=========================================================="
echo " ASUS BIOS Update Prep — ${BOARD_NAME}"
echo "=========================================================="

# --- Preflight: Verify board ---
CURRENT_BOARD=$(/usr/bin/cat /sys/class/dmi/id/board_name 2>/dev/null || echo "unknown")
CURRENT_BIOS=$(/usr/bin/cat /sys/class/dmi/id/bios_version 2>/dev/null || echo "unknown")
CURRENT_VENDOR=$(/usr/bin/cat /sys/class/dmi/id/board_vendor 2>/dev/null || echo "unknown")

echo ""
echo "Current system:"
echo "  Board:   ${CURRENT_BOARD}"
echo "  Vendor:  ${CURRENT_VENDOR}"
echo "  BIOS:    ${CURRENT_BIOS}"
echo "  Target:  ${BIOS_VERSION}"
echo ""

if [[ "$CURRENT_BOARD" != *"CROSSHAIR X870E HERO"* ]]; then
    echo "WARNING: This script is for the ROG CROSSHAIR X870E HERO."
    echo "         Your board is: ${CURRENT_BOARD}"
    echo ""
    read -rp "Continue anyway? (y/N): " CONFIRM
    if [[ "$CONFIRM" != [yY] ]]; then
        echo "Aborted."
        exit 1
    fi
fi

if [[ "$CURRENT_BIOS" == "$BIOS_VERSION" ]] || [[ "$CURRENT_BIOS" -ge "$BIOS_VERSION" ]] 2>/dev/null; then
    echo "Your BIOS (${CURRENT_BIOS}) is already at or newer than ${BIOS_VERSION}."
    read -rp "Continue anyway? (y/N): " CONFIRM
    if [[ "$CONFIRM" != [yY] ]]; then
        echo "Nothing to do."
        exit 0
    fi
fi

# --- Check for RDSEED bug ---
echo "Checking for RDSEED32 bug..."
if journalctl -b -k 2>/dev/null | /usr/bin/grep -q "RDSEED32 is broken"; then
    echo "  RDSEED32 bug DETECTED — this BIOS update should fix it."
else
    echo "  RDSEED32 bug not detected in current boot (may still benefit from update)."
fi

# --- Show AMD microcode status ---
UCODE=$(/usr/bin/cat /sys/devices/system/cpu/cpu0/microcode/version 2>/dev/null || echo "unknown")
echo "  Current microcode: ${UCODE}"
echo ""

# --- Select BIOS version ---
echo "Available BIOS versions:"
echo ""
echo "  Version  Type    Date        AGESA"
echo "  -------  ------  ----------  -------------------------"
for ver in 2102 1805 1605; do
    IFS='|' read -r type date agesa <<< "${BIOS_DB[$ver]}"
    marker=""
    if [[ "$ver" == "2102" ]]; then marker=" (latest)"; fi
    echo "  ${ver}     ${type}  ${date}  ${agesa}${marker}"
done
echo ""

# Allow version override via argument or prompt
if [ -n "${1:-}" ]; then
    BIOS_VERSION="$1"
else
    read -rp "Which version? [2102]: " BIOS_VERSION
    BIOS_VERSION="${BIOS_VERSION:-2102}"
fi

if [ -z "${BIOS_DB[$BIOS_VERSION]+x}" ]; then
    echo "ERROR: Unknown BIOS version: ${BIOS_VERSION}"
    echo "Available: ${!BIOS_DB[*]}"
    exit 1
fi

IFS='|' read -r BIOS_TYPE BIOS_DATE BIOS_AGESA <<< "${BIOS_DB[$BIOS_VERSION]}"
BIOS_FILENAME="ROG-CROSSHAIR-X870E-HERO-ASUS-${BIOS_VERSION}.ZIP"

echo ""
echo "Selected: BIOS ${BIOS_VERSION} (${BIOS_TYPE}, ${BIOS_DATE}, ${BIOS_AGESA})"
echo ""

# --- Step 1: Download BIOS ---
echo "[1/4] Downloading BIOS ${BIOS_VERSION}..."
mkdir -p "$WORK_DIR"

BIOS_ZIP="$WORK_DIR/${BIOS_FILENAME}"
if [ -f "$BIOS_ZIP" ]; then
    echo "  Already downloaded."
else
    # Get signed download URL from ASUS CDN token API
    echo "  Fetching download token from ASUS CDN..."
    TOKEN_URL="https://cdnta.asus.com/api/v1/TokenHQ?filePath=https:%2F%2Fdlcdnta.asus.com%2Fpub%2FASUS%2Fmb%2FBIOS%2F${BIOS_FILENAME}%3Fmodel%3DROG%2520CROSSHAIR%2520X870E%2520HERO&systemCode=rog"

    TOKEN_JSON=$(curl -sf "$TOKEN_URL" -X POST -H 'Origin: https://rog.asus.com') || {
        echo "ERROR: Failed to get ASUS CDN token."
        echo "Download manually from:"
        echo "  https://rog.asus.com/motherboards/rog-crosshair/rog-crosshair-x870e-hero/helpdesk_bios/"
        exit 1
    }

    # Parse token JSON
    EXPIRES="${TOKEN_JSON#*\"expires\":\"}"
    EXPIRES="${EXPIRES%%\"*}"
    SIGNATURE="${TOKEN_JSON#*\"signature\":\"}"
    SIGNATURE="${SIGNATURE%%\"*}"
    KEY_PAIR_ID="${TOKEN_JSON#*\"keyPairId\":\"}"
    KEY_PAIR_ID="${KEY_PAIR_ID%%\"*}"

    DOWNLOAD_URL="https://dlcdnta.asus.com/pub/ASUS/mb/BIOS/${BIOS_FILENAME}?model=ROG%20CROSSHAIR%20X870E%20HERO&Signature=${SIGNATURE}&Expires=${EXPIRES}&Key-Pair-Id=${KEY_PAIR_ID}"

    echo "  Downloading ${BIOS_FILENAME}..."
    curl -L -f -# -o "$BIOS_ZIP" "$DOWNLOAD_URL" || {
        echo "ERROR: Download failed."
        echo "Download manually from:"
        echo "  https://rog.asus.com/motherboards/rog-crosshair/rog-crosshair-x870e-hero/helpdesk_bios/"
        exit 1
    }
fi

# --- Step 2: Extract CAP file ---
echo ""
echo "[2/4] Extracting BIOS CAP file..."
cd "$WORK_DIR"
unzip -o "$BIOS_ZIP" -d "$WORK_DIR/extracted" 2>/dev/null || \
    bsdtar -xf "$BIOS_ZIP" -C "$WORK_DIR/extracted" 2>/dev/null || {
    echo "ERROR: Could not extract ZIP. Install unzip: sudo apt install unzip"
    exit 1
}

# Find the CAP file (may be nested)
CAP_FILE=$(find "$WORK_DIR/extracted" -iname "*.CAP" -type f | head -1)
if [ -z "$CAP_FILE" ]; then
    echo "ERROR: No .CAP file found in the BIOS ZIP."
    echo "Contents:"
    find "$WORK_DIR/extracted" -type f
    exit 1
fi

echo "  Found: $(basename "$CAP_FILE")"
echo "  Size:  $(du -h "$CAP_FILE" | cut -f1)"

# --- Step 3: Prepare for USB ---
echo ""
echo "[3/4] Preparing BIOS files..."

# Create output directory with both filenames
OUTPUT_DIR="$WORK_DIR/usb-ready"
mkdir -p "$OUTPUT_DIR"

# Copy as original name (for EZ Flash)
cp "$CAP_FILE" "$OUTPUT_DIR/"

# Copy as A5558.CAP (for USB BIOS Flashback)
cp "$CAP_FILE" "$OUTPUT_DIR/${FLASHBACK_CAP}"

echo "  Prepared two copies:"
echo "    $(basename "$CAP_FILE")  — for EZ Flash (from BIOS menu)"
echo "    ${FLASHBACK_CAP}                       — for USB BIOS Flashback (no boot needed)"

# --- Step 4: USB drive setup ---
echo ""
echo "[4/4] USB drive setup..."
echo ""

# List available USB drives
echo "Available USB drives:"
echo ""
lsblk -d -o NAME,SIZE,MODEL,TRAN 2>/dev/null | /usr/bin/grep -i usb || {
    echo "  No USB drives detected."
    echo ""
    echo "  Insert a USB drive (FAT32 formatted) and re-run, or copy manually:"
    echo "    cp $OUTPUT_DIR/${FLASHBACK_CAP} /path/to/usb/"
    echo ""
    echo "  BIOS files are ready at: $OUTPUT_DIR/"
    echo ""
    echo "=========================================================="
    echo " BIOS downloaded and extracted. Copy to USB to flash."
    echo "=========================================================="
    exit 0
}

echo ""
read -rp "Enter USB device to use (e.g., sda), or press Enter to skip: " USB_DEV

if [ -z "$USB_DEV" ]; then
    echo ""
    echo "Skipped. Copy the files manually:"
    echo "  cp $OUTPUT_DIR/${FLASHBACK_CAP} /path/to/usb/"
else
    USB_PATH="/dev/${USB_DEV}"

    if [ ! -b "$USB_PATH" ]; then
        echo "ERROR: ${USB_PATH} is not a valid block device."
        exit 1
    fi

    # Check if it's actually USB
    if ! lsblk -d -o TRAN "$USB_PATH" 2>/dev/null | /usr/bin/grep -qi usb; then
        echo "WARNING: ${USB_PATH} does not appear to be a USB device!"
        read -rp "Continue anyway? This could destroy data! (y/N): " CONFIRM
        if [[ "$CONFIRM" != [yY] ]]; then
            echo "Aborted."
            exit 1
        fi
    fi

    # Find mount point or mount it
    MOUNT_POINT=$(lsblk -no MOUNTPOINT "${USB_PATH}1" 2>/dev/null | head -1)

    if [ -z "$MOUNT_POINT" ]; then
        # Try to mount
        MOUNT_POINT="/mnt/asus-bios-usb"
        sudo mkdir -p "$MOUNT_POINT"

        # Check filesystem type
        FS_TYPE=$(lsblk -no FSTYPE "${USB_PATH}1" 2>/dev/null)
        if [[ "$FS_TYPE" != "vfat" && "$FS_TYPE" != "fat32" && "$FS_TYPE" != "exfat" ]]; then
            echo ""
            echo "WARNING: USB partition is ${FS_TYPE:-unknown}, not FAT32."
            echo "BIOS Flashback requires FAT32. Format first:"
            echo "  sudo mkfs.vfat -F 32 ${USB_PATH}1"
            echo ""
            read -rp "Format ${USB_PATH}1 as FAT32? ALL DATA WILL BE LOST! (y/N): " FORMAT
            if [[ "$FORMAT" == [yY] ]]; then
                sudo umount "${USB_PATH}1" 2>/dev/null || true
                sudo mkfs.vfat -F 32 "${USB_PATH}1"
                echo "  Formatted."
            else
                echo "Aborted. Copy manually after formatting."
                exit 1
            fi
        fi

        sudo mount "${USB_PATH}1" "$MOUNT_POINT"
        echo "  Mounted ${USB_PATH}1 at $MOUNT_POINT"
    fi

    echo "  Copying ${FLASHBACK_CAP} to USB..."
    sudo cp "$OUTPUT_DIR/${FLASHBACK_CAP}" "$MOUNT_POINT/"
    sudo cp "$CAP_FILE" "$MOUNT_POINT/"
    sync
    echo "  Done."

    # Unmount
    sudo umount "$MOUNT_POINT" 2>/dev/null || true
    echo "  USB safely unmounted."
fi

echo ""
echo "=========================================================="
echo " BIOS ${BIOS_VERSION} ready for flashing!"
echo "=========================================================="
echo ""
echo " Option A — EZ Flash (recommended, from BIOS menu):"
echo "   1. Insert USB drive"
echo "   2. Reboot into BIOS (press DEL at POST)"
echo "   3. Tool > ASUS EZ Flash 3 Utility"
echo "   4. Select $(basename "$CAP_FILE") from the USB drive"
echo "   5. Follow prompts — DO NOT power off during flash"
echo ""
echo " Option B — USB BIOS Flashback (no boot required):"
echo "   1. Power off the PC completely"
echo "   2. Insert USB drive with ${FLASHBACK_CAP} into the"
echo "      BIOS Flashback USB port (check manual for which port)"
echo "   3. Hold the BIOS Flashback button for 3 seconds"
echo "   4. LED will flash — wait until it stops (~5 minutes)"
echo "   5. Power on normally"
echo ""
echo " After flashing:"
echo "   - Enter BIOS and load optimized defaults"
echo "   - Re-apply your XMP/EXPO profile and any custom settings"
echo "   - The RDSEED32 error should be gone on next Linux boot"
echo ""
