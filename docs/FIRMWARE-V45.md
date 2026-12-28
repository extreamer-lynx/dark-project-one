# KD87A v45 application firmware

This analysis covers the 32,598-byte `GK8911M-DP-PID1514-104K_H0000_V0045_231025112301` image embedded in the Windows updater. Its SHA-256 is `b038c741462f737e9e12ea5c65e1b324d855b93c776c88f7206403582cb09252`. The [updater analysis](FIRMWARE-UPDATER.md) documents where to find it. Unless specified otherwise, the offsets below are relative to the start of the firmware image. Thumb function offsets omit the low state bit stored in pointers.

## Startup and keyboard scanning

The vector table sets the initial stack pointer to `0x20001ee8` and selects the Thumb reset handler at `0x0188`. The reset handler enters the runtime startup at `0x00c0`. Its initialization table at `0x7e94` has two entries.

| Routine | Initialization |
| --- | --- |
| `0x01f8` | Expands 112 bytes at `0x7eb4` into 696 bytes at SRAM address `0x20000000`. The stream combines literals, zero runs, and short backreferences. |
| `0x109e` | Zeroes 7,216 bytes of SRAM starting at `0x200002b8`. |

The runtime then branches to the application entry at `0x56a0`. That routine initializes application components through `0x2e58` and loops through task and event processing.

The scan path at `0x1fe8` iterates six GPIO drive entries and 21 input entries. It packs the sampled positions into a bitmap and passes it through a stability filter at `0x3d5a`. The callback at `0x27dc` maps the changed position through the 126-entry table at `0x7a38` and then through the 16-bit key-code table at `0x774c`. Sixteen matrix positions map to the unused logical index `0x6e`. Positions 126 and 127 are handled separately. These counts describe the firmware’s scan layout and logical address space.

For example, matrix position 0 maps to logical index 0 and HID key code `0x29` (Escape). Position 1 maps to the unused index. Positions 2–13 map to codes `0x3a–0x45` (F1–F12).

## USB interfaces

The device descriptor at `0x7694` gives vendor `1a2c`, product `1514`, and device version `0x0045`. The configuration descriptor at `0x7d58` advertises four HID interfaces.

| Interface | Report descriptor | Interrupt endpoints | Report contents |
| --- | --- | --- | --- |
| 0 | `0x7c4c` | `81` IN | Keyboard, 8-byte Input and 1-byte Output |
| 1 | `0x7c8c` | `82` IN | Mouse, 4-byte Input |
| 2 | `0x7cc0` | `83` IN | Report IDs 1–4 for the keyboard bitmap, consumer keys, system controls, and vendor data |
| 3 | `0x7d2d` | `84` IN, `04` OUT | Vendor page `ff00`, usage 2. Unnumbered 64-byte Input and Output reports, plus a 520-byte Feature report |

## Lighting command handler

The application Feature report dispatcher at `0x585c` reads this header.

| Byte offset | Field |
| --- | --- |
| 0–3 | Little-endian data offset |
| 4–5 | Little-endian requested length |
| 6 | Command, with bit 7 set for a read |
| 7 | Index |
| 8 onward | Data |

| Command | Branch | Firmware behavior |
| --- | --- | --- |
| `81` | `0x58be` | Returns the device information. The payload contains LE16 fields for version `0x0045` at offset 76, one effects bank at 78, 13 effects at 80, and five custom slots at 82. |
| `83` | `0x5900` | Reads a name and capability flags from the effect table. |
| `04 / 84` | `0x59a0` | Sets or reads the mode in the selected bank. The mode selector accepts IDs 0–12. |
| `05 / 85` | `0x5958` | Writes or reads a nine-byte effect settings record. The header index is divided by 13 to select the bank and the remainder selects the effect. |
| `07 / 87` | `0x59d4` | Writes or reads the custom color data. |
| `08 / 88` | `0x5a32` | Sets or reads the active custom slot. The firmware advertises slots 0–4. |

