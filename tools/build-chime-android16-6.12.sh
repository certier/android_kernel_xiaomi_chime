#!/usr/bin/env bash
# Build Android 16's real GKI 6.12 common kernel with the Redmi 9T (SM6115/lime)
# mainline hardware port. Compile/DTB only: never packs or flashes partitions.
set -euo pipefail

ROOT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
PORT_DIR="$ROOT_DIR/port/android16-6.12"
WORK_ROOT="$ROOT_DIR/.work/android16-6.12"
SRC_DIR="$WORK_ROOT/common"
OUT_DIR="$ROOT_DIR/out/android16-6.12"
DIST_DIR="$ROOT_DIR/dist/android16-6.12"
ANDROID_COMMON_REF="android16-6.12-2026-12_r1"
ANDROID_COMMON_URL="https://android.googlesource.com/kernel/common"
JOBS=2

for required in git make clang ld.lld llvm-nm llvm-objcopy tar sha256sum gzip depmod; do
    command -v "$required" >/dev/null 2>&1 || {
        echo "ERROR: missing build tool: $required" >&2
        exit 1
    }
done

rm -rf "$SRC_DIR" "$OUT_DIR" "$DIST_DIR"
mkdir -p "$WORK_ROOT" "$OUT_DIR" "$DIST_DIR"

echo "== Fetch AOSP Android 16 GKI common kernel $ANDROID_COMMON_REF =="
git clone --depth=1 --single-branch --branch "$ANDROID_COMMON_REF" \
    "$ANDROID_COMMON_URL" "$SRC_DIR"
KERNEL_COMMIT="$(git -C "$SRC_DIR" rev-parse HEAD)"
EXPECTED_KERNEL_COMMIT="fd16b21e2b970c67f271bbf285c3b54a2f8943ff"
if [[ "$KERNEL_COMMIT" != "$EXPECTED_KERNEL_COMMIT" ]]; then
    echo "ERROR: expected AOSP release commit $EXPECTED_KERNEL_COMMIT, got $KERNEL_COMMIT" >&2
    exit 1
fi
echo "Verified pinned AOSP release commit: $KERNEL_COMMIT"

export ARCH=arm64
export LLVM=1
export LLVM_IAS=1
export CROSS_COMPILE=aarch64-linux-gnu-
export CROSS_COMPILE_ARM32=arm-linux-gnueabi-
export KBUILD_BUILD_USER=chime-port
export KBUILD_BUILD_HOST=github-actions
export KBUILD_BUILD_TIMESTAMP="$(git -C "$SRC_DIR" show -s --format=%cI HEAD)"

echo "== Apply device-proven SM6115/lime patch series to the Android 6.12 base =="
# Hardware-tested 7.4-rc6 order: panel, PM6125 LPG, Novatek touch, board DTS.
for patch in \
    "$PORT_DIR/patches/0002-drm-panel-add-xiaomi-lime-panels.patch" \
    "$PORT_DIR/patches/0003-leds-qcom-lpg-add-pm6125.patch"; do
    echo "Checking $patch"
    git -C "$SRC_DIR" apply --check "$patch"
    git -C "$SRC_DIR" apply "$patch"
done

# Android 6.12 moved the touchscreen Makefile's surrounding entries since
# the 7.4-rc6 patch was authored. Apply all touchscreen driver/Kconfig source
# hunks strictly, exclude only that single Kbuild registration hunk, then add
# the exact obj-y entry explicitly and verify it.
TOUCH_PATCH="$PORT_DIR/patches/0004-input-touchscreen-add-Novatek-NT36xxx-SPI-driver.patch"
git -C "$SRC_DIR" apply --check --exclude='drivers/input/touchscreen/Makefile' "$TOUCH_PATCH"
git -C "$SRC_DIR" apply --exclude='drivers/input/touchscreen/Makefile' "$TOUCH_PATCH"
TOUCH_MAKEFILE="$SRC_DIR/drivers/input/touchscreen/Makefile"
TOUCH_ENTRY='obj-$(CONFIG_TOUCHSCREEN_NOVATEK_NT36XXX_SPI) += novatek/'
if ! grep -Fqx "$TOUCH_ENTRY" "$TOUCH_MAKEFILE"; then
    printf '\n%s\n' "$TOUCH_ENTRY" >> "$TOUCH_MAKEFILE"
