#!/usr/bin/env bash
# Reproducible raw-kernel build for the Redmi 9T / chime Android 16 tree.
# This script does not create boot.img, a flashable ZIP, or flash any partition.

set -euo pipefail

ROOT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="${OUT_DIR:-$ROOT_DIR/out/chime-a16}"
DIST_DIR="${DIST_DIR:-$ROOT_DIR/dist/chime-a16}"
JOBS="${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)}"

BASE_CONFIG="$ROOT_DIR/arch/arm64/configs/vendor/bengal-perf_defconfig"
DEVICE_FRAGMENT="$ROOT_DIR/arch/arm64/configs/vendor/xiaomi/lime.config"

for required in make clang tar sha256sum gzip depmod; do
    command -v "$required" >/dev/null 2>&1 || {
        echo "ERROR: required tool not found: $required" >&2
        exit 1
    }
done

[[ -f "$BASE_CONFIG" ]] || { echo "ERROR: missing $BASE_CONFIG" >&2; exit 1; }
[[ -f "$DEVICE_FRAGMENT" ]] || { echo "ERROR: missing $DEVICE_FRAGMENT" >&2; exit 1; }
[[ "$OUT_DIR" == "$ROOT_DIR"/out/* ]] || {
    echo "ERROR: OUT_DIR must be inside $ROOT_DIR/out/ (got: $OUT_DIR)" >&2
    exit 1
}
[[ "$DIST_DIR" == "$ROOT_DIR"/dist/* ]] || {
    echo "ERROR: DIST_DIR must be inside $ROOT_DIR/dist/ (got: $DIST_DIR)" >&2
    exit 1
}

cd "$ROOT_DIR"
mkdir -p "$OUT_DIR" "$DIST_DIR"

export ARCH=arm64
export LLVM=1
export LLVM_IAS=1
export CROSS_COMPILE="${CROSS_COMPILE:-aarch64-linux-gnu-}"
export CROSS_COMPILE_ARM32="${CROSS_COMPILE_ARM32:-arm-linux-gnueabi-}"
export DEPMOD=depmod
export KBUILD_BUILD_USER="${KBUILD_BUILD_USER:-chime-ci}"
export KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST:-github-actions}"
export KBUILD_BUILD_TIMESTAMP="${KBUILD_BUILD_TIMESTAMP:-$(git -C "$ROOT_DIR" show -s --format=%cI HEAD)}"

echo "== Merge the exact Redmi 9T Android 16 kernel configs =="
"$ROOT_DIR/scripts/kconfig/merge_config.sh" -O "$OUT_DIR" \
    "$BASE_CONFIG" "$DEVICE_FRAGMENT"

echo "== Resolve config dependencies =="
make -C "$ROOT_DIR" O="$OUT_DIR" olddefconfig

grep -q '^CONFIG_MODULES=y$' "$OUT_DIR/.config" || {
    echo "ERROR: merged configuration does not enable loadable modules" >&2
    exit 1
}

echo "== Build arm64 Image.gz, device-tree blobs, and modules =="
make -C "$ROOT_DIR" O="$OUT_DIR" -j"$JOBS" Image.gz dtbs modules

IMAGE="$OUT_DIR/arch/arm64/boot/Image.gz"
[[ -s "$IMAGE" ]] || {
    echo "ERROR: build did not produce a non-empty Image.gz" >&2
    exit 1
}
gzip -t "$IMAGE"

KERNEL_RELEASE="$(make -s -C "$ROOT_DIR" O="$OUT_DIR" kernelrelease)"
echo "Kernel release: $KERNEL_RELEASE"

cp "$IMAGE" "$DIST_DIR/Image.gz"
cp "$OUT_DIR/.config" "$DIST_DIR/kernel.config"
[[ -s "$OUT_DIR/System.map" ]] && cp "$OUT_DIR/System.map" "$DIST_DIR/System.map"
[[ -s "$OUT_DIR/Module.symvers" ]] && cp "$OUT_DIR/Module.symvers" "$DIST_DIR/Module.symvers"

DTB_DIR="$OUT_DIR/arch/arm64/boot/dts"
DTB_COUNT="$(find "$DTB_DIR" -type f -name '*.dtb' | wc -l)"
[[ "$DTB_COUNT" -gt 0 ]] || {
    echo "ERROR: no DTB files were produced under $DTB_DIR" >&2
    exit 1
}
tar -czf "$DIST_DIR/device-tree-blobs.tar.gz" \
    -C "$OUT_DIR/arch/arm64/boot" dts

MODULE_COUNT=0
MODULE_STATUS="none-configured"
MODULE_CONFIG_COUNT="$(grep -c '^[A-Z0-9_]*=m$' "$OUT_DIR/.config" || true)"

if [[ "$MODULE_CONFIG_COUNT" -gt 0 ]]; then
    MODULES_ROOT="$DIST_DIR/modules"
    make -C "$ROOT_DIR" O="$OUT_DIR" \
        INSTALL_MOD_PATH="$MODULES_ROOT" INSTALL_MOD_STRIP=1 modules_install
    MODULES_DIR="$MODULES_ROOT/lib/modules/$KERNEL_RELEASE"
    [[ -d "$MODULES_DIR" ]] || {
        echo "ERROR: modules_install did not create $MODULES_DIR" >&2
        exit 1
    }
    MODULE_COUNT="$(find "$MODULES_DIR" -type f -name '*.ko' | wc -l)"
    [[ "$MODULE_COUNT" -gt 0 ]] || {
        echo "ERROR: config enables loadable modules but modules_install produced no .ko files" >&2
        exit 1
    }
    tar -czf "$DIST_DIR/kernel-modules.tar.gz" -C "$MODULES_ROOT" lib
    rm -rf "$MODULES_ROOT"
    MODULE_STATUS="packaged"
else
    echo "No CONFIG_*=m entries in the merged config; skipping modules_install."
fi

{
    echo "repository=$(git -C "$ROOT_DIR" remote get-url origin 2>/dev/null || echo unknown)"
    echo "commit=$(git -C "$ROOT_DIR" rev-parse HEAD)"
    echo "kernel_release=$KERNEL_RELEASE"
    echo "clang_version=$(clang --version | head -n 1)"
    echo "dtb_count=$DTB_COUNT"
    echo "module_count=$MODULE_COUNT"
    echo "module_status=$MODULE_STATUS"
    echo "config_base=vendor/bengal-perf_defconfig"
    echo "config_fragment=vendor/xiaomi/lime.config"
    echo "arch=$ARCH"
    echo "llvm=$LLVM"
    echo "llvm_ias=$LLVM_IAS"
    echo "build_timestamp=$KBUILD_BUILD_TIMESTAMP"
} > "$DIST_DIR/build-info.txt"

(
    cd "$DIST_DIR"
    find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 |
        sort -z | xargs -0 sha256sum > SHA256SUMS
)

echo "Build outputs saved to: $DIST_DIR"
echo "Compile-only output: not packaged as a boot image and not tested on hardware."
