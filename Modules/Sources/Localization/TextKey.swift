import Core

/// Every interface text except error explanations, which use `ErrorCode`.
/// A test fails when a key is missing from the String Catalog in either language.
public enum TextKey: String, Sendable, CaseIterable {
    case statusTooltip = "status.tooltip"
    case menuSettings = "menu.settings"
    case menuLog = "menu.log"
    case menuQuit = "menu.quit"
    case menuEdit = "menu.edit"
    case menuUndo = "menu.undo"
    case menuRedo = "menu.redo"
    case menuCut = "menu.cut"
    case menuCopy = "menu.copy"
    case menuPaste = "menu.paste"
    case menuSelectAll = "menu.selectAll"
    case menuWindow = "menu.window"
    case menuMinimize = "menu.minimize"
    case menuCloseWindow = "menu.closeWindow"
    case settingsTitle = "settings.title"
    case settingsLanguage = "settings.language"
    case settingsLanguageNote = "settings.languageNote"
    case settingsLogDays = "settings.logDays"
    case settingsLogSize = "settings.logSize"
    case settingsLogNote = "settings.logNote"
    case logTitle = "log.title"
    case logSearch = "log.search"
    case logRefresh = "log.refresh"
    case logExport = "log.export"
    case logEmpty = "log.empty"
    case logInvalid = "log.invalid"
    case logTime = "log.time"
    case logLevel = "log.level"
    case logEvent = "log.event"
    case logResult = "log.result"
    case logDuration = "log.duration"
    case logTrace = "log.trace"
    case exportTitle = "export.title"
    case exportDetail = "export.detail"
    case exportCancel = "export.cancel"
    case exportSave = "export.save"

    public static func errorKey(_ code: ErrorCode) -> String { "error.\(code.rawValue)" }
}
