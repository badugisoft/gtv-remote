import Foundation
import ServiceManagement
import Combine

/// Controls where the app icon appears on macOS.
public enum AppDisplayMode: String, CaseIterable, Identifiable, Sendable {
    case both
    case menuBarOnly
    case dockOnly

    public var id: String { rawValue }

    public var showsInDock: Bool {
        self == .both || self == .dockOnly
    }

    public var showsInMenuBar: Bool {
        self == .both || self == .menuBarOnly
    }
}

/// Manages persistent app preferences such as display mode and launch at login.
@MainActor
public final class AppSettingsManager: ObservableObject {
    public static let shared = AppSettingsManager()

    private static let displayModeKey = "gtv_display_mode"
    private let userDefaults: UserDefaults

    @Published public var displayMode: AppDisplayMode {
        didSet {
            userDefaults.set(displayMode.rawValue, forKey: Self.displayModeKey)
        }
    }

    @Published public var launchAtLogin: Bool
    @Published public var launchAtLoginError: String?

    @Published public var debugLoggingEnabled: Bool {
        didSet {
            userDefaults.set(debugLoggingEnabled, forKey: DebugLogger.enabledKey)
            if debugLoggingEnabled {
                let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
                let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
                let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
                DebugLogger.shared.log("App", "Debug logging enabled. app=\(short) (\(build)), macOS=\(osVersion)")
            }
        }
    }

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        if let raw = userDefaults.string(forKey: Self.displayModeKey),
           let mode = AppDisplayMode(rawValue: raw) {
            self.displayMode = mode
        } else {
            self.displayMode = .both
        }
        let status = SMAppService.mainApp.status
        self.launchAtLogin = (status == .enabled || status == .requiresApproval)
        self.debugLoggingEnabled = userDefaults.bool(forKey: DebugLogger.enabledKey)
    }

    /// Updates the login item registration via `SMAppService.mainApp`.
    public func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = nil
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval {
                    try SMAppService.mainApp.unregister()
                }
            }
            refreshLaunchAtLoginStatus()
        } catch {
            refreshLaunchAtLoginStatus()
            launchAtLoginError = error.localizedDescription
        }
    }

    /// Re-reads the current `SMAppService.mainApp` status.
    public func refreshLaunchAtLoginStatus() {
        let status = SMAppService.mainApp.status
        launchAtLogin = (status == .enabled || status == .requiresApproval)
    }
}
