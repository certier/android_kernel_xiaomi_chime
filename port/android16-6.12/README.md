# Redmi 9T Android 16 / Linux 6.12 port

## Target selected

This work branch is a real port experiment based on AOSP's Android 16 GKI
common-kernel release line:

- Source: https://android.googlesource.com/kernel/common
- Release tag: android16-6.12-2026-12_r1
- Release commit: fd16b21e2b970c67f271bbf285c3b54a2f8943ff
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

This branch omits the reference DTS's fixed Wi-Fi MAC because the same address
would be assigned to every build. A stable per-device address source has not
been verified on this Android configuration.

This branch carries the port's:
- Current upstream-style lime board DTS for initial bring-up (display/touch, storage, USB, WLAN/Bluetooth and NFC nodes; camera sensors and audio are not included)
- Three Redmi 9T DSI panel drivers
- PM6125 LPG channel mapping
- Novatek NT36xxx SPI touchscreen driver

Patch provenance is preserved in the patches directory. The workflow applies
them in the order used by the hardware-tested 7.4-rc6 recipe, then installs the current partial board DTS for bring-up. The Novatek driver source
and Kconfig hunks are applied strictly; its Kbuild registration line is added
separately because Android 6.12 moved the surrounding Makefile entries. The
Qualcomm DTB Makefile hunk is also handled explicitly, as noted by the port
author, while the DTS/PM6125/binding hunks remain strict.

## Build and validation

Run GitHub Actions workflow **Chime Android 16 GKI 6.12 port**. The script:

1. Checks out the exact AOSP Android 16 December 2026 GKI release tag and verifies its commit SHA.
2. Strictly checks and applies the SM6115/lime patch series.
3. Merges Android GKI configuration with the SM6115 bring-up fragment.
4. Builds Image.gz, the lime DTB and loadable modules.
5. Records the source commit, kernel release, config, module count and SHA-256
   manifest.

Any patch-application failure, missing required config, missing Image.gz, or
missing DTB fails the workflow. A successful workflow is compile evidence only.

## Audit of Redmi 9T changes in the crDroid 16.0 source

I reviewed the commits that explicitly name lime, chime, SM6115, Redmi 9T, or POCO M3, plus the related Bengal device-tree and config changes. This is a targeted device-history audit, not a line-by-line review of every generic 4.19 maintenance commit.

### Changes adapted to this 6.12 build

