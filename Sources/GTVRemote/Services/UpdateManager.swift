import AppKit
import Combine
import Sparkle

/// Manages Sparkle automatic update checks and user-initiated update prompts.
@MainActor
final class UpdateManager: NSObject, ObservableObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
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
            updaterDelegate: self,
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

    // MARK: - SPUUpdaterDelegate

    func updater(
        _ updater: SPUUpdater,
        userDidMake choice: SPUUserUpdateChoice,
        forUpdate updateItem: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        if choice == .install {
            dismissAllSheets()
        }
    }

    func updater(
        _ updater: SPUUpdater,
        shouldPostponeRelaunchForUpdate item: SUAppcastItem,
        untilInvokingBlock installHandler: @escaping () -> Void
    ) -> Bool {
        guard NSApp.windows.contains(where: { $0.attachedSheet != nil }) else {
            return false
        }

        dismissAllSheets()
        nonisolated(unsafe) let handler = installHandler
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 300_000_000)
            handler()
        }
        return true
    }

    func updaterWillRelaunchApplication(_ updater: SPUUpdater) {
        dismissAllSheets()
    }

    private func dismissAllSheets() {
        NotificationCenter.default.post(name: .dismissAllSheets, object: nil)
        for window in NSApp.windows {
            endAttachedSheets(on: window)
        }
    }

    private func endAttachedSheets(on window: NSWindow) {
        if let sheet = window.attachedSheet {
            endAttachedSheets(on: sheet)
            window.endSheet(sheet)
        }
    }

    // MARK: - SPUStandardUserDriverDelegate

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
