# Chime Android 16 kernel development status

This file records verified compatibility facts and separates Android-kernel work from mainline Linux research.

## Target

- Device family: Xiaomi chime (Redmi 9T / lime, POCO M3 / citrus, and related unified variants).
- SoC/platform: Qualcomm SM6115 / Bengal.
- ROM target: crDroid Android 16, device-tree branch `16.0`.
- Target kernel tree: this repository, branch `16.0` at the time this work branch was created.

## Verified current Android build contract

The matching crDroid device tree's `BoardConfig.mk` specifies:

- `TARGET_KERNEL_SOURCE := kernel/xiaomi/chime`
- `TARGET_KERNEL_CONFIG := vendor/bengal-perf_defconfig`
- `TARGET_KERNEL_CONFIG += vendor/xiaomi/lime.config`
- `TARGET_KERNEL_CLANG_COMPILE := true`
- `TARGET_KERNEL_ARCH := arm64`
- `BOARD_KERNEL_IMAGE_NAME := Image.gz`
- `BOARD_BOOTIMG_HEADER_VERSION := 2`
- `BOARD_KERNEL_SEPARATED_DTBO := true`

The source tree's `Makefile` reports `VERSION=4`, `PATCHLEVEL=19`, `SUBLEVEL=325`. Its local-version files add `-valeryn`, `-cip131`, and `-st15`. The defconfig contains `CONFIG_FAKE_UNAME_5_10=y`. Inspection of `kernel/sys.c` shows this is a targeted compatibility spoof: for root processes named `bpfloader`, `netbpfload`, `netd`, or `uprobestats`, the `newuname` syscall substitutes the release string `5.10.241`. It does not change the actual 4.19 kernel source, driver ABI, or kernel implementation. Preserve this existing behaviour until its Android 16 impact is tested; do not mistake it for a real 5.10 port.

## Community and source comparison

Research links reviewed:

