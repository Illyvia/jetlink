// Koala Motion v2 wire format, preserved for phoneimud compatibility.
import CryptoKit
import Foundation
import Security

enum SensorKind: String, Encodable {
  case accelerometer
  case gyroscope
}

struct WireSample: Encodable {
  let version = 2
  let type = "sample"
  let session: UUID
  let sensor: SensorKind
  let sequence: UInt64
  let timestamp: TimeInterval
  let x: Double
  let y: Double
  let z: Double
}

struct PhoneLocationFix: Encodable, Sendable {
  static let maxAge: TimeInterval = 2.5

  let timestamp: TimeInterval
  let unixTimestampMillis: Int64
  let latitude: Double
  let longitude: Double
  let horizontalAccuracy: Double
  let speed: Double?
  let bearingDeg: Double?
  let speedAccuracy: Double?
  let bearingAccuracy: Double?
}

struct WireLocation: Encodable {
  let version = 2
  let type = "location"
  let session: UUID
  let fix: PhoneLocationFix
}

struct ClockProbe: Decodable {
  let version: Int
  let type: String
  let session: UUID
  let challenge: UUID
  let acceptsLocation: Bool?
}

struct ClockReply: Encodable {
  let version = 2
  let type = "clockReply"
  let session: UUID
  let challenge: UUID
  let phoneReceived: TimeInterval
  let phoneSent: TimeInterval
}

struct MotionPacket {
  private let key: SymmetricKey

  init?(hexKey: String) {
    let hex = Array(hexKey.utf8)
    let digits = Array("0123456789abcdef".utf8)
    guard hex.count == 64 else { return nil }
    var bytes = Data()
    for index in stride(from: 0, to: hex.count, by: 2) {
      guard let high = digits.firstIndex(of: hex[index]),
        let low = digits.firstIndex(of: hex[index + 1])
      else { return nil }
      bytes.append(UInt8(high * 16 + low))
    }
    key = SymmetricKey(data: bytes)
  }

  func seal<T: Encodable>(_ packet: T, encoder: JSONEncoder) throws -> Data {
    let payload = try encoder.encode(packet)
    var message = Data(HMAC<SHA256>.authenticationCode(for: payload, using: key))
    message.append(payload)
    return message
  }

  func open(_ message: Data) -> Data? {
    guard (33...1400).contains(message.count) else { return nil }
    let payload = Data(message.dropFirst(32))
    guard HMAC<SHA256>.isValidAuthenticationCode(Data(message.prefix(32)), authenticating: payload, using: key)
    else { return nil }
    return payload
  }
}

@MainActor
enum MotionPairingKey {
  private static let query: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "com.koalapilot.jetlink.motion",
    kSecAttrAccount as String: "receiver-key",
  ]

  static func load() -> String {
    var attributes = query
    attributes[kSecReturnData as String] = true
    var item: CFTypeRef?
    guard SecItemCopyMatching(attributes as CFDictionary, &item) == errSecSuccess,
      let data = item as? Data
    else { return "" }
    return String(decoding: data, as: UTF8.self)
  }

  static func save(_ key: String) -> Bool {
    let values =
      [
        kSecValueData as String: Data(key.utf8),
        kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
      ] as [String: Any]
    let status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
    if status == errSecSuccess { return true }
    guard status == errSecItemNotFound else { return false }
    let item = query.merging(values) { _, value in value }
    return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
  }
}

struct CaptureMetrics {
  private(set) var count: UInt64 = 0
  private var firstTimestamp: TimeInterval?
  private var lastTimestamp: TimeInterval?
  private var intervals = 0

  mutating func record(timestamp: TimeInterval) -> UInt64 {
    let sequence = count
    count += 1
    guard timestamp.isFinite else { return sequence }
    if let lastTimestamp {
      guard timestamp > lastTimestamp else { return sequence }
      intervals += 1
    } else {
      firstTimestamp = timestamp
    }
    lastTimestamp = timestamp
    return sequence
  }

  mutating func takeRate() -> Double {
    defer {
      firstTimestamp = nil
      lastTimestamp = nil
      intervals = 0
    }
    guard let firstTimestamp, let lastTimestamp, lastTimestamp > firstTimestamp else { return 0 }
    return Double(intervals) / (lastTimestamp - firstTimestamp)
  }
}