fi
grep -Fqx "$TOUCH_ENTRY" "$TOUCH_MAKEFILE" || {
    echo "ERROR: Novatek touchscreen driver Kbuild entry was not added" >&2
    exit 1
}

# Apply the board DTS, PM6125 and binding hunks, excluding only the
# Qualcomm DTS Makefile hunk. The 7.4 port maintainer notes that this line may
# need to be re-added manually on newer kernel trees.
PATCH="$PORT_DIR/patches/0001-arm64-dts-qcom-xiaomi-lime.patch"
echo "Checking $PATCH"
git -C "$SRC_DIR" apply --check \
    --exclude='arch/arm64/boot/dts/qcom/Makefile' \
    --exclude='Documentation/devicetree/bindings/arm/qcom.yaml' "$PATCH"
git -C "$SRC_DIR" apply \
    --exclude='arch/arm64/boot/dts/qcom/Makefile' \
    --exclude='Documentation/devicetree/bindings/arm/qcom.yaml' "$PATCH"

QCOM_DTS_MAKEFILE="$SRC_DIR/arch/arm64/boot/dts/qcom/Makefile"
DTB_ENTRY='dtb-$(CONFIG_ARCH_QCOM) += sm6115-xiaomi-lime.dtb'
if ! grep -Fqx "$DTB_ENTRY" "$QCOM_DTS_MAKEFILE"; then
    printf '\n%s\n' "$DTB_ENTRY" >> "$QCOM_DTS_MAKEFILE"
fi
grep -Fqx "$DTB_ENTRY" "$QCOM_DTS_MAKEFILE" || {
    echo "ERROR: failed to register the SM6115 lime DTB in qcom/Makefile" >&2
    exit 1
}

# Android 6.12 moved the qcom.yaml insertion context. Add the board-compatible
# pair as another item in the existing compatible.oneOf list, and verify it.
QCOM_BINDINGS="$SRC_DIR/Documentation/devicetree/bindings/arm/qcom.yaml"
python3 - "$QCOM_BINDINGS" <<'PY'
from pathlib import Path
import re
import sys

path = Path(sys.argv[1])
text = path.read_text()
marker = "              - xiaomi,lime\n          - const: qcom,sm6115"
if marker not in text:
    lines = text.splitlines(keepends=True)
    compatible_index = next(
        (i for i, line in enumerate(lines) if line.rstrip() == "  compatible:"),
        None,
    )
    if compatible_index is None:
        raise SystemExit("qcom.yaml has no properties.compatible section")
    oneof_index = next(
        (i for i in range(compatible_index + 1, len(lines))
         if lines[i].rstrip() == "    oneOf:"),
        None,
    )
    if oneof_index is None:
        raise SystemExit("qcom.yaml compatible property has no oneOf list")
    end_index = next(
        (i for i in range(oneof_index + 1, len(lines))
         if re.match(r"^  [A-Za-z0-9_-]+:", lines[i])),
        len(lines),
    )
    block = [
        "      - items:\n",
        "          - enum:\n",
        "              - xiaomi,lime\n",
        "          - const: qcom,sm6115\n",
    ]
    lines[end_index:end_index] = block
    path.write_text("".join(lines))
text = path.read_text()
if marker not in text:
    raise SystemExit("failed to add xiaomi,lime / qcom,sm6115 compatible schema")
print("Registered xiaomi,lime compatible in qcom.yaml")
PY

# Replace the early DTS in patch 0001 with the current partial board
# description for display/touch, Bluetooth and CAMSS bring-up. Audio and
# camera sensor nodes remain outside this initial board description.
install -D "$PORT_DIR/sm6115-xiaomi-lime.dts" \
    "$SRC_DIR/arch/arm64/boot/dts/qcom/sm6115-xiaomi-lime.dts"

