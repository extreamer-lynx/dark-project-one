# macOS implementation

[Build, use, and diagnose Dark Project RGB](../README.md).

| File | Role |
| --- | --- |
| [Sources/main.m](Sources/main.m) | Settings window, menu bar item, and state machine |
| [Sources/DarkProjectEffects.m](Sources/DarkProjectEffects.m) | Firmware effect names and supported controls |
| [Sources/DarkProjectProfileEditor.m](Sources/DarkProjectProfileEditor.m) | Physical keyboard layout, slot drafts, and per-key editing |
| [Sources/DarkProjectUSB.m](Sources/DarkProjectUSB.m) | USB HID discovery, reports, and readback |
| [Sources/DarkProjectFirmware.m](Sources/DarkProjectFirmware.m) | Firmware image validation, bootloader transfer, and version readback |
| [build.sh](build.sh) | Universal app bundle and local ad hoc signing |

The state machine reads the catalog and current effect when a keyboard connects. It queues control changes, sends them on a single USB queue, and treats a write as successful after readback. The next write uses the latest pending values. A new connection ID invalidates pending writes from the previous connection.

See the [HID protocol notes](../docs/PROTOCOL.md) for the report layout, capability flags, and hardware validation.
The [firmware updater notes](../docs/FIRMWARE-UPDATER.md) document the v45 image and the Windows transfer sequence.