The [lighting protocol notes](PROTOCOL.md) describe settings bytes and the prior hardware readback tests.

## Effects and default colors

The 13 entries at `0x750c` each contain a Thumb handler pointer, an ASCII name pointer, and a metadata word. The firmware exposes the low 12 bits of that word as capability flags. Bits 12–15 select a default color from the palette at `0x7714`, as seen at `0x193c`.

| ID | Firmware name | Handler | Advertised flags |
| --- | --- | --- | --- |
| `00` | `wave` | `0x4234` | `0x0361` |
| `01` | `const` | `0x450c` | `0x0045` |
| `02` | `breathe` | `0x4320` | `0x0067` |
| `03` | `heartrate` | `0x47f0` | `0x0067` |
| `04` | `point` | `0x4b74` | `0x0067` |
| `05` | `winnower` | `0x4f00` | `0x0263` |
| `06` | `stars` | `0x4e0c` | `0x0067` |
| `07` | `spectrum` | `0x4d98` | `0x0063` |
| `08` | `plumflower` | `0x4aac` | `0x0067` |
| `09` | `shoot` | `0x4bf0` | `0x0067` |
| `0a` | `ambilight roate` | `0x4110` | `0x0263` |
| `0b` | `ripple` | `0x43f8` | `0x0067` |
| `0c` | `custom` | `0x4594` | `0x0016` |

Shoot uses palette entry 1 (orange), and Ripple uses entry 7 (white). The other entries carry palette index 0 (red). These are the compiled default palette selections. Stored profiles or effect settings determine the runtime colors.

The defaults builder at `0x1914` initializes the 13 effect records with foreground brightness `0xd4`, background brightness `0xff`, and speed index 4. It sets settings bit 7 from capability flag `0x0002`. These bytes explain the brightness values above 127 seen in the protocol captures.

Wave reads its per-tick phase increment from a table at `0x7667`. Speed indices 0–4 map to increments 1, 3, 5, 7, and 10. Settings bits 4 and 5 feed the phase sign and axis selection. The renderer traverses a 6×22 logical LED-coordinate table at `0x7308`, separate from the 6×21 GPIO scan matrix.

## Custom profiles

Each slot contains 440 bytes of color data, or 110 four-byte records in logical LED order. Each record is `[R, G, B, intensity]`. The Static Color handler at `0x4524–0x454c` fills this same representation from the configured RGB and sets intensity to 255. The common renderer at `0x1afc` scales each channel using `(channel × intensity × global brightness) >> 16`.

The custom data read command `0x87` selects the slot from byte 7 of the report. The write command `0x07` uses the active slot set by `0x08`. The first four bytes specify the byte offset into the profile. The persistent storage handler uses a 444-byte slot stride. Selecting a slot also starts the Custom renderer, so saving an inactive slot restores both the previous slot and the previous effect.

The per-key editor maps all 87 physical ANSI TKL keys to unique LED records. The mapping was cross-checked against the vendor's physical layout, the firmware scan-to-key-code lookup, and the reactive Point effect. The scan path at `0x27dc` carries the logical index in the event, which reaches the Point handler at `0x4bc0` and addresses the four-byte LED record directly. The [editor's key table](../macos-keyboard-style/Sources/DarkProjectProfileEditor.m) records the resulting map.

Hardware testing on `1a2c:1514` v45 read all five slots and verified a write to slot 5. The visual check confirmed Escape (`00`), Q (`26`), Enter (`46`), Space (`62`), Fn (`65`), and Up Arrow (`59`). The test restored the original data, active slot, and effect.

## Evidence and scope

The notes combine a byte-level descriptor parse, forced-Thumb disassembly of the extracted image, and offline reconstruction of the initialized SRAM data. Function names are descriptive labels assigned during analysis. The examination covers the keyboard application. The separately enumerated USB bootloader and changes relative to older firmware remain outside this analysis.
