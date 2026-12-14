import SwiftUI
import AppKit
import Combine

extension Notification.Name {
    static let openGeneralSettings = Notification.Name("GTVRemoteOpenGeneralSettings")
    static let dismissAllSheets = Notification.Name("GTVRemoteDismissAllSheets")
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem?
    var window: NSWindow?
    private var settingsWindow: NSWindow?
    let viewModel = RemoteViewModel()
    private var keyboardMonitor: KeyboardMonitor?
    private var displayModeCancellable: AnyCancellable?
    private var languageCancellable: AnyCancellable?
    private var openSettingsObserver: NSObjectProtocol?

    func applicationWillFinishLaunching(_ notification: Notification) {
        applyDisplayMode(AppSettingsManager.shared.displayMode)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setbuf(stdout, nil)
        setbuf(stderr, nil)
        print("[GTVRemoteApp] Application launched.")
        _ = UpdateManager.shared

        // Ensure dock icon is always explicitly set to our AppIcon
        if let iconImage = NSImage(named: "AppIcon") ?? (Bundle.main.path(forResource: "AppIcon", ofType: "icns").flatMap { NSImage(contentsOfFile: $0) }) {
            NSApp.applicationIconImage = iconImage
        }

        setupMainMenu()
        applyDisplayMode(AppSettingsManager.shared.displayMode)
        displayModeCancellable = AppSettingsManager.shared.$displayMode
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] mode in
                self?.applyDisplayMode(mode)
            }
        setupMainWindow()
        self.keyboardMonitor = KeyboardMonitor(viewModel: viewModel, mainWindow: window)
        languageCancellable = LocalizationManager.shared.$currentLanguage
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.settingsWindow?.title = L10n.generalSettingsTitle
            }
        openSettingsObserver = NotificationCenter.default.addObserver(
            forName: .openGeneralSettings,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.openSettingsWindow()
            }
        }

        if !AppSettingsManager.shared.displayMode.showsInDock {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                self?.showMainWindow()
            }
        }
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // 1. App Menu (GTV Remote)
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About GTV Remote", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(withTitle: L10n.checkForUpdates, action: #selector(checkForUpdatesMenuItem), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Settings...", action: #selector(openSettingsMenuItem), keyEquivalent: ",")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Hide GTV Remote", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = NSMenuItem(title: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthers)
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Quit GTV Remote", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // 2. Edit Menu (Crucial for TextField Copy/Paste/Cut/SelectAll/Undo)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(redo)
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // 3. Window Menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func setupMainWindow() {
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "GTV Remote"
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.contentView = NSHostingView(rootView: RemoteControlView(viewModel: viewModel))
        win.center()
        self.window = win

        showMainWindow()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false // Keep background app running even when window is closed
    }

    private func applyDisplayMode(_ mode: AppDisplayMode) {
        let policy: NSApplication.ActivationPolicy = mode.showsInDock ? .regular : .accessory
        let changed = NSApp.activationPolicy() != policy
        NSApp.setActivationPolicy(policy)
        if changed && policy == .regular {
            NSApp.activate(ignoringOtherApps: true)
        }

        if mode.showsInMenuBar {
            setupStatusItem()
        } else if let item = self.statusItem {
            NSStatusBar.system.removeStatusItem(item)
            self.statusItem = nil
        }
    }

    private func setupStatusItem() {
        guard self.statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = makeMenuBarRemoteIcon()
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(statusItemClicked)
            button.sendAction(on: [.leftMouseUp])
            button.toolTip = "GTV Remote"
        }
        self.statusItem = item
    }

    @objc func checkForUpdatesMenuItem() {
        UpdateManager.shared.checkForUpdates()
    }

    @objc func openSettingsMenuItem() {
        openSettingsWindow()
    }

    func openSettingsWindow() {
        AppSettingsManager.shared.refreshLaunchAtLoginStatus()

        if let win = settingsWindow {
            win.title = L10n.generalSettingsTitle
            if win.isMiniaturized {
                win.deminiaturize(nil)
            }
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 480),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        win.title = L10n.generalSettingsTitle
        win.isReleasedWhenClosed = false
        win.delegate = self

        let hostingController = NSHostingController(
            rootView: GeneralSettingsView(
                viewModel: viewModel,
                onClose: { [weak self] in
                    self?.settingsWindow?.orderOut(nil)
                }
            )
        )
        hostingController.sizingOptions = .preferredContentSize
        win.contentViewController = hostingController
        win.center()

        self.settingsWindow = win
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func statusItemClicked() {
        showMainWindow()
    }

    func showMainWindow() {
        guard let win = self.window else { return }
        if win.isMiniaturized {
            win.deminiaturize(nil)
        }
        win.orderFrontRegardless()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        // Hide window (orderOut) instead of destroying on close/Cmd+W
        sender.orderOut(nil)
        return false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if AppSettingsManager.shared.displayMode.showsInDock {
            showMainWindow()
        } else {
            if NSApp.activationPolicy() != .accessory {
                NSApp.setActivationPolicy(.accessory)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
                guard let self else { return }
                if NSApp.activationPolicy() != .accessory {
                    NSApp.setActivationPolicy(.accessory)
                }
                self.showMainWindow()
            }
        }
        return false // Prevent default macOS new window creation
    }
}

