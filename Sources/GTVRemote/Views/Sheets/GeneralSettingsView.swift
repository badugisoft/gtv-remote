import SwiftUI

/// Sheet for general app settings: Dock/Menu Bar visibility and Launch at Login.
struct GeneralSettingsView: View {
    @ObservedObject private var settings = AppSettingsManager.shared
    @ObservedObject private var loc = LocalizationManager.shared
    @Environment(\.dismiss) private var dismiss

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
            }
            .padding(16)
        }
        .frame(width: 260)
        .onAppear {
            settings.refreshLaunchAtLoginStatus()
        }
    }
}
