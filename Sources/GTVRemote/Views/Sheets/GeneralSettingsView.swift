import SwiftUI
import AppKit

/// Sheet for general app settings: Dock/Menu Bar visibility, Launch at Login, and Updates.
struct GeneralSettingsView: View {
    @ObservedObject var viewModel: RemoteViewModel
    @ObservedObject private var settings = AppSettingsManager.shared
    @ObservedObject private var updateManager = UpdateManager.shared
    @ObservedObject private var loc = LocalizationManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var showResetPairingConfirm = false

    private var appVersion: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text(L10n.generalSettingsTitle)
                    .font(.headline)
                Spacer()
                Button(L10n.done) { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider()

            VStack(alignment: .leading, spacing: 16) {
                // Display Mode
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.displayModeLabel)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.secondary)

                    Picker("", selection: $settings.displayMode) {
                        Text(L10n.displayModeBoth).tag(AppDisplayMode.both)
                        Text(L10n.displayModeMenuBarOnly).tag(AppDisplayMode.menuBarOnly)
                        Text(L10n.displayModeDockOnly).tag(AppDisplayMode.dockOnly)
                    }
                    .labelsHidden()
                    .pickerStyle(.radioGroup)
                }

                Divider()

                // Language
                HStack {
                    Text(L10n.languageLabel)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.secondary)
                    Spacer()
                    Picker("", selection: Binding(
                        get: { loc.currentLanguage },
                        set: { loc.setLanguage($0) }
                    )) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }

                Divider()

                // Launch at Login
                VStack(alignment: .leading, spacing: 6) {
                    Toggle(
                        L10n.launchAtLoginLabel,
                        isOn: Binding(
                            get: { settings.launchAtLogin },
                            set: { settings.setLaunchAtLogin($0) }
                        )
                    )
                    .toggleStyle(.switch)
                    .font(.system(size: 13, weight: .medium))

                    Text(L10n.launchAtLoginDesc)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if let error = settings.launchAtLoginError {
                        Text(error)
                            .font(.system(size: 11))
                            .foregroundColor(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Divider()

                // Updates
                VStack(alignment: .leading, spacing: 10) {
                    Text(L10n.updatesLabel)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.secondary)

                    HStack {
                        Text("\(L10n.versionLabel) \(appVersion)")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                        Spacer()
                        Button(L10n.checkForUpdates) {
                            updateManager.checkForUpdates()
                        }
                        .controlSize(.small)
                        .disabled(!updateManager.canCheckForUpdates)
                    }

                    Toggle(
                        L10n.automaticallyChecksForUpdates,
                        isOn: Binding(
                            get: { updateManager.automaticallyChecksForUpdates },
                            set: { updateManager.automaticallyChecksForUpdates = $0 }
                        )
                    )
                    .toggleStyle(.switch)
                    .font(.system(size: 13, weight: .medium))

                    Toggle(
                        L10n.automaticallyDownloadsUpdates,
                        isOn: Binding(
                            get: { updateManager.automaticallyDownloadsUpdates },
                            set: { updateManager.automaticallyDownloadsUpdates = $0 }
                        )
                    )
                    .toggleStyle(.switch)
                    .font(.system(size: 13, weight: .medium))
                    .disabled(!updateManager.automaticallyChecksForUpdates)
                }

                Divider()

                // Diagnostics
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.diagnosticsLabel)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.secondary)

                    Toggle(L10n.debugLoggingLabel, isOn: $settings.debugLoggingEnabled)
                        .toggleStyle(.switch)
                        .font(.system(size: 13, weight: .medium))

                    Text(L10n.debugLoggingDesc)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    let logURL = DebugLogger.shared.logURL
                    let logDirURL = logURL.deletingLastPathComponent()
                    let logExists = FileManager.default.fileExists(atPath: logURL.path)
                    let dirExists = FileManager.default.fileExists(atPath: logDirURL.path)

                    HStack {
                        Button(L10n.showLogFile) {
                            if FileManager.default.fileExists(atPath: logURL.path) {
                                NSWorkspace.shared.activateFileViewerSelecting([logURL])
                            } else if FileManager.default.fileExists(atPath: logDirURL.path) {
                                NSWorkspace.shared.open(logDirURL)
                            }
                        }
                        .controlSize(.small)
                        .disabled(!logExists && !dirExists)

                        Spacer()

                        Button(L10n.resetPairing, role: .destructive) {
                            showResetPairingConfirm = true
                        }
                        .controlSize(.small)
                    }
                }
            }
            .padding(16)
        }
        .frame(width: 290)
        .onAppear {
            settings.refreshLaunchAtLoginStatus()
        }
        .alert(L10n.resetPairingConfirmTitle, isPresented: $showResetPairingConfirm) {
            Button(L10n.cancel, role: .cancel) {}
            Button(L10n.resetPairing, role: .destructive) {
                viewModel.resetPairing()
                dismiss()
            }
        } message: {
            Text(L10n.resetPairingConfirmMessage)
        }
    }
}