- [Valeryn SM6115 Android 16 kernel](https://github.com/frstprjkt/valeryn_xiaomi_sm6115/tree/android16) — its `Makefile`, `vendor/bengal-perf_defconfig`, `vendor/xiaomi/lime.config`, and original `drivers/clk/qcom/gdsc.c` have the same Git blob IDs as this fork's `16.0` baseline. This confirms the working source is aligned with the Valeryn 4.19.325 tree used by the reported device build.
- [crDroid chime device tree](https://github.com/crdroidandroid/android_device_xiaomi_chime/tree/16.0) — exact Android 16 board configuration.
- [GreenForce SM6115/chime-family kernel](https://github.com/greenforce-project/kernel_xiaomi_citrus_sm6115/tree/qti-perf) — Android downstream reference with an official CIP137 merge; useful for checking maintenance patches, not a drop-in merge.
- [Halium SM6115 kernel](https://github.com/halium-mi6115/kernel_xiaomi_sm6115/tree/halium) — also reports Linux 4.19.325.
- [Hanikrnl / chime kernel](https://github.com/Dominium-Apum/kernel_xiaomi_chime) — another device-specific downstream 4.19 tree. Its older `android` branch reports 4.19.157.
- [SM6115 mainline Linux 6.10 tree](https://github.com/sm6115-mainline/linux/tree/sm6115-kernel-v6.10.x) — separate mainline Linux development, not an Android vendor-kernel drop-in.
- [Redmi 9T / lime mainline Linux port](https://github.com/HJD-Dev365/lime-mainline) — its current README describes a postmarketOS mainline Linux 7.2.x bring-up. This is a separate Linux userspace and driver path, not an Android kernel replacement.
- [Chime community kernel archive](https://sourceforge.net/projects/joes-android-builds/files/kernel/) — includes Android 16-labelled 4.19 packages.
- [Chime community update channel](https://t.me/s/ChimeUpdatesBD) — published Valeryn 4.19.325 builds for earlier Android releases.

The reviewed Android device kernels remain on the 4.19 downstream family. The separate 6.10/7.2 mainline projects are useful for hardware research but do not establish Android vendor HAL, module, SELinux, boot-image, or firmware compatibility. Repository searches have not established a complete Android-bootable 5.10-or-newer SM6115 kernel with the required vendor drivers and device integration.
## Updated downstream maintenance reference (2026-12-13)

The current tree is marked `-cip131`. The official CIP 4.19 archive now publishes `4.19.325-cip137` (13 November 2026), and the GreenForce SM6115/chime-family `qti-perf` branch contains a merge of tag `v4.19.325-cip137` on 26 November 2026:

- [Official CIP 4.19 release archive](https://www.kernel.org/pub/linux/kernel/projects/cip/4.19/)
- [CIP maintenance project and support schedule](https://cip-project.org/about/linux-kernel-core-packages)
- [GreenForce SM6115/chime-family kernel](https://github.com/greenforce-project/kernel_xiaomi_citrus_sm6115/tree/qti-perf)
- [GreenForce CIP 137 merge commit](https://github.com/greenforce-project/kernel_xiaomi_citrus_sm6115/commit/a8fd06e62504fffeb118cad02725dfde13f489cb)

The GreenForce merge contains generic maintenance fixes, including ARM64 early mapping/hibernate fixes and Qualcomm clock/GDSC/BAM-DMA fixes. It is a valuable audit reference because it is a related SM6115 downstream tree, but it is not an automatic drop-in merge: its Android branch base differs from this crDroid/Valeryn-derived source. Review and port relevant patches individually, then compile and test. **Do not change `localversion-cip` from `-cip131` to `-cip137` unless the corresponding source changes are actually present.**

CIP describes its 4.19 SLTS maintenance horizon through January 2029. This gives the existing 4.19 vendor-kernel line a continuing upstream-maintenance reference, but does not itself guarantee Android driver or device stability.

## Selected CIP137 backports applied on this work branch

The [GreenForce CIP137 merge commit](https://github.com/greenforce-project/kernel_xiaomi_citrus_sm6115/commit/a8fd06e62504fffeb118cad02725dfde13f489cb) contains the exact upstream maintenance hunks below. They have been compared with this branch's original Valeryn-derived source before application:

- `drivers/clk/qcom/common.c`: return `-ENOMEM` when fixed-rate or fixed-factor clock allocation fails.
- `drivers/clk/qcom/gdsc.c`: propagate negative regmap/status-read errors and remove generic power-domain subdomains in reverse registration order.
- `drivers/cpufreq/cpufreq.c`: zero-initialize the policy CPU mask and initialize its rwsem before publishing the sysfs kobject.
- `arch/arm64/include/asm/fixmap.h`: reserve one extra page so a 256 KiB early_ioremap request remains valid at an unaligned physical address.

The BAM-DMA hunk from the reference merge was removed from this work branch after checking the target `vendor/bengal-perf_defconfig`: `CONFIG_QCOM_BAM_DMA` is not enabled, so that driver is not built for this target. It is not part of the current branch diff. This is a selected backport set, not a full CIP137 merge; the kernel local version remains `cip131` until a complete, reviewed source update is made.

### Build validation so far

- Workflow run [#14](https://github.com/certier/android_kernel_xiaomi_chime/actions/runs/49109026568) completed successfully on commit `a0d9a1b4b562aa8f18b4afe16622542c20acb490`.
- The CI log confirms Linux `4.19.325-valeryn-cip131-st15`, linked `vmlinux`, and a non-empty, gzip-validated `Image.gz`; the build produced zero loadable modules, so module installation was correctly skipped.
- CI uploaded compile-only artifacts with a SHA-256 manifest. The artifact is [available for download](https://github.com/certier/android_kernel_xiaomi_chime/actions/runs/49109026568/artifacts/16674838684) until 27 December 2026.
- This is evidence that the configured kernel source compiles in CI. It is not a boot image and has not been tested on the Redmi 9T. No device boot or hardware test has occurred.

## Engineering rules

1. Keep the existing `16.0` branch untouched.
2. Make changes only on dedicated work branches until reviewed.
3. Build the exact Android 16 config fragments; do not guess a generic defconfig.
4. Keep the original vendor drivers, device tree, module ABI, and boot-image contract intact until a validated replacement exists.
5. Build and inspect artifacts only. No automated flashing, no flashable ZIP, and no claim of device stability from a CI build alone.
6. Do not label a kernel stable until it builds reproducibly, its boot image is packaged against the matching ROM layout, and it passes on-device boot and functional testing (display/touch, storage, charging, thermal, audio, cameras, Wi-Fi, Bluetooth, sensors, suspend/resume, and recovery/rollback).

## Current scope

This branch adds a reproducible Android 16 build/validation path and a selected set of verified CIP137 maintenance backports. It does not change the kernel release from Linux 4.19.325, does not relabel the tree as CIP137, and does not claim a newer 5.10+ Android kernel. No speculative performance tuning, boot-image repacking, flashable ZIP, or flashing is included. Stable status requires a reproducible complete build and on-device boot plus functional and rollback testing.
