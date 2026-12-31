# Talking to the watch

Everything here was tested on one watch: Havit M9030 Ultra, platform `AM13P`, firmware `0.0.3`. Other JieLi/SMA watches are probably close, but I can't promise it.

## Bluetooth

| What | Value |
|---|---|
| Advertised name | `M9030 ULTRA` |
| Service | `6E400001-B5A3-F393-E0A9-E50E24DCCA9E` (Nordic UART) |
| Write to | `6E400002-…` |
| Notifications from | `6E400003-…` |

There is no pairing code or key. The watch talks to one device at a time, so disconnect it from the phone app first.

## Packet

```
AB | flags | length (2) | crc (2) | cmd | key | keyflag | data…
```

- Numbers are big-endian. `length` and `crc` cover everything from `cmd` on.
- CRC is CRC-16/ARC: polynomial `0xA001` (reflected), start value 0.
- `flags`: `0x01` for a request. `0x10` set means "this is a reply", `0x20` set on a reply means "refused".
- When the watch sends you a request (no `0x10`), answer with flags `0x11` and the first three body bytes.
- A long packet from the watch arrives in several notifications. Join them by `length`.

## Commands

| Body (hex) | What it does |
|---|---|
| `03 02 20 FF FF FF FF` | Opens the session. Send it first and wait for the reply |
| `02 03 10` | Battery. The first data byte of the reply is the percentage |
| `04 02 00 <entity> <attribute> <text>` | Fills the music screen, see below |
| `04 01 00 7F …` | Notification: time (6 bytes: year - 2000, month, day, hour, minute, second), app id (32 bytes), title (32 bytes), text |
| `06 01 00 01` / `06 01 00 00` | Opens / closes the camera remote |
| `07 01 00 00 <size (4)> <offset (4)> <chunk>` | Uploads a watch face |

The watch only showed notifications that carried the id of an app it knows. That is why `masa.swift` has `com.whatsapp` in it. Notifications are off by default (`SAAT_BILDIRIM=1` turns them on).

### Music screen

| Entity, attribute | Text |
|---|---|
| `2, 0` / `2, 1` / `2, 2` / `2, 3` | artist / album / title / length in seconds |
| `0, 1` | `playing,rate,,elapsed`, for example `1,1.0,,42`. The watch keeps counting on its own |
| `0, 2` | volume, `0.50` |

Button presses come back as `04 02` with one data byte: 0 play, 1 pause, 2 play/pause, 3 next, 4 previous, 5 volume up, 6 volume down.

### Uploading a face

1. Open the session, then ask for the battery. The tools here refuse to upload under 8%.
2. Send the first chunk with offset 0. Up to 1018 bytes of the file per packet, written without response and split to the size CoreBluetooth allows.
3. The reply has a status in data byte 0 (0 is fine) and the next offset in data bytes 5 to 8. Send the chunk at that offset.
4. When the offset reaches the file size, the watch switches to the new face.

The new face replaces the custom face that was in that slot.

## Watch face file

Little-endian, except pixels.

```
header    u16 frame count | u8 element count | u8 version (2)
elements  20 bytes each
sizes     u32 per frame
frames    picture data
```

Element:

| Offset | Type | Meaning |
|---|---|---|
| 0 | u32 | where its first frame starts |
| 4 | u8 | index of its first frame in the size table |
| 5 | u8 | 0 |
| 6, 8 | u16, u16 | width, height |
| 10, 12 | u16, u16 | x, y |
| 14 | u8 | number of frames (10 for digits) |
| 15 | u8 | type, plus `0x80` if the frames have alpha |
| 16 | u8 | alignment (9 or 10 here) |
| 17 | u8 | 4 compressed, 0 raw |
| 18, 19 | i8, i8 | rotation centre for hands. For animations the first one is the frame time |

Types used here: 1 preview, 2 background, 3 / 4 / 5 hour, minute and second hand, 7 month, 8 day, 9 hour, 10 minute, 13 weekday, 14 steps, 15 pulse, `0x17` animation, `0x18` and `0x26` battery.

Pixels are RGB565, high byte first, with the alpha byte in front when there is one. Raw rows are padded to 4 bytes.

Compressed frames start with a row table of `4 × height` bytes: a u16 with the table size, then per row a u16 `row length × 32 + (offset >> 16)` and a u16 with the low half of the next row's offset. The last u16 is cut off. Each row is a list of runs:

- `0x80 | n`, one pixel: repeat it n times
- `n`, n pixels: copy them

A run is at most 127 pixels and never crosses a row. Limits I stay under: 24 elements, 256 frames, 960 KB (`0xF0000`).

## Making updates fast

The upload runs at roughly 10 KB per second in bigger files, so size is everything. My first status face was about 140 KB. The current one is 5 to 9 KB because it has:

- no clock digits (20 pictures) and no animation
- no preview picture
- a background only as big as the text
- text without anti-aliasing, so rows compress well
