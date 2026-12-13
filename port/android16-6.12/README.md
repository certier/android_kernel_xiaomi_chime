# Redmi 9T Android 16 / Linux 6.12 port

## Target selected

This work branch is a real port experiment based on AOSP's Android 16 GKI
common-kernel release line:

- Source: https://android.googlesource.com/kernel/common
- Branch: android16-6.12-2026-12
- Published kernel version: 6.12.97
- Device: Xiaomi Redmi 9T / lime / Qualcomm SM6115 (Bengal)

This is deliberately not a version-string change to the 4.19 vendor tree.
It builds a real 6.12 Android common kernel and compiles the Redmi 9T board
description and device-specific drivers against that kernel.

## Hardware port source

The SM6115 device support is taken from
https://github.com/HJD-Dev365/lime-mainline
(main branch commit d2d30ca84a1d05c125dc8cada01061551d56e9e7).

That project documents a mainline Linux 7.2.3 postmarketOS system working on
real Redmi 9T hardware, and a separate 7.4-rc6 kernel boot on the device on
2026-12-07. Its reported working hardware includes the Xinli display, Novatek
SPI touchscreen, WCN3990 Wi-Fi/Bluetooth bring-up, UFS, battery, and CAMSS
probe. Audio data flow, GPU/GMU stability, sensors/modem, and camera sensors
still have known gaps. These results are evidence for the SM6115 board port;
they are not evidence that Android boots on this branch.

This branch carries the port's:
- Complete lime device tree
- Three Redmi 9T DSI panel drivers
- PM6125 LPG channel mapping
- Novatek NT36xxx SPI touchscreen driver

Patch provenance is preserved in the patches directory. The workflow applies
them in the order used by the hardware-tested 7.4-rc6 recipe, then replaces
the early DTS with the complete current board DTS. The Novatek driver source
and Kconfig hunks are applied strictly; its Kbuild registration line is added
separately because Android 6.12 moved the surrounding Makefile entries. The
Qualcomm DTB Makefile hunk is also handled explicitly, as noted by the port
author, while the DTS/PM6125/binding hunks remain strict.

## Build and validation

Run GitHub Actions workflow **Chime Android 16 GKI 6.12 port**. The script:

1. Clones the Android 16 common-kernel release branch.
2. Strictly checks and applies the SM6115/lime patch series.
3. Merges Android GKI configuration with the SM6115 bring-up fragment.
4. Builds Image.gz, the lime DTB and loadable modules.
5. Records the source commit, kernel release, config, module count and SHA-256
   manifest.

Any patch-application failure, missing required config, missing Image.gz, or
missing DTB fails the workflow. A successful workflow is compile evidence only.

## Audit of the current crDroid 16.0 kernel history

The current `16.0` branch was reviewed for changes that could affect the Android 16 port. Relevant device/platform changes must be adapted to the 6.12 source, not copied as 4.19 patches:

- Commit [1bd286f](https://github.com/certier/android_kernel_xiaomi_chime/commit/1bd286fe6351f73486ce707be3a55e78be6fe8b6) adds Android Kernel FCM level 6 config requirements. The port build now hard-checks `USERFAULTFD`, `XFRM_MIGRATE`, `SONY_FF`, `CRYPTO_CHACHA20POLY1305`, `HAVE_MOVE_PMD`, `HAVE_MOVE_PUD`, and `TRACE_GPU_MEM`, matching the FCM6 requirements recorded by the 4.19 branch. The architecture capability symbols must be selected by the 6.12 arm64 Kconfig; the build fails if they are missing. This configuration check alone does not establish full CTS/VTS or vendor compatibility.
- Commit [871df7a](https://github.com/certier/android_kernel_xiaomi_chime/commit/871df7a3f11b7a6b35ba272893a798cb282e9572) fixes KCFI typing in the downstream `msm_isense_cdsp` thermal driver. That driver is not used by this mainline 6.12 port; its TSENS/SPMI thermal path needs its own device validation.
- Commit [a23387f](https://github.com/certier/android_kernel_xiaomi_chime/commit/a23387f38db2bbfcdeb9b107c39b2311d4b25a54) fixes a callback type in Qualcomm's downstream SDE/DSI techpack. This port uses the upstream DRM/MSM stack, so the exact patch does not apply.
- The camera/coresight/display-memory commits reviewed in the same history modify Kona/RB5 vendor device trees, not the Redmi 9T lime board description, and are not applicable to this DTS.

The remaining 4.19 branch history includes general upstream maintenance and Android integration changes. They are not bulk-cherry-picked into 6.12: each candidate must be checked against the 6.12 source for presence, applicability, and regression risk. This audit is not a claim that all FCM or Android userspace compatibility gates have passed.
## What is not done yet

- The old 4.19 vendor .ko modules are not reused. Their kernel ABI is
  incompatible with 6.12 until each module is rebuilt or replaced.
- The ST21NFC I2C driver and its existing `/dev/st21nfc` ioctl ABI are carried
  over from the 16.0 source, adapted to the 6.12 I2C and uaccess APIs. GKI's
  RFKILL tristate constrains NFC to a module in this configuration, so the
  build explicitly verifies `st21nfc.ko` is installed. Physical NFC behavior
  remains a device-validation gate.
- This initial phase does not build a boot.img, vendor_boot.img, dtbo.img,
  vendor_dlkm.img, or flashable ZIP.
- The Android vendor HAL stack has not yet been validated against mainline
  DRM/MSM. In particular, KGSL-dependent Qualcomm graphics userspace may need
  a new GPU path or a separately ported driver.
- Original vendor firmware is not copied into this repository. Wi-Fi, Bluetooth,
  remoteproc, GPU and touchscreen bring-up require the correct device firmware.
- Audio is intentionally omitted from the initial DTS because the legacy sound-card nodes depend on downstream q6afecc/q6asmdai/q6afedai/q6routing and lpass_tlmm definitions absent from this AOSP 6.12 base. Mainline Q6/LPASS audio needs a separate port.
- Camera sensors, modem/telephony, NFC and sensors are not declared working.
- No image from this branch is approved for flashing.

## Port gates

1. Compile gate: AOSP 6.12 + SM6115 DTS/panel/touch must build reproducibly.
2. Boot gate: verify boot header, ramdisk, DTB/DTBO handling and Android init
   requirements against the user's exact current crDroid build.
3. Core hardware gate: UFS, display, touchscreen, charging, thermal, Wi-Fi
   and Bluetooth must pass on device.
4. Android interface gate: Binder, SELinux, BPF, vendor services, graphics
   HAL, audio HAL and camera HAL must be tested. A working Linux desktop is not
   enough to pass this gate.
5. Recovery gate: test a full boot/DTBO/vendor_dlkm backup and restore path
   before any experimental image is flashed.

The original 16.0 branch and the separate 4.19 maintenance branch are left
untouched. This branch must remain experimental until all gates pass.
