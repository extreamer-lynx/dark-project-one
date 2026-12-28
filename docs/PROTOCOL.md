# KD87A lighting protocol

The Windows executable `KD87A.exe` checks for PID `1514` on HID interface 3 at `0x419230`. Its configuration file, `config.xml`, specifies PID `1512` and interface 1. On macOS, IOKit locates the USB vendor-defined HID collection with a 520-byte feature report.

The Windows procedure at `0x419340` passes a 521-byte buffer to `HidD_SetFeature`. Its leading zero is the report ID. The macOS API takes report ID 0 separately and receives the 520-byte payload. For reads, the Windows procedure at `0x4194e0` sets bit `0x80` on the request command and then calls `HidD_GetFeature`.

| Command | Purpose |
| --- | --- |
| `0x81` | Read the 90-byte header. A little-endian 16-bit value at payload offset 80 gives the main effect count. |
| `0x83` | Read a 62-byte effect descriptor by index. The first two bytes are capability flags, followed by the effect name. Windows rebuilds its effect menu from these descriptors. |
| `0x04` / `0x84` | Write or read the active effect. |
| `0x05` / `0x85` | Write or read a nine-byte effect settings record. |

The first two bytes of the settings record store foreground and background brightness. In the third byte, bits 0–3 store speed (`0–4`) and bits 4–5 store direction (`0` from right, `1` from left, `2` from top, `3` from bottom). The app preserves fields you haven’t edited. Choosing a fixed color clears the effect’s automatic color bit.

## Capability flags

Effect descriptors contain a little-endian 16-bit capability mask followed by a null-terminated name. The Windows utility reads the catalog at runtime and replaces its generic menu template. The visibility checks for the effect controls are at `0x4178ad–0x417a3d`.

| Flag | Capability |
| --- | --- |
| `0x0002` | Automatic foreground color |
| `0x0004` | Foreground color controls |
| `0x0008` | Background color controls |
| `0x0010` | Saved custom profile selector |
| `0x0020` | Speed |
| `0x0040` | Foreground brightness |
| `0x0080` | Background brightness |
| `0x0100` | Horizontal directions |
| `0x0200` | Vertical directions |
| `0x0400` | Clockwise and counterclockwise controls in the Windows UI. Their write encoding was not verified. |

The lighting write handler is at `0x41a5be`, and the mode write handler is at `0x41a703`. The Windows UI encodes speed and brightness at `0x418180` and cardinal directions at `0x418250`. Brightness controls accept values from 0 to 127. Some stored defaults exceed that range, so the app clamps the display and preserves the stored value when editing another field.

## Verified on hardware

The wired `1a2c:1514` keyboard reported the following mode IDs in response to its catalog query.

| IDs | Firmware names in ID order |
| --- | --- |
| `00–03` | `wave`, `const`, `breathe`, `heartrate` |
| `04–07` | `point`, `winnower`, `stars`, `spectrum` |
| `08–0c` | `plumflower`, `shoot`, `ambilight roate`, `ripple`, `custom` |

Readback confirmed switching all 13 modes and changing Wave to speed 2, direction from top, and foreground brightness 73. The test restored the starting mode and settings. The Windows template also lists MultiLayer and MultiZone, but this device did not advertise those effects. The `1a2c:1512` model remains unverified on hardware.
