import AppKit
import SimplerMacCore
import ServiceManagement
import SwiftUI

/// The sections of the Settings window, in sidebar order.
///
/// Debugging is always last. A new section goes above it, with its view in
/// `SettingsRootView.detail`. The raw values are stored as the section the window last
/// showed, so a renamed section's old value falls back to General.
enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case systemAccess
    case simplifications
    case debugging

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .systemAccess: "System Access"
        case .simplifications: "Simplifications"
        case .debugging: "Debugging"
        }
    }

    var symbolName: String {
        switch self {
        case .general: "gearshape"
        case .systemAccess: "hand.raised"
        case .simplifications: "switch.2"
        case .debugging: "ladybug"
        }
    }
}

extension EnvironmentValues {
    /// True while `--render-previews` draws a view offscreen. A sidebar list's selection draws
    /// as a black block in a window that was never on screen, so previews draw a stand-in
    /// highlight for the selected row instead.
    @Entry var isRenderingPreview = false
}

extension View {
    /// The stand-in selection highlight `--render-previews` draws. See `isRenderingPreview`.
    func previewSelection(_ selected: Bool, rendering: Bool) -> some View {
        listRowBackground(
            rendering && selected
                ? RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .unemphasizedSelectedContentBackgroundColor)).padding(.horizontal, 10)
                : nil)
    }
}

/// The Settings window's content: a fixed-width sidebar of sections, and the section beside it.
struct SettingsRootView: View {
    static let sidebarWidth: CGFloat = 180
    static let size = CGSize(width: 720, height: 560)
    static let selectedSectionKey = "SettingsSelectedSection"

    let model: AppModel
    /// Stand-in build details for `--render-previews`, so a render never shows this Mac's
    /// signing team or commit.
    var previewBuild: BuildInfo?
    @AppStorage(Self.selectedSectionKey) private var section: SettingsSection = .general
    @Environment(\.isRenderingPreview) private var rendering

    var body: some View {
        // A plain row rather than a split view, so the sidebar keeps its width: it cannot be
        // dragged or collapsed, and there is no sidebar button.
        HStack(spacing: 0) {
            List(selection: Binding<SettingsSection?>(
                get: { rendering ? nil : section },
                set: { if let new = $0 { section = new } }
            )) {
                ForEach(SettingsSection.allCases) { item in
                    // The sidebar draws the selected row's title heavier, which widens it. A
                    // weight on the title's own Text overrides that, so the row keeps one
                    // weight across hover and selection.
                    Label {
                        Text(item.title).fontWeight(.regular)
                    } icon: {
                        Image(systemName: item.symbolName)
                    }
                    .tag(item)
                    .previewSelection(section == item, rendering: rendering)
                }
            }
            .listStyle(.sidebar)
            .frame(width: Self.sidebarWidth)
            Divider()
            detail
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .standardTitleBar()
    }

    @ViewBuilder private var detail: some View {
        switch section {
        case .general: GeneralSettingsView(updater: model.updater)
        case .systemAccess: SystemAccessSettingsView(controller: model.simplifications)
        case .simplifications: SimplificationsSettingsView(controller: model.simplifications)
        case .debugging:
            if let previewBuild {
                DebuggingSettingsView(model: model, build: previewBuild)
            } else {
                DebuggingSettingsView(model: model)
            }
        }
    }
}

struct GeneralSettingsView: View {
    let updater: AppUpdater
    /// Shows the Updates group as a release build would, for `--render-previews`.
    var showsUpdatesForPreview = false
    @State private var updatesAutomatically = false
    @AppStorage(GeneralPreference.openAtLoginKey) private var openAtLogin = false
    @State private var loginProblem: String?
    private let build = BuildInfo.current()

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $openAtLogin) {
                    Text("Open at login")
                    if let loginProblem {
                        Text(loginProblem)
                    } else {
                        Text("Simpler Mac starts when you log in, so the simplifications you turned on keep working.")
                    }
                }
                // Only the person flipping the switch registers or removes the login item.
                .onChange(of: openAtLogin) { _, on in applyOpenAtLogin(on) }
            }
            // Only a release build updates itself.
            if updater.isAvailable || showsUpdatesForPreview {
                Section {
                    Toggle(isOn: Binding(
                        get: { updatesAutomatically },
                        set: {
                            updatesAutomatically = $0
                            updater.updatesAutomatically = $0
                        })) {
                        Text("Update automatically")
                        Text("Checks about once a day, downloads a newer release, and installs it. Check for Updates is also in the menu bar panel.")
                    }
                    HStack {
                        Spacer()
                        Button("Check for Updates…") { updater.checkForUpdates() }
                            .disabled(!updater.canCheck)
                    }
                } header: {
                    Text("Updates")
                }
            }
            Section {
                LabeledContent("Version", value: "\(build.version) (\(build.build))")
            }
        }
        .formStyle(.grouped)
        .onAppear { updatesAutomatically = showsUpdatesForPreview || updater.updatesAutomatically }
    }

    private func applyOpenAtLogin(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginProblem = SMAppService.mainApp.status == .requiresApproval
                ? "Allow it in System Settings, General, Login Items."
                : nil
        } catch {
            loginProblem = "Could not change the login item: \(error.localizedDescription)"
        }
    }
}

/// Every simplification with its switch, what it changes in a few plain sentences, and a
/// picture where one helps. System access has its own section, System Access.
struct SimplificationsSettingsView: View {
    let controller: SimplificationController

    var body: some View {
        Form {
            Section {
                ForEach(controller.infos) { info in
                    SimplificationRow(info: info, controller: controller, showsExplanation: true)
                        .padding(.vertical, 6)
                }
            } header: {
                Text("Each switch changes one thing about how your Mac behaves. Turn one on to use it, or off to have your Mac behave as it usually does.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .textCase(nil)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
    }
}

struct DebuggingSettingsView: View {
    let model: AppModel
    var build = BuildInfo.current()

    var body: some View {
        Form {
            Section("Build") {
                LabeledContent("Version", value: "\(build.version) (\(build.build))")
                LabeledContent("Commit", value: build.commit)
                LabeledContent("Signing") {
                    Text(build.signing).multilineTextAlignment(.trailing)
                }
            }
            Section("Simplifications") {
                LabeledContent("System access", value: model.simplifications.isTrusted ? "Allowed" : "Not allowed")
                ForEach(model.simplifications.infos) { info in
                    LabeledContent(info.name, value: Self.describe(model.simplifications.status(of: info.id)))
                }
            }
            Section("Recent activity") {
                if model.log.entries.isEmpty {
                    Text("Nothing yet. Each time a simplification steps in, it shows here.")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.log.entries) { entry in
                    LabeledContent {
                        Text(entry.date, format: .dateTime.hour().minute().second())
                            .monospacedDigit()
                    } label: {
                        Text(entry.text)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    static func describe(_ status: SimplificationStatus) -> String {
        switch status {
        case .off: "Off"
        case .waitingForPermission: "Waiting for permission"
        case .on: "On"
        }
    }
}
