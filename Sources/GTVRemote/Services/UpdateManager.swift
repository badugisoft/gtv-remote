import AppKit
import Combine
import Sparkle

/// Manages Sparkle automatic update checks and user-initiated update prompts.
@MainActor
final class UpdateManager: NSObject, ObservableObject, SPUStandardUserDriverDelegate {
    static let shared = UpdateManager()

    @Published private(set) var canCheckForUpdates = false

    private var updaterController: SPUStandardUpdaterController?
    private var canCheckCancellable: AnyCancellable?

    private var updater: SPUUpdater? {
        updaterController?.updater
    }

    var automaticallyChecksForUpdates: Bool {
        get { updater?.automaticallyChecksForUpdates ?? true }
        set {
            objectWillChange.send()
            updater?.automaticallyChecksForUpdates = newValue
        }
    }

    var automaticallyDownloadsUpdates: Bool {
        get { updater?.automaticallyDownloadsUpdates ?? false }
        set {
            objectWillChange.send()
            updater?.automaticallyDownloadsUpdates = newValue
        }
    }

    private override init() {
        super.init()

        let isAppBundle = Bundle.main.bundleURL.pathExtension == "app"
        let isScreenshotMode = ProcessInfo.processInfo.arguments.contains { $0.hasPrefix("--screenshot-") }
        let controller = SPUStandardUpdaterController(
            startingUpdater: isAppBundle && !isScreenshotMode,
            updaterDelegate: nil,
            userDriverDelegate: self
        )
        self.updaterController = controller

        canCheckCancellable = controller.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: RunLoop.main)
            .sink { [weak self] canCheck in
                self?.canCheckForUpdates = canCheck
            }
    }

    func checkForUpdates() {
        NSApp.activate(ignoringOtherApps: true)
        updaterController?.checkForUpdates(nil)
    }

    nonisolated func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool,
        forUpdate update: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        Task { @MainActor in
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