echo "== Integrate the Redmi 9T ST21NFC driver =="
install -D "$PORT_DIR/nfc/st21nfc.c" "$SRC_DIR/drivers/nfc/st21nfc.c"
install -D "$PORT_DIR/nfc/st21nfc.h" "$SRC_DIR/drivers/nfc/st21nfc.h"
python3 - "$SRC_DIR/drivers/nfc/Kconfig" "$SRC_DIR/drivers/nfc/Makefile" <<'PY'
from pathlib import Path
import sys

kconfig = Path(sys.argv[1])
makefile = Path(sys.argv[2])

ktext = kconfig.read_text()
kentry = """config NFC_ST21NFC
	tristate "STMicroelectronics ST21NFC controller (Android misc-device ABI)"
	depends on I2C && GPIOLIB
	help
	  Enable the ST21NFC I2C controller driver used by Xiaomi Redmi 9T.
	  This driver preserves the vendor /dev/st21nfc ioctl interface.

"""
if "config NFC_ST21NFC" not in ktext:
    if "endmenu" not in ktext:
        raise SystemExit("drivers/nfc/Kconfig has no endmenu insertion point")
    ktext = ktext.replace("endmenu", kentry + "endmenu", 1)
    kconfig.write_text(ktext)

mtext = makefile.read_text()
mentry = "obj-$(CONFIG_NFC_ST21NFC) += st21nfc.o"
if mentry not in mtext.splitlines():
    makefile.write_text(mtext.rstrip() + "\n" + mentry + "\n")

if "config NFC_ST21NFC" not in kconfig.read_text():
    raise SystemExit("NFC_ST21NFC Kconfig symbol missing")
if mentry not in makefile.read_text().splitlines():
    raise SystemExit("NFC_ST21NFC Kbuild entry missing")
print("Integrated ST21NFC source, Kconfig and Kbuild")
PY

echo "== Merge Android GKI and SM6115 device configuration =="
"$SRC_DIR/scripts/kconfig/merge_config.sh" -m -O "$OUT_DIR" \
    "$SRC_DIR/arch/arm64/configs/gki_defconfig" \
    "$PORT_DIR/chime.config"
make -C "$SRC_DIR" O="$OUT_DIR" olddefconfig

require_config() {
    local symbol="$1"
    grep -Fqx "CONFIG_"$symbol"=y" "$OUT_DIR/.config" || {
        echo "ERROR: required config CONFIG_$symbol=y was not selected" >&2
        exit 1
    }
}

# Hard gates. Dependency-resolution changes must be reviewed, not hidden.
for symbol in \
    ARCH_QCOM ANDROID_BINDER_IPC ANDROID_BINDERFS CPU_FREQ_STAT \
    DRM_MSM DRM_PANEL_XIAOMI_LIME_NT36672D_XINLI \
    TOUCHSCREEN_NOVATEK_NT36XXX_SPI \
    MMC_SDHCI_MSM SCSI_UFS_QCOM USB_DWC3_QCOM \
    USERFAULTFD XFRM_MIGRATE SONY_FF CRYPTO_CHACHA20POLY1305 \
    HAVE_MOVE_PMD HAVE_MOVE_PUD TRACE_GPU_MEM \
    NVMEM_QCOM_QFPROM QCOM_TSENS QCOM_SPMI_TEMP_ALARM \
    I2C GPIOLIB; do
    require_config "$symbol"
done

# NFC core and ST21NFC are tristates. Android GKI may constrain them to
# modules when RFKILL=m; either built-in or modular is valid.
require_tristate_enabled() {
    local symbol="$1"
    grep -Fqx "CONFIG_${symbol}=y" "$OUT_DIR/.config" ||
        grep -Fqx "CONFIG_${symbol}=m" "$OUT_DIR/.config" || {
            echo "ERROR: required tristate CONFIG_${symbol} is disabled" >&2
            exit 1
        }
}
require_tristate_enabled NFC
require_tristate_enabled NFC_ST21NFC

KERNEL_RELEASE="$(make -s -C "$SRC_DIR" O="$OUT_DIR" kernelrelease)"
case "$KERNEL_RELEASE" in
    6.12.*) ;;
    *)
        echo "ERROR: expected a real Linux 6.12 kernel, got $KERNEL_RELEASE" >&2
        exit 1
        ;;
esac
echo "Verified real kernel release: $KERNEL_RELEASE"

