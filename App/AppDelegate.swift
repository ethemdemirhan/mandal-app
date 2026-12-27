import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let environment: AppEnvironment
    private let logModel: LogModel
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var logWindow: NSWindow?
    private var libraryWindow: NSWindow?
    private let libraryModel = LibraryWindowModel()
    private lazy var librarySearch = SearchModel(library: environment.library, preferences: environment.preferences, log: environment.log)
    private var welcomeWindow: NSWindow?
    private lazy var editors = EditorWindows(environment: environment)
    private lazy var shelves = ShelfController(environment: environment)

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
        watchStatus()
        shelves.onLibrary = { [weak self] in self?.showLibrary() }
        shelves.onEdit = { [weak self] in self?.editors.open($0) }
        shelves.start()
        environment.lock.onLock = { [weak self] in
            self?.shelves.close()
            self?.libraryWindow?.orderOut(nil)
            self?.editors.hide()
        }
        environment.lock.start()
        Task {
            await environment.protection.load()
            #if DEBUG
            await Trial.addSamples(environment)
            await Trial.measure(shelves, environment)
            #endif
            if environment.protection.state == .ready, !environment.protection.settings.hasSeenWelcome { showWelcome() }
        }
    }

    // MARK: Status item

    /// Runs again whenever something that the icon depends on changes.
    private func watchStatus() {
        withObservationTracking { updateIcon() } onChange: { [weak self] in
            Task { @MainActor in self?.watchStatus() }
        }
    }

    private func updateIcon() {
        let protection = environment.protection
        let symbol = switch protection.state {
        case .failed: "exclamationmark.triangle"
        case .loading, .ready: protection.capture.isWatching && protection.capture.isSecureInput ? "lock" : "clipboard"
        }
        let status = environment.language.text.status(protection)
        statusItem?.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "\(Brand.name): \(status)")
        statusItem?.button?.appearsDisabled = protection.state == .ready && !protection.capture.isWatching
        statusItem?.button?.toolTip = "\(Brand.name): \(status)"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        MainMenu.fillStatus(menu, environment.language.text, environment.protection, target: self)
    }

    @objc func toggleShelves() { shelves.toggle() }

    @objc func togglePause() { environment.protection.change { $0.isPaused.toggle() } }

    // MARK: Windows

    @objc func showWelcome() {
        let window = welcomeWindow ?? makeWindow(
            WelcomeView(language: environment.language, protection: environment.protection, preferences: environment.preferences) { [weak self] in
                self?.environment.protection.change { $0.hasSeenWelcome = true }
                self?.welcomeWindow?.close()
            }, resizable: false)
        welcomeWindow = window
        // At the first start macOS may not let the app come to the front. Then the window would be behind others or at the side.
        window.level = .floating
        window.collectionBehavior = .moveToActiveSpace
        present(window, title: Brand.name)
        window.orderFrontRegardless()
    }

    /// The app keeps living in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    @objc func showSettings() {
        let window = settingsWindow ?? makeWindow(
            SettingsView(
                language: environment.language, preferences: environment.preferences, protection: environment.protection,
                lock: environment.lock, loginStart: environment.loginStart), resizable: false)
        settingsWindow = window
        present(window, title: environment.language.text(.settingsTitle))
    }

    @objc func showLibrary() {
        environment.lock.whenOpen { [weak self] in
            self?.openLibrary()
            self?.editors.showAgain()
        }
    }

    private func openLibrary() {
        let actions = RecordActions(library: environment.library, language: environment.language)
        let window = libraryWindow ?? makeWindow(
            LibraryView(language: environment.language, library: environment.library, model: libraryModel, actions: actions,
                        preferences: environment.preferences, results: librarySearch, edit: { [weak self] in self?.editors.open($0) }), resizable: true,
            size: NSSize(width: 1_180, height: 680))
        window.sharingType = ShelfController.sharing
        libraryWindow = window
        present(window, title: environment.language.text(.libraryTitle))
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
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        statusItem?.menu = menu
        settingsWindow?.title = text(.settingsTitle)
        logWindow?.title = text(.logTitle)
        libraryWindow?.title = text(.libraryTitle)
    }

    private func makeWindow(_ view: some View, resizable: Bool, size: NSSize? = nil) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = resizable ? [.titled, .closable, .miniaturizable, .resizable] : [.titled, .closable]
        window.isReleasedWhenClosed = false
        // macOS would otherwise write the state of the window to disk.
        window.isRestorable = false
        // Without its final size the window would be centered as if it were empty.
        window.layoutIfNeeded()
        if let size = size ?? window.contentView?.fittingSize { window.setContentSize(size) }
        window.layoutIfNeeded()
        window.center()
        return window
    }

    private func present(_ window: NSWindow, title: String) {
        window.title = title
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}
