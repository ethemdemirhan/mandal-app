import AppKit
import Localization

// Before AppKit loads its own texts, so system panels open in the chosen language.
let preference = LanguagePreference(defaults: .standard)
preference.applyToSystemPanels(preference.language)

let application = NSApplication.shared
#if DEBUG
if CommandLine.arguments.contains(SelfCheck.argument) {
    Task { @MainActor in exit(await SelfCheck.run()) }
    application.setActivationPolicy(.prohibited)
    application.run()
}
if let index = CommandLine.arguments.firstIndex(of: WindowPicture.argument) {
    let options = Array(CommandLine.arguments.dropFirst(index + 1))
    Task { @MainActor in exit(await WindowPicture.write(options)) }
    application.setActivationPolicy(.prohibited)
    application.run()
}
#endif
let delegate = AppDelegate(environment: AppEnvironment())
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
