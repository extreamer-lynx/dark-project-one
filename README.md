# Dark Project RGB

A native macOS menu bar app for the Dark Project KD87A keyboard. Switch lighting effects from the menu bar and adjust color, speed, brightness, and direction live over USB.

## Quick start

You’ll need macOS 12 or later, Xcode or the Xcode Command Line Tools, and a wired USB connection. From the repository root, run:

```sh
./macos-keyboard-style/build.sh
open "macos-keyboard-style/build/Dark Project RGB.app"
```

The build produces a universal app for Apple Silicon and Intel Macs. The keyboard icon in the menu bar opens the **Effects** submenu and **Open Settings…**. Closing the settings window leaves the app in the menu bar. Choose **Quit Dark Project RGB** to exit.

## Lighting controls

The app reads the effect catalog and capabilities from the keyboard. Each effect shows the controls it supports. Changes apply as you edit them, with USB writes serialized and verified against the keyboard’s response. Reconnecting reloads the keyboard’s current settings.

| USB device | Status |
| --- | --- |
| `1a2c:1514` | Tested on a wired KD87A with 13 effects |
| `1a2c:1512` | Recognized from the Windows configuration. Hardware verification pending |

The tested keyboard reported **Wave**, **Static Color**, **Breathing**, **Heartbeat**, **Single Key**, **Fan**, **Stars**, **Spectrum**, **Plum Blossom**, **Shoot**, **Rotation**, **Ripple**, and **Saved Profile**. Saved Profile activates the current slot on the keyboard. The Windows interface template also lists MultiLayer and MultiZone, which the tested firmware did not advertise.

## Per-key RGB

On a KD87A-US with USB ID `1a2c:1514` running v45, choose **Per-Key RGB…** from the menu bar. Select any of the five slots and read it from the keyboard. Select a key in the 87-key layout to edit its color and intensity. Each slot keeps its own draft until you save or reload it.

**Save to Keyboard** writes the selected slot and verifies it by reading back all 440 bytes. It restores the previous active slot and lighting effect after a temporary switch. Use **Activate Slot** to display the saved profile on the keyboard.

## Firmware v45

Choose **Firmware Update…** from the menu bar and select the original KD87A Windows `update.exe`. The app reads its embedded image locally and verifies it against the known v45 image digest.

The firmware action requires USB device `1a2c:1514` on HID interface 3 and a readable firmware version older than v45. The confirmation shows the detected PID and version. The app checks both again immediately before requesting bootloader mode, follows re-enumeration on the same USB port, and reports completion after reading back v45. Keep the keyboard connected until this check finishes.

Image validation and all 583 image reports were tested offline. The macOS flashing path has yet to be exercised on physical hardware.

## USB diagnostics

On a wired KD87A-US with firmware v45, the menu bar menu shows whether the keyboard sends key states over its additional HID interface. Select the status to read it again. The check reads a firmware flag and leaves keyboard settings unchanged.

The app’s diagnostic command shows the reporting status, active effect, and effect catalog.

```sh
"macos-keyboard-style/build/Dark Project RGB.app/Contents/MacOS/DarkProjectRGB" --check-usb
```

## Project files

- [macOS implementation](macos-keyboard-style/README.md) describes the AppKit interface, live updates, and build.
- [KD87A protocol notes](docs/PROTOCOL.md) cover HID commands, effect capabilities, and hardware validation.
- [Windows firmware updater notes](docs/FIRMWARE-UPDATER.md) identify the bundled image and trace the update flow.
- [v45 firmware internals](docs/FIRMWARE-V45.md) cover startup, the keyboard matrix, HID handlers, and custom RGB profiles.

The build uses AppKit and IOKit from the macOS SDK.
