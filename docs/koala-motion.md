# Koala Motion in Jetlink

The iPhone app includes Koala Motion's 100 Hz accelerometer and gyroscope
capture, GPS fixes, authenticated v2 packets and receiver clock synchronization.
Settings > Koala Sensors > Koala Motion enables the stream and saves the
receiver's existing 64-character hexadecimal key in this app's Keychain.
The standalone Koala Motion app's Keychain is not shared with this app.
Streaming is off by default. Save Settings to enable it. Turning the toggle off
stops it immediately. Location permission is requested when enabled.

The app owns the stream across tab changes. Backgrounding stops the listener,
capture and location updates; foregrounding restores the configured service.
Jetlink must remain open and unlocked. The original worker serializes capture
and network callbacks, bounds pending IMU sends to two, drops stale samples,
and starts a new session on reconnection. GPS is sent only after the receiver
advertises location support. Coordinates and IMU axes remain unchanged; the
existing receiver performs mount rotation and conversion to specific force.

## USB integration

There are two independent streams on the same physical USB cable:

- Model inference uses Jetlink's existing transport without protocol changes.
- Motion uses the original loopback TCP listener at 127.0.0.1:8766, exposed
  through Apple's usbmuxd and iproxy. Frames have a two-byte big-endian length,
  a 32-byte HMAC-SHA256 tag, and the original v2 JSON body.

Use KoalaPilot's existing `phoneimud` with its USB profile (`transport: usb`,
`bind: 127.0.0.1`, `port: 8766`), existing pairing key file and calibrated
`phone_to_device` rotation. It starts its own iproxy forward to phone port
8766. Do not also launch a second proxy on that local port. Jetlink inference
may continue using the replay's local 15599 -> phone 5599 tunnel concurrently.
This direct USB channel does not require Personal Hotspot or Wi-Fi.

With Jetlink's normal USB network transport, motion still requires usbmuxd
and a separate 8766 forward on the host; it is not multiplexed into Jetlink's
inference protocol. This integration targets the existing Linux KoalaPilot
receiver, including the Pi when that receiver is installed there.

The current recorded-drive replay continues to use recorded sensor context.
It does not consume these live sensor packets. The Pi currently runs the
inference replay, not a complete KoalaPilot sensor/localization stack.

## Source and verification

`MotionStream.swift` and `WireSample.swift` were adapted from the local
KoalaPilot `tools/koala_motion/iphone/KoalaMotion` source. Original source file
hashes are in `koala-motion-source.json`. The capture, packet authentication,
clock exchange, GPS validity and USB framing logic are retained. Integration
adds app lifetime management, USB settings and permissions, and removes the
standalone stream's ownership of the global screen idle timer.
Pairing Keychain access is main-actor isolated for Swift 6 concurrency checks.

The existing KoalaPilot receiver's four USB tests and three publisher tests
pass locally. Dedicated macOS CI checks the Swift-generated IMU, GPS and clock
reply packets against Python's JSON/HMAC primitives, checks source formatting,
regenerates the Xcode project and compiles/links the app for arm64 iOS 26.1.

Build on macOS using `make -C ios project` followed by `make -C ios typecheck`
or `make -C ios build`. Installing a custom signed build is required; changing
this repository cannot update the upstream TestFlight app already on the phone.
Check both sensor rates, receiver responding, GPS permission/fix status, USB
disconnect/reconnect, background/resume and concurrent inference before using
the stream in localization. Sensor bandwidth and inference impact need a
physical run with the modified app.
