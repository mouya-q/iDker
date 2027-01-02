# iDroid HostLink panel protocol

This document records the HostLink records implemented by `host/fb-panel.c`, against the pinned iDroid source revision in `device/umi/sources.env`.

## Transport and framing

The native iDroid host opens a loopback TCP listener (default port `27042`). The Linux fbdev adapter connects to `127.0.0.1:27042`.

Records begin with a 16-byte header: four little-endian 32-bit words. Some records are followed by payload bytes. The panel client must consume each known payload completely before reading the next header; TCP does not preserve message boundaries.

## Server-to-panel records

| Magic | Header words | Trailing payload | Adapter behavior |
| --- | --- | --- | --- |
| `IDFB` | magic, width, height, sequence | width × height × 4 bytes RGBA | Validate dimensions and size, scale/convert and write to fbdev |
| `IDPW` | magic, on, refresh rate, brightness | none | Request fbdev unblank or powerdown |
| `IDCB` | magic, cursor width, cursor height, sequence | width × height × 4 bytes RGBA when present | Consume cursor image; cursor drawing is not implemented |
| `IDCP` | magic and cursor position fields | none | Consume and ignore cursor-position update |
| `IDCX` | magic, sequence, two reserved words | nine row-major float coefficients | Consume the color matrix; applying it to framebuffer pixels is not implemented |
| `IDTS` | magic and monotonic clock sample | none | Consume clock sample |
| `IDSR` | magic, sensor identifier, target interval | none | Consume sensor-rate update |
| `IDKL` | magic, keyboard slot, LED mask | none | Consume keyboard LED update |
| `IDGE` | magic and gamepad enable state | none | Consume gamepad configuration |
| `IDGC` | magic and gamepad color state | none | Consume gamepad color update |
| `IDGV` | magic and gamepad motor state | none | Consume gamepad motor update |
| `IDGL` | magic and gamepad light state | none | Consume gamepad light update |

The adapter rejects an unknown magic value and closes the connection. It does not guess whether an unknown record has a payload, because doing so could desynchronize the stream. When upstream adds a record, update the known-message table and consume its exact payload before enabling it.

## Panel-to-server input records

The adapter emits the 20-byte `IDTC` record:

| Offset | Field | Encoding |
| --- | --- | --- |
| 0 | magic | `IDTC` |
| 4 | finger/slot | u32 |
| 8 | phase | u32: 0 down, 1 move, 2 up, 3 cancel |
| 12 | x | f32 normalized to 0..1 |
| 16 | y | f32 normalized to 0..1 |

Coordinates are normalized from the selected evdev device's absolute axis range. Origin is top-left. The current implementation supports up to 16 multitouch slots, or a single-touch `BTN_TOUCH` device. It sends one record per changed contact at `SYN_REPORT`.

The adapter does not currently send `IDTM` host event timestamps. Upstream therefore timestamps touch events when they arrive; gesture velocity and multi-event timing may be less accurate than an Android-hosted client that supplies sample times.

## Current limitations

- The cursor image is consumed but not composed over the frame.
- Cursor position, color matrix, gamepad, keyboard LED and sensor records are consumed or ignored; only frame output, panel power and touch input are connected to Linux devices.
- Touch axis rotation, inversion and per-device calibration are not yet selected from a device profile.
- Framebuffer scanout, fbdev mode and touch mapping must be tested in standalone Linux. The Android runtime probe only confirms that nodes are visible under Android.
- The panel adapter is a CPU software blitter. It is not a DRM/KMS atomic renderer or a Vulkan/Adreno implementation.
