import SwiftUI

/// App-owned sensor service. Its lifetime does not depend on the selected tab.
@MainActor
final class KoalaMotion: ObservableObject {
  let stream = MotionStream()
  @Published private(set) var enabled: Bool
  @Published private(set) var error: String?
  private var active = false
  private let defaults = UserDefaults.standard

  init() {
    enabled = UserDefaults.standard.bool(forKey: "koalaMotionEnabled")
  }

  func configure(enabled: Bool, key: String) {
    let key = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if enabled {
      guard MotionPacket(hexKey: key) != nil else {
        error = "Enter the receiver's 64-character hexadecimal pairing key."
        return
      }
      guard MotionPairingKey.save(key) else {
        error = "Could not save the pairing key in Keychain."
        return
      }
    }
    error = nil
    self.enabled = enabled
    defaults.set(enabled, forKey: "koalaMotionEnabled")
    apply()
  }

  func setActive(_ active: Bool) {
    self.active = active
    apply()
  }

  private func apply() {
    let endpoint =
      enabled && active
      ? ReceiverEndpoint(transport: .usb, host: "", port: "", pairingKey: MotionPairingKey.load())
      : nil
    if enabled && active && endpoint == nil {
      error = "Pairing key unavailable. Save the receiver key again."
    }
    stream.setReceiver(endpoint)
  }
}

struct KoalaMotionSettings: View {
  @ObservedObject var motion: KoalaMotion
  @ObservedObject var stream: MotionStream
  @State private var key = ""
  @State private var enabled = false

  init(motion: KoalaMotion) {
    self.motion = motion
    self.stream = motion.stream
  }

  var body: some View {
    Form {
      Section {
        Toggle("Send Motion and GPS over USB", isOn: $enabled)
          .onChange(of: enabled) { _, value in
            if !value { motion.configure(enabled: false, key: "") }
          }
        SecureField("Receiver pairing key", text: $key)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
        Button("Save Settings") { motion.configure(enabled: enabled, key: key) }
        if let error = motion.error { Text(error).foregroundStyle(.red) }
      } footer: {
        Text("Use the same pairing key as KoalaPilot's phone IMU receiver. Keep Jetlink open. USB motion and model inference share the cable.")
      }
      Section("Sensor Stream") {
        LabeledContent("Status", value: motion.enabled ? stream.state.status.rawValue : "Off")
        LabeledContent("Receiver", value: stream.state.receiverResponding ? "Responding" : "Waiting for reply")
        LabeledContent("Accelerometer", value: stream.state.accelerometerRate.formatted(.number.precision(.fractionLength(1))) + " Hz")
        LabeledContent("Gyroscope", value: stream.state.gyroscopeRate.formatted(.number.precision(.fractionLength(1))) + " Hz")
        LabeledContent("GPS", value: stream.locationStatus)
        LabeledContent("Send drops", value: String(stream.state.droppedCount))
        LabeledContent("Stale samples", value: String(stream.state.staleCount))
        if let error = stream.state.lastError { Text(error).foregroundStyle(.red) }
      }
    }
    .navigationTitle("Koala Motion")
    .onAppear {
      enabled = motion.enabled
      key = MotionPairingKey.load()
    }
  }
}
