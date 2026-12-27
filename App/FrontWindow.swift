import AppKit

extension NSWindow {
    /// Shows the window in front of all apps and makes this app the active one.
    /// The newer `activate()` was refused in every measurement, because an app without a Dock icon is not asked for by macOS.
    /// The window then stayed behind others and its switches looked as if they were off.
    func showInFront() {
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
        // The window for Touch ID makes the earlier app active again while it disappears.
        Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            guard let self, self.isVisible, !NSApp.isActive else { return }
            NSApp.activate(ignoringOtherApps: true)
            self.makeKeyAndOrderFront(nil)
        }
    }
}
