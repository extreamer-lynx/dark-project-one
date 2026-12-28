# KD87A Windows firmware updater

## What the update contains

The analyzed `KD87A-US/update.exe` is a 32-bit Windows program with one embedded keyboard application image. The transfer worker references that image directly in the executable’s `.rdata` section. Its fixed address and length are set at `0x402f54` and `0x402f71`.

| Field | Observed value |
| --- | --- |
| Image file offset | `0x1c7340` |
| Image virtual address | `0x5c8740` |
| Image length | `0x7f56` (32,598 bytes) |
| Image SHA-256 | `b038c741462f737e9e12ea5c65e1b324d855b93c776c88f7206403582cb09252` |
| Image identification string | `GK8911M-DP-PID1514-104K_H0000_V0045_231025112301` |
| USB device descriptor in the image | `1a2c:1514`, `bcdDevice 0x0045` |
| Firmware version displayed by the updater | `v45` |

The image begins with a Cortex-M-style vector table. The initial stack pointer is `0x20001ee8` and the Thumb reset vector is `0x00000189`. It contains the `USB Keyboard` product string, a configuration with four HID interfaces, and names of the built-in effects. These structures identify it as the keyboard’s normal operating firmware. The tag `231025112301` appears to encode a build timestamp of 2023-10-25 11:23:01. The timezone is unknown.

The updater finds the identification string by scanning backwards near the end of the image at `0x403fcd`. The USB descriptor at image offset `0x7694` independently confirms the target PID and version. The Windows application’s own version resource lists file version `1.0.0.1` and product version `0.0.26.0`.

## How the update runs

1. The Windows program discovers supported HID interfaces and reads the installed firmware version from the HID attributes. It compares the installed and packaged version strings to decide whether to display the up-to-date message.
2. The update worker at `0x402bb0` requests bootloader mode with a HID report whose payload begins with `ff ff 00`. It then waits for USB device `1a2c:1011`. In the earlier USB capture, the keyboard re-enumerated as `Keyboard Update`.
3. The worker sends bootloader commands `0xae`, `0xa4`, and `0xa3` in order. The interface displays **Erasing** around the `0xa3` step. The precise functions of `0xae` and `0xa4` remain unverified.
4. Command `0xa0` starts the image transfer and includes the total length and the first 48 image bytes. Continuation reports carry up to 56 image bytes. The worker sends 583 data reports for this image, including the initial report and the final 14-byte fragment.
5. After the transfer, the worker sends command `0xab` at `0x403214`. The host checks the HID I/O result. The observed success path confirms transport I/O. Flash readback, post-update version checks, and bootloader-side validation remain unverified.

The discovery table at `0x5d0698` includes normal-mode PIDs `1511`, `1512`, and `1514` on interface 3, plus bootloader PID `1011`. The traced worker has one image, whose USB descriptor and build tag both identify PID `1514`. Compatibility of that image with the other PIDs remains unverified.

## Scope and evidence

Determining the changes introduced by `v45` requires an earlier firmware image or a release changelog. The embedded image establishes the target and version for this package.

This was static analysis of `update.exe` with SHA-256 `0d516cb08b62b436b56fc4065dfd37d090ac3752d705016a0ac4e89dea4d2941`. Its PE resource tree was inspected with REA under evidence ID `ev_c0039a6984f2749b75c5c24d83c6ae0a30ac939a9973bb6d63f3af81a789caaa`. The firmware image is in the executable’s read-only data section. The large PNG resource contains Adobe image metadata. Hardware behavior during an actual flash remains untested.
