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

- [crDroid chime device tree](https://github.com/crdroidandroid/android_device_xiaomi_chime/tree/16.0) — exact Android 16 board configuration.
- [Halium SM6115 kernel](https://github.com/halium-mi6115/kernel_xiaomi_sm6115/tree/halium) — also reports Linux 4.19.325.
- [GreenForce SM6115/chime kernel](https://github.com/greenforce-project/kernel_xiaomi_citrus_sm6115) — downstream Android kernel based on Linux 4.19.
- [Hanikrnl / chime kernel](https://github.com/Dominium-Apum/kernel_xiaomi_chime) — another device-specific downstream 4.19 tree.
- [SM6115 mainline Linux](https://github.com/sm6115-mainline/linux/tree/sm6115-kernel-v6.10.x) — a separate mainline Linux 6.10 development tree, not an Android vendor-kernel drop-in.
- [Chime community kernel archive](https://sourceforge.net/projects/joes-android-builds/files/kernel/) — includes Android 16-labelled 4.19 packages.
- [Chime community update channel](https://t.me/s/ChimeUpdatesBD) — published Valeryn 4.19.325 builds for earlier Android releases.

The reviewed sources show active Android compatibility work staying on the 4.19 downstream family, while mainline Linux work is separate. Research to date has not established a complete, Android-bootable 5.10-or-newer SM6115 kernel with the required vendor drivers and device integration. The existence of a separate SM6115 mainline 6.10 tree is useful for hardware-driver research, but it does not establish Android vendor HAL, module, SELinux, boot-image, or firmware compatibility.

## Engineering rules

1. Keep the existing `16.0` branch untouched.
2. Make changes only on dedicated work branches until reviewed.
3. Build the exact Android 16 config fragments; do not guess a generic defconfig.
4. Keep the original vendor drivers, device tree, module ABI, and boot-image contract intact until a validated replacement exists.
5. Build and inspect artifacts only. No automated flashing, no flashable ZIP, and no claim of device stability from a CI build alone.
6. Do not label a kernel stable until it builds reproducibly, its boot image is packaged against the matching ROM layout, and it passes on-device boot and functional testing (display/touch, storage, charging, thermal, audio, cameras, Wi-Fi, Bluetooth, sensors, suspend/resume, and recovery/rollback).

## Current scope

This branch adds a reproducible baseline build/validation path. It does not yet change kernel behaviour or claim a newer kernel version.