@main
@MainActor
enum Main {
    private static var appDelegate: AppDelegate?

    static func main() {
        if let bundleID = Bundle.main.bundleIdentifier {
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .filter { $0 != NSRunningApplication.current }
            if let existing = others.first {
                existing.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
                return
            }
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        self.appDelegate = delegate
        app.delegate = delegate
        app.run()
    }
}

/// 45-degree tilted Google TV remote template icon for macOS status bar
private func makeMenuBarRemoteIcon() -> NSImage {
    let size = NSSize(width: 18, height: 18)
    let img = NSImage(size: size, flipped: false) { rect in
        guard let ctx = NSGraphicsContext.current?.cgContext else { return false }

        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        ctx.saveGState()
        ctx.translateBy(x: 9, y: 9)
        ctx.rotate(by: CGFloat.pi / 4.0) // 45-degree rotation

        // Remote body (capsule rounded rectangle)
        let bodyWidth: CGFloat = 7.6
        let bodyHeight: CGFloat = 16.0
        let bodyRect = CGRect(x: -bodyWidth/2, y: -bodyHeight/2, width: bodyWidth, height: bodyHeight)
        let bodyRadius: CGFloat = bodyWidth / 2.0

        let bodyPath = CGPath(roundedRect: bodyRect, cornerWidth: bodyRadius, cornerHeight: bodyRadius, transform: nil)

        ctx.setFillColor(NSColor.black.cgColor)
        ctx.addPath(bodyPath)
        ctx.fillPath()

        // Button cutout details (clear blend mode)
        ctx.setBlendMode(.clear)

        // 1. D-Pad upper circular ring
        let dpadRadius: CGFloat = 2.4
        let dpadCenter = CGPoint(x: 0, y: 3.0)
        ctx.addArc(center: dpadCenter, radius: dpadRadius, startAngle: 0, endAngle: CGFloat.pi * 2, clockwise: false)
        ctx.setLineWidth(0.8)
        ctx.strokePath()

        // 2. D-Pad center dot (OK)
        ctx.addArc(center: dpadCenter, radius: 0.8, startAngle: 0, endAngle: CGFloat.pi * 2, clockwise: false)
        ctx.fillPath()

        // 3. Middle buttons (Back, Home)
        let dotRadius: CGFloat = 0.7
        ctx.addArc(center: CGPoint(x: -1.4, y: -0.7), radius: dotRadius, startAngle: 0, endAngle: CGFloat.pi * 2, clockwise: false)
        ctx.fillPath()
        ctx.addArc(center: CGPoint(x: 1.4, y: -0.7), radius: dotRadius, startAngle: 0, endAngle: CGFloat.pi * 2, clockwise: false)
        ctx.fillPath()

        // 4. Bottom buttons (Assistant, Mute)
        ctx.addArc(center: CGPoint(x: -1.4, y: -2.8), radius: dotRadius, startAngle: 0, endAngle: CGFloat.pi * 2, clockwise: false)
        ctx.fillPath()
        ctx.addArc(center: CGPoint(x: 1.4, y: -2.8), radius: dotRadius, startAngle: 0, endAngle: CGFloat.pi * 2, clockwise: false)
        ctx.fillPath()

        // 5. Lowest power button (pill shape)
        let powerRect = CGRect(x: -1.2, y: -5.3, width: 2.4, height: 1.1)
        let powerPath = CGPath(roundedRect: powerRect, cornerWidth: 0.55, cornerHeight: 0.55, transform: nil)
        ctx.addPath(powerPath)
        ctx.fillPath()

        ctx.restoreGState()
        return true
    }
    img.isTemplate = true
    return img
}
