import Foundation

// Public test key only. Never use this key for a device pairing.
let packet = MotionPacket(hexKey: String(repeating: "ab", count: 32))!
let encoder = JSONEncoder()
let session = UUID(uuidString: "12345678-1234-1234-1234-123456789abc")!
let challenge = UUID(uuidString: "87654321-4321-4321-4321-cba987654321")!
let sample = WireSample(session: session, sensor: .accelerometer, sequence: 42,
                        timestamp: 100.25, x: 0, y: -1, z: 0.125)
let location = WireLocation(session: session, fix: PhoneLocationFix(
  timestamp: 100.25, unixTimestampMillis: 1_800_000_000_000,
  latitude: 37, longitude: -122, horizontalAccuracy: 3,
  speed: 10, bearingDeg: 90, speedAccuracy: 0.5, bearingAccuracy: 2))
let reply = ClockReply(session: session, challenge: challenge,
                       phoneReceived: 100.26, phoneSent: 100.27)
func frame<T: Encodable>(_ value: T) throws -> String {
  let data = try packet.seal(value, encoder: encoder)
  precondition(packet.open(data) != nil)
  var corrupt = data
  corrupt[0] ^= 1
  precondition(packet.open(corrupt) == nil)
  return (Data([UInt8(data.count >> 8), UInt8(data.count & 255)]) + data).base64EncodedString()
}
let output = try ["sample": frame(sample), "location": frame(location), "clockReply": frame(reply)]
print(String(decoding: try JSONEncoder().encode(output), as: UTF8.self))
