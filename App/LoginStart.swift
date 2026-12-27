import Core
import Observation
import ServiceManagement

/// Starts the app when the user logs in. Off until the user switches it on. macOS keeps the choice, not the app.
@MainActor
@Observable
final class LoginStart {
    private(set) var isOn = false
    private(set) var needsApproval = false
    private(set) var hasFailed = false

    func refresh() {
        let status = SMAppService.mainApp.status
        isOn = status == .enabled || status == .requiresApproval
        needsApproval = status == .requiresApproval
    }

    func set(_ isWanted: Bool) {
        hasFailed = false
        do {
            if isWanted { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch { hasFailed = true }
        refresh()
    }
}
