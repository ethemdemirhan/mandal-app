import AppKit
import Capture
import Core
import Localization
import SwiftUI

/// First screen: says what can be saved. Nothing is captured before the user decides here.
struct WelcomeView: View {
    let language: LanguageModel
    let protection: ProtectionModel
    @Bindable var preferences: PreferencesModel
    let done: () -> Void

    var body: some View {
        let text = language.text
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: text(.welcomeTitle)).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text(verbatim: text(.welcomeIntro, Brand.name))
            KindToggles(language: language, protection: protection)
            if NSWorkspace.shared.isVoiceOverEnabled {
                Label(text(.settingsShortcutVoiceOver), systemImage: "keyboard")
                Picker(text(.settingsShortcut), selection: $preferences.shortcut) {
                    ForEach(Shortcut.allCases.filter { !$0.collidesWithVoiceOver }, id: \.self) { Text(verbatim: $0.label).tag($0) }
                }
            }
            Label(text(.welcomeLocal), systemImage: "lock")
            Label(text(.welcomeChecks), systemImage: "eye.slash")
            HStack {
                Spacer()
                Button(text(.welcomeDone), action: done).keyboardShortcut(.defaultAction)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 480)
    }
}

struct KindToggles: View {
    let language: LanguageModel
    let protection: ProtectionModel

    var body: some View {
        let text = language.text
        VStack(alignment: .leading, spacing: 10) {
            toggle(text(.captureTexts), .text)
            toggle(text(.captureLinks), .link)
            toggle(text(.captureImages), .image)
            Text(verbatim: text(.captureImagesNote)).font(.callout).foregroundStyle(.secondary)
        }
        .disabled(protection.state != .ready)
    }

    private func toggle(_ title: String, _ kind: ItemKind) -> some View {
        HStack {
            Text(verbatim: title).accessibilityHidden(true)
            Spacer()
            Toggle(title, isOn: protection.contains(kind, in: \.enabledKinds)).labelsHidden().toggleStyle(.switch)
        }
    }
}

extension ProtectionModel {
    func contains<Value: Hashable>(_ value: Value, in path: WritableKeyPath<CaptureSettings, Set<Value>>) -> Binding<Bool> {
        Binding { self.settings[keyPath: path].contains(value) } set: { isOn in
            self.change { settings in
                if isOn { settings[keyPath: path].insert(value) } else { settings[keyPath: path].remove(value) }
            }
        }
    }
}