- [1bd286f](https://github.com/certier/android_kernel_xiaomi_chime/commit/1bd286fe6351f73486ce707be3a55e78be6fe8b6) adds Android FCM level 6 requirements. The build checks the required FCM symbols, including `USERFAULTFD`, `XFRM_MIGRATE`, `SONY_FF`, `CRYPTO_CHACHA20POLY1305`, `HAVE_MOVE_PMD`, `HAVE_MOVE_PUD`, and `TRACE_GPU_MEM`.
- [f62bb1d](https://github.com/certier/android_kernel_xiaomi_chime/commit/f62bb1d88b389155e3f8fa1ad152ad44455514da) enables `CPU_FREQ_STAT` because Android's KernelCpuSpeedReader needs `time_in_state`. The 6.12 fragment now enables it, and the build fails if it is absent.
- [3f39c72](https://github.com/certier/android_kernel_xiaomi_chime/commit/3f39c72089fd4b71e2df12a21a3058b42b6a467b) enables ST21NFC in the device config; [5589cd8](https://github.com/certier/android_kernel_xiaomi_chime/commit/5589cd890ba6559f6b302d53e5569b5ceec511c5) updates its driver and [aee8454](https://github.com/certier/android_kernel_xiaomi_chime/commit/aee84548d2bbec2297a344bcbdb001a645b36ffa) makes it tristate. The port carries that driver, adapts its I2C/GPIO interfaces to 6.12, removes the obsolete `.llseek` initializer, and verifies its built-in or module output.
- [3a73a61](https://github.com/certier/android_kernel_xiaomi_chime/commit/3a73a61b047d3f34437f5fd4d0c76b4391a323ee) enables Bluetooth for the device. The 6.12 fragment enables the QCA HCI UART path, and the DTS describes WCN3990 on UART3.

### Device commits reviewed but not cherry-picked

- [f1975b9](https://github.com/certier/android_kernel_xiaomi_chime/commit/f1975b90dde1a09b420886d6316460793de173df), [2fd239e](https://github.com/certier/android_kernel_xiaomi_chime/commit/2fd239e97c7e406afaa940f59a7246a25f71f8b4), and [dbc6978](https://github.com/certier/android_kernel_xiaomi_chime/commit/dbc697832aa604edde794c073c58086792eba800) modify the downstream Bengal DTS and vendor camera nodes, including the AUX lens fix. Their Qualcomm vendor bindings do not apply unchanged to the upstream SM6115 DTS. This port currently has a CAMSS controller description but no camera sensor/CCI bring-up, so camera is not supported yet.
- [79dcfbc](https://github.com/certier/android_kernel_xiaomi_chime/commit/79dcfbc730252b84885e863b02809679bda86c60) adds Bengal OPP data to the 4.19 vendor tree. This 6.12 DTS uses upstream SM6115 CPU/OPP definitions instead of copying those downstream tables.
- [2412f7d](https://github.com/certier/android_kernel_xiaomi_chime/commit/2412f7d6a9857d99ede185f60fe1ab13ae25bcbe) and [ad1c509](https://github.com/certier/android_kernel_xiaomi_chime/commit/ad1c509a66c2646b6e0c282a6caa0ba00bad947a) change the downstream GENI SPI and Xiaomi touchscreen stack. This port uses the 6.12 GENI SPI controller and the separate Novatek NT36xxx mainline driver; vendor gesture extensions are not included.
- [00024e9](https://github.com/certier/android_kernel_xiaomi_chime/commit/00024e903054bc4b6ac5cb216ee011797c2d5e24), [b5dcd8f](https://github.com/certier/android_kernel_xiaomi_chime/commit/b5dcd8f200df8f81a49d21da3ce6483b626ee8e8), and [a24a079](https://github.com/certier/android_kernel_xiaomi_chime/commit/a24a0794b8e48a36df766b77ee2a1feca7f52061) add vendor battery, charger, and backlight changes. They are not copied into this branch. The current port does not yet provide a validated Android battery/charger stack or verified charging control.
- [3c6ac3d](https://github.com/certier/android_kernel_xiaomi_chime/commit/3c6ac3d533b71e069dc4a44f17e8af8eaa1820b8), [60a0edf](https://github.com/certier/android_kernel_xiaomi_chime/commit/60a0edf134efd791676ea4f647ea3ba2fbe0f470), [d2afb02](https://github.com/certier/android_kernel_xiaomi_chime/commit/d2afb02df6801c3c3d1c669b3ce6a1e6689241bc), and [255ea39](https://github.com/certier/android_kernel_xiaomi_chime/commit/255ea397ccf0d57a04b2f9e54dd3ad88ca31bba1) import the old audio, display, camera, and KGSL driver stack. Those 4.19 techpacks cannot be transplanted wholesale to this upstream DRM/MSM GKI kernel. The Android HAL compatibility work remains open.
- Device-specific imports for USB, thermal, cpufreq, battery/power, firmware loading, UFS, ION, fingerprint, Xiaomi sysfs, and bootinfo (including [6a6575d](https://github.com/certier/android_kernel_xiaomi_chime/commit/6a6575de2015575fad633ee6b54426f611746366), [457d292](https://github.com/certier/android_kernel_xiaomi_chime/commit/457d2924655a02b8d3e385dba0e5b3121d9479ab), [615dff4](https://github.com/certier/android_kernel_xiaomi_chime/commit/615dff4e31f010c882145cb5ace3fff961b7fbf5), [d2a73e4](https://github.com/certier/android_kernel_xiaomi_chime/commit/d2a73e4c8c137f09a37b80f502c3efb46813cd28), [0e7b15f](https://github.com/certier/android_kernel_xiaomi_chime/commit/0e7b15f8f5206304a66381cffd539014ef819b28), and [a37589a](https://github.com/certier/android_kernel_xiaomi_chime/commit/a37589acb5664c43c52d3ba61bbec5992785ecca)) are vendor-specific 4.19 interfaces. They need individual ABI and HAL mapping before any can be called supported.
- [871df7a](https://github.com/certier/android_kernel_xiaomi_chime/commit/871df7a3f11b7a6b35ba272893a798cb282e9572) fixes KCFI typing in downstream `msm_isense_cdsp`, which this port does not use. [a23387f](https://github.com/certier/android_kernel_xiaomi_chime/commit/a23387f38db2bbfcdeb9b107c39b2311d4b25a54) fixes a callback in the downstream SDE/DSI techpack, also absent here. The Kona/RB5 coresight and camera changes are not lime board fixes.

The crDroid device tree confirms the existing Android contract: [BoardConfig.mk](https://github.com/crdroidandroid/android_device_xiaomi_chime/blob/16.0/BoardConfig.mk) uses an `Image.gz`, boot header v2, separate DTBO, and `TARGET_USES_ION=true`; [device.mk](https://github.com/crdroidandroid/android_device_xiaomi_chime/blob/16.0/device.mk) ships QTI display/gralloc, camera, audio, health, radio, Wi-Fi, and thermal HALs. This experimental branch instead builds Android common GKI with upstream DRM/MSM. It has not established compatibility with those vendor HALs; in particular, the KGSL/ION-based graphics path is a blocker until tested or replaced.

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
