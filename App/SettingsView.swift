import AppKit
import Capture
import Core
import FileSecurity
import Localization
import Storage
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    enum Page: String { case general, capture, privacy }

    @Bindable var language: LanguageModel
    @Bindable var preferences: PreferencesModel
    let protection: ProtectionModel
    let lock: AppLock
    @Bindable var loginStart: LoginStart
    @State var page = Page.general
    @State private var newRule = ""
    @State private var isResetting = false
    @State private var isErasing = false

    var body: some View {
        let text = language.text
        TabView(selection: $page) {
            form { general(text) }.tabItem { Label(text(.settingsGeneral), systemImage: "gearshape") }.tag(Page.general)
            form { problem(text); capture(text) }
                .tabItem { Label(text(.settingsCapture), systemImage: "clipboard") }.tag(Page.capture)
            form { problem(text); privacy(text); erase(text) }
                .tabItem { Label(text(.settingsPrivacy), systemImage: "hand.raised") }.tag(Page.privacy)
        }
        .padding(.top, 12)
        .frame(width: 520, height: 580)
        .environment(\.locale, language.selection.locale)
    }

    private func form(@ViewBuilder _ content: () -> some View) -> some View { Form(content: content).formStyle(.grouped) }

    private func note(_ text: String) -> some View {
        Text(verbatim: text).font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: General

    @ViewBuilder private func general(_ text: Translator) -> some View {
        Section {
            Picker(text(.settingsLanguage), selection: $language.selection) {
                ForEach(AppLanguage.allCases) { Text(verbatim: $0.nativeName).tag($0) }
            }
        } footer: { note(text(.settingsLanguageNote)) }
        Section {
            Toggle(text(.loginTitle), isOn: Binding { loginStart.isOn } set: { loginStart.set($0) })
            if loginStart.needsApproval { note(text(.loginApproval)) }
            if loginStart.hasFailed { Label(text(.loginFailed), systemImage: "exclamationmark.triangle") }
        }
        .onAppear { loginStart.refresh() }
        Section {
            ForEach(ItemKind.shelfOrder, id: \.self) { kind in
                Toggle(text(kind.shelfName), isOn: Binding { preferences.shelves.contains(kind) } set: { isOn in
                    if isOn { preferences.shelves.insert(kind) } else { preferences.shelves.remove(kind) }
                })
            }
            Picker(text(.settingsShortcut), selection: $preferences.shortcut) {
                ForEach(Shortcut.allCases, id: \.self) { Text(verbatim: $0.label).tag($0) }
            }
            if preferences.isShortcutTaken { Label(text(.settingsShortcutTaken), systemImage: "exclamationmark.triangle") }
            if NSWorkspace.shared.isVoiceOverEnabled, preferences.shortcut.collidesWithVoiceOver {
                Label(text(.settingsShortcutVoiceOver), systemImage: "exclamationmark.triangle")
            }
            Toggle(text(.settingsHover), isOn: $preferences.opensAtEdge)
            Toggle(text(.settingsClearShelves), isOn: $preferences.hasClearShelves)
        } header: { Text(verbatim: text(.settingsShelves)) }
        Section {
            Stepper(text(.settingsLogDays, "\(preferences.logDays)"), value: $preferences.logDays, in: PreferencesModel.daysRange)
            Stepper(text(.settingsLogSize, "\(preferences.logMegabytes)"),
                    value: $preferences.logMegabytes, in: PreferencesModel.megabytesRange)
        } footer: { note(text(.settingsLogNote)) }
    }

    // MARK: Problems

    @ViewBuilder private func problem(_ text: Translator) -> some View {
        if case .failed(let code) = protection.state {
            Section {
                Label(text.explanation(code), systemImage: "exclamationmark.triangle")
                HStack {
                    Button(text(.actionRetry)) { Task { await protection.load() } }
                    if code == .settingsDamaged { Button(text(.actionResetSettings)) { isResetting = true } }
                }
                .confirmationDialog(text(.resetTitle), isPresented: $isResetting) {
                    Button(text(.actionReset), role: .destructive) { Task { await protection.resetSettings() } }
                    Button(text(.actionCancel), role: .cancel) {}
                } message: { Text(verbatim: text(.resetDetail)) }
            }
        } else if let code = protection.changeError {
            Section { Label(text.explanation(code), systemImage: "exclamationmark.triangle") }
        }
    }

    // MARK: Capture

    @ViewBuilder private func capture(_ text: Translator) -> some View {
        Section {
            LabeledContent(text.status(protection)) {
                Button(text(protection.settings.isPaused ? .menuResume : .menuPause)) { protection.change { $0.isPaused.toggle() } }
                    .disabled(protection.state != .ready || protection.settings.enabledKinds.isEmpty)
            }
            switch protection.capture.reading {
            case .preparing: Label(text(.statusReadingPreparing), systemImage: "hourglass")
            case .failed:
                LabeledContent(text(.statusReadingFailed)) { Button(text(.actionRetry)) { protection.capture.retryReading() } }
            case .off, .ready: EmptyView()
            }
        }
        Section { KindToggles(language: language, protection: protection) }
        Section {
            Toggle(text(.captureOtherDevices), isOn: Binding { protection.settings.acceptsOtherDevices } set: { isOn in
                protection.change { $0.acceptsOtherDevices = isOn }
            })
        }
        .disabled(protection.state != .ready)
        Section {
            LabeledContent(folderText(text)) {
                if protection.settings.screenshotFolder != nil { Button(text(.screenshotsStop)) { protection.change { $0.screenshotFolder = nil } } }
                Button(text(.screenshotsChoose), action: chooseFolder)
            }
        } header: { Text(verbatim: text(.screenshotsTitle)) } footer: { note(text(.screenshotsNote)) }
        .disabled(protection.state != .ready)
        Section {
            ForEach(ItemKind.allCases, id: \.self) { kind in
                Picker(text(kind.name), selection: Binding { protection.settings.retentionDays[kind] ?? 7 } set: { days in
                    protection.change { $0.retentionDays[kind] = days }
                }) {
                    ForEach(CaptureSettings.retentionChoices, id: \.self) { days in
                        Text(verbatim: days == 1 ? text(.retentionDay) : text(.retentionDays, "\(days)")).tag(days)
                    }
                }
            }
        } header: { Text(verbatim: text(.retentionTitle)) } footer: { note(text(.retentionNote, "\(Archive.trashDays)")) }
        .disabled(protection.state != .ready)
    }

    private func folderText(_ text: Translator) -> String {
        guard let bookmark = protection.settings.screenshotFolder else { return text(.screenshotsOff) }
        switch protection.capture.folderState {
        case .failed: return text(.screenshotsFailed)
        case .off: return text(.screenshotsWaiting)
        case .watching: return text(.screenshotsOn, ScreenshotFolder.name(bookmark))
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.message = language.text(.screenshotsMessage)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let bookmark = try ScreenshotFolder.bookmark(url)
            protection.change { $0.screenshotFolder = bookmark }
        } catch { protection.report(.fileReadFailed) }
    }

    /// Also there when the archive cannot be opened: then it is the only way to start again.
    @ViewBuilder private func erase(_ text: Translator) -> some View {
        Section {
            Button(text(.actionErase), role: .destructive) { isErasing = true }
                .disabled(protection.state == .loading)
                .confirmationDialog(text(.eraseTitle), isPresented: $isErasing) {
                    Button(text(.eraseConfirm), role: .destructive) { Task { await protection.eraseEverything() } }
                    Button(text(.actionCancel), role: .cancel) {}
                } message: { Text(verbatim: text(.eraseDetail)) }
        }
    }

    // MARK: Privacy

    @ViewBuilder private func privacy(_ text: Translator) -> some View {
        Section {
            Toggle(text(.lockTitle), isOn: Binding { protection.settings.locksViewing } set: { isOn in Task { await lock.setEnabled(isOn) } })
                .disabled(protection.state != .ready || lock.isAsking)
            if let error = lock.error { Label(text.explanation(error), systemImage: "exclamationmark.triangle") }
        } footer: { note(text(.lockNote)) }
        Section {
            ForEach(SensitiveKind.builtIn, id: \.self) { kind in
                Toggle(text(kind.name), isOn: protection.contains(kind, in: \.sensitiveKinds))
            }
        } header: { Text(verbatim: text(.settingsNeverSave)) } footer: { note(text(.settingsNeverSaveNote)) }
        .disabled(protection.state != .ready)
        Section {
            ForEach(protection.settings.customRules, id: \.self) { rule in
                row(Text(verbatim: rule).font(.body.monospaced()), text) { protection.change { $0.customRules.removeAll { $0 == rule } } }
            }
            HStack {
                TextField(text(.settingsRules), text: $newRule, prompt: Text(verbatim: text(.settingsRulePlaceholder)))
                    .labelsHidden().onSubmit(addRule)
                Button(text(.actionAdd), action: addRule).disabled(newRule.isEmpty)
            }
        } header: { Text(verbatim: text(.settingsRules)) } footer: { note(text(.settingsRulesNote)) }
        .disabled(protection.state != .ready)
        Section {
            let apps = protection.settings.excludedApps.map { (id: $0, name: AppNames.name($0)) }
            ForEach(apps.filter { $0.name != nil }, id: \.id) { appRow($0.id, $0.name ?? $0.id, text) }
            let missing = apps.filter { $0.name == nil }
            if !missing.isEmpty {
                DisclosureGroup(text(.settingsAppsMissing, "\(missing.count)")) {
                    ForEach(missing, id: \.id) { appRow($0.id, $0.id, text) }
                }
            }
            Button(text(.actionAddApp), action: addApp)
        } header: { Text(verbatim: text(.settingsApps)) } footer: { note(text(.settingsAppsNote)) }
        .disabled(protection.state != .ready)
    }

    private func appRow(_ app: String, _ name: String, _ text: Translator) -> some View {
        row(Text(verbatim: name), text) { protection.change { $0.excludedApps.removeAll { $0 == app } } }
    }

    private func row(_ title: Text, _ text: Translator, remove: @escaping () -> Void) -> some View {
        LabeledContent {
            Button(action: remove) { Image(systemName: "minus.circle") }
                .buttonStyle(.borderless).help(text(.actionRemove)).accessibilityLabel(text(.actionRemove))
        } label: { title }
    }

    private func addRule() {
        let rule = newRule
        protection.change { if !$0.customRules.contains(rule) { $0.customRules.append(rule) } }
        if protection.changeError == nil { newRule = "" }
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications")
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        let apps = panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }
        protection.change { settings in
            settings.excludedApps += apps.filter { !settings.excludedApps.contains($0) }
        }
    }
}
