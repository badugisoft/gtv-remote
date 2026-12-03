import Foundation
import CryptoKit

/// Opt-in file logger for connection and pairing diagnostics.
/// Writes to `~/Library/Logs/GTVRemote/connection.log` only when enabled.
public final class DebugLogger: @unchecked Sendable {
    public static let shared = DebugLogger()
    public static let enabledKey = "gtv_debug_logging_enabled"

    public let logURL: URL
    private let queue = DispatchQueue(label: "com.badugisoft.gtvremote.debuglog")
    private let maxBytes = 5 * 1024 * 1024

    public var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: Self.enabledKey)
    }

    private init() {
        let libraryDir = FileManager.default.urls(
            for: .libraryDirectory, in: .userDomainMask
        ).first!
        let logDir = libraryDir
            .appendingPathComponent("Logs", isDirectory: true)
            .appendingPathComponent("GTVRemote", isDirectory: true)
        self.logURL = logDir.appendingPathComponent("connection.log")
    }

    public func log(_ category: String, _ message: String) {
        guard isEnabled else { return }

        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let timestamp = formatter.string(from: Date())
        let line = "\(timestamp) [\(category)] \(message)\n"
        print(line, terminator: "")

        guard let data = line.data(using: .utf8) else { return }
        let url = self.logURL
        let maxBytes = self.maxBytes

        queue.async {
            let fm = FileManager.default
            let dirURL = url.deletingLastPathComponent()
            if !fm.fileExists(atPath: dirURL.path) {
                try? fm.createDirectory(at: dirURL, withIntermediateDirectories: true)
            }

            if let attrs = try? fm.attributesOfItem(atPath: url.path),
               let size = attrs[.size] as? NSNumber,
               size.intValue > maxBytes {
                let backupURL = dirURL.appendingPathComponent("connection.log.1")
                try? fm.removeItem(at: backupURL)
                try? fm.moveItem(at: url, to: backupURL)
            }

            if fm.fileExists(atPath: url.path) {
                if let handle = try? FileHandle(forWritingTo: url) {
                    defer { try? handle.close() }
                    _ = try? handle.seekToEnd()
                    try? handle.write(contentsOf: data)
                }
            } else {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    public static func sha256Hex(_ data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02X", $0) }.joined()
    }
}
