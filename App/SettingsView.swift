import Localization
import SwiftUI

struct SettingsView: View {
    @Bindable var language: LanguageModel
    @Bindable var preferences: PreferencesModel

    var body: some View {
        let text = language.text
        Form {
            Section {
                Picker(text(.settingsLanguage), selection: $language.selection) {
                    ForEach(AppLanguage.allCases) { Text(verbatim: $0.nativeName).tag($0) }
                }
            } footer: { note(text(.settingsLanguageNote)) }
            Section {
                Stepper(text(.settingsLogDays, "\(preferences.logDays)"),
                        value: $preferences.logDays, in: PreferencesModel.daysRange)
                Stepper(text(.settingsLogSize, "\(preferences.logMegabytes)"),
                        value: $preferences.logMegabytes, in: PreferencesModel.megabytesRange)
            } footer: { note(text(.settingsLogNote)) }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .environment(\.locale, language.selection.locale)
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text).font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
    }
}