echo "== Build Android 16 kernel, loadable modules and lime device tree =="
make -C "$SRC_DIR" O="$OUT_DIR" -j"$JOBS" \
    Image.gz modules dtbs

IMAGE="$OUT_DIR/arch/arm64/boot/Image.gz"
DTB="$OUT_DIR/arch/arm64/boot/dts/qcom/sm6115-xiaomi-lime.dtb"
[[ -s "$IMAGE" ]] || { echo "ERROR: Image.gz missing" >&2; exit 1; }
[[ -s "$DTB" ]] || { echo "ERROR: sm6115-xiaomi-lime.dtb missing" >&2; exit 1; }
gzip -t "$IMAGE"

cp "$IMAGE" "$DIST_DIR/Image.gz"
cp "$DTB" "$DIST_DIR/sm6115-xiaomi-lime.dtb"
cp "$OUT_DIR/.config" "$DIST_DIR/kernel.config"
[[ -s "$OUT_DIR/System.map" ]] && cp "$OUT_DIR/System.map" "$DIST_DIR/System.map"
[[ -s "$OUT_DIR/Module.symvers" ]] && cp "$OUT_DIR/Module.symvers" "$DIST_DIR/Module.symvers"
[[ -s "$OUT_DIR/vmlinux" ]] && cp "$OUT_DIR/vmlinux" "$DIST_DIR/vmlinux"

echo "== Install GKI modules for ABI review (not compatible with 4.19 modules) =="
MODULES_ROOT="$DIST_DIR/modules"
make -C "$SRC_DIR" O="$OUT_DIR" \
    INSTALL_MOD_PATH="$MODULES_ROOT" INSTALL_MOD_STRIP=1 modules_install
MODULES_DIR="$MODULES_ROOT/lib/modules/$KERNEL_RELEASE"
[[ -d "$MODULES_DIR" ]] || {
    echo "ERROR: modules_install did not create $MODULES_DIR" >&2
    exit 1
}
MODULE_COUNT="$(find "$MODULES_DIR" -type f -name '*.ko' | wc -l)"
[[ "$MODULE_COUNT" -gt 0 ]] || {
    echo "ERROR: no loadable modules were produced" >&2
    exit 1
}
if grep -Fqx "CONFIG_NFC_ST21NFC=m" "$OUT_DIR/.config"; then
    NFC_MODULE="$(find "$MODULES_DIR" -type f -name 'st21nfc.ko' -print -quit)"
    [[ -n "$NFC_MODULE" && -s "$NFC_MODULE" ]] || {
        echo "ERROR: CONFIG_NFC_ST21NFC=m but st21nfc.ko was not installed" >&2
        exit 1
    }
    echo "Verified ST21NFC module: $NFC_MODULE"
elif ! grep -Fqx "CONFIG_NFC_ST21NFC=y" "$OUT_DIR/.config"; then
    echo "ERROR: ST21NFC is neither built-in nor present as a module" >&2
    exit 1
fi
tar -czf "$DIST_DIR/kernel-modules.tar.gz" -C "$MODULES_ROOT" lib
rm -rf "$MODULES_ROOT"

{
    echo "kernel_source=$ANDROID_COMMON_URL"
    echo "kernel_ref=$ANDROID_COMMON_REF"
    echo "kernel_commit=$KERNEL_COMMIT"
    echo "kernel_release=$KERNEL_RELEASE"
    echo "config_base=gki_defconfig"
    echo "config_fragment=port/android16-6.12/chime.config"
    echo "device_tree=sm6115-xiaomi-lime.dtb"
    echo "module_count=$MODULE_COUNT"
    echo "target=Redmi 9T / lime / Qualcomm SM6115"
    echo "boot_image_packed=false"
    echo "flash_performed=false"
    echo "hardware_tested=false"
    echo "clang_version=$(clang --version | head -n 1)"
} > "$DIST_DIR/build-info.txt"

(
    cd "$DIST_DIR"
    find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 |
        sort -z | xargs -0 sha256sum > SHA256SUMS
)

echo "Build outputs saved to: $DIST_DIR"
echo "This is a real Android GKI 6.12 kernel build, not a 4.19 uname spoof."
echo "It is not yet a complete Android device port and must not be flashed."
