import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let environment: AppEnvironment
    private let logModel: LogModel
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var logWindow: NSWindow?

    init(environment: AppEnvironment) {
        self.environment = environment
        logModel = LogModel(reader: environment.logReader)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        environment.log.emit(.appStarted, .app, trace: nil)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "clipboard", accessibilityDescription: Brand.name)
        statusItem = item
        environment.language.onChange = { [weak self] in self?.applyLanguage() }
        applyLanguage()
    }

    /// The app keeps living in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    @objc func showSettings() {
        let window = settingsWindow ?? makeWindow(
            SettingsView(language: environment.language, preferences: environment.preferences), resizable: false)
        settingsWindow = window
        present(window, title: environment.language.text(.settingsTitle))
    }

    @objc func showLog() {
        let window = logWindow ?? makeWindow(LogView(language: environment.language, model: logModel), resizable: true)
        logWindow = window
        present(window, title: environment.language.text(.logTitle))
        Task { await logModel.load() }
    }

    private func applyLanguage() {
        let text = environment.language.text
        NSApp.mainMenu = MainMenu.make(text, target: self)
        statusItem?.menu = MainMenu.makeStatus(text, target: self)
        statusItem?.button?.toolTip = text(.statusTooltip, Brand.name)
        settingsWindow?.title = text(.settingsTitle)
        logWindow?.title = text(.logTitle)
    }

    private func makeWindow(_ view: some View, resizable: Bool) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = resizable ? [.titled, .closable, .miniaturizable, .resizable] : [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }

    private func present(_ window: NSWindow, title: String) {
        window.title = title
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}
