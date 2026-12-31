# What I know about the watch, and where I'm stuck

The goal: run my own code on the watch, not only draw faces for it. **I haven't managed that.** If you know this family of chips, [open an issue](https://github.com/mustafayusufaksoy/jieli-desk-watch/issues), even a small hint helps.

## Known

| | |
|---|---|
| Model | Havit M9030 Ultra, round 466 × 466 screen |
| Platform reported by the watch | `AM13P`, `AM13P_V003` |
| Firmware | `0.0.3` |
| Chip maker | JieLi |
| Phone app | HAVE FIT II, built on the SMA platform |

## Not known

- **The exact chip.** My best guess is JL7013A6. I have not confirmed it and I haven't opened the case.
- Whether the bootloader accepts unsigned firmware.
- Whether there is a recovery path if a flash goes wrong.

## Tried

| What | Result |
|---|---|
| Looking for a public firmware file for this model | Found none |
| Firmware update in the phone app | "You have the latest version", so there was no file to look at |
| Looking for firmware inside the phone app | Only fonts |
| Looking for a way to read the firmware back over Bluetooth | Found none, the update path I know of only writes |

## Next idea

Open the case, find the USB pads, start the chip in its UBOOT mode and read the flash over a cable with [jl-uboot-tool](https://github.com/kagaimiq/jl-uboot-tool). I don't know if that tool supports this chip.

## What would help

- Have you dumped or flashed a JL701N / JL7013 watch? How did you get into UBOOT mode?
- Do you have a photo of the board of an M9030 Ultra or another `AM13` watch?
- Is there an SDK that builds for this chip?
- Do you have a firmware file you are allowed to share?

Please don't post leaked SDKs or files you have no right to share.
