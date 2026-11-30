import AppKit
import MacSimplifyingTweaksCore
import ServiceManagement
import SwiftUI

/// The sections of the Settings window, in sidebar order.
///
/// Debugging is always last and Experiments just above it. A new section goes above
/// Experiments, with its view in `SettingsRootView.detail`.
enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case tweaks
    case experiments
    case debugging

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .tweaks: "Tweaks"
        case .experiments: "Experiments"
        case .debugging: "Debugging"
        }
    }

    var symbolName: String {
        switch self {
        case .general: "gearshape"
        case .tweaks: "switch.2"
        case .experiments: "flask"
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
        case .tweaks: TweaksSettingsView(controller: model.tweaks)
        case .experiments: ExperimentsSettingsView()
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
                        Text("Simpler Mac starts when you log in, so its tweaks are always on.")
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

/// Every tweak with its switch, and the Accessibility access they need.
struct TweaksSettingsView: View {
    let controller: TweakController

    var body: some View {
        Form {
            Section {
                if controller.needsPermission {
                    PermissionCallout(controller: controller)
                        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                } else {
                    LabeledContent("Accessibility access") {
                        Label(controller.isTrusted ? "Allowed" : "Not needed by the tweaks that are on",
                              systemImage: controller.isTrusted ? "checkmark.circle.fill" : "minus.circle")
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Permission")
            }
            Section {
                ForEach(controller.infos) { info in
                    TweakRow(info: info, controller: controller)
                        .padding(.vertical, 2)
                }
            } header: {
                Text("Tweaks")
            }
        }
        .formStyle(.grouped)
    }
}

/// Features being tried, each a switch, off until the owner turns it on. See `Experiment`.
struct ExperimentsSettingsView: View {
    var body: some View {
        Form {
            Section {
                if Experiment.allCases.isEmpty {
                    Text("Nothing is being tried right now.")
                        .foregroundStyle(.secondary)
                }
                ForEach(Experiment.allCases) { experiment in
                    ExperimentToggle(experiment: experiment)
                }
            } header: {
                Text("Features being tried. They may change or go.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .textCase(nil)
            }
        }
        .formStyle(.grouped)
    }
}

struct ExperimentToggle: View {
    let experiment: Experiment
    @AppStorage private var isOn: Bool

    init(experiment: Experiment) {
        self.experiment = experiment
        _isOn = AppStorage(wrappedValue: false, experiment.key)
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(experiment.title)
            Text(experiment.description)
        }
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
            Section("Tweaks") {
                LabeledContent("Accessibility access", value: model.tweaks.isTrusted ? "Allowed" : "Not allowed")
                ForEach(model.tweaks.infos) { info in
                    LabeledContent(info.name, value: Self.describe(model.tweaks.status(of: info.id)))
                }
            }
            Section("Recent activity") {
                if model.log.entries.isEmpty {
                    Text("Nothing yet. Each time a tweak steps in, it shows here.")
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

    static func describe(_ status: TweakStatus) -> String {
        switch status {
        case .off: "Off"
        case .waitingForPermission: "Waiting for permission"
        case .on: "On"
        }
    }
}
