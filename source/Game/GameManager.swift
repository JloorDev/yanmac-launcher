import Foundation
import Combine
import SwiftUI
import AppKit
import UserNotifications

final class GameManager: ObservableObject {
    static let appDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/YansimLauncher")
    static let gameDir = appDir.appendingPathComponent("Game")
    static let logFile = appDir.appendingPathComponent("last-run.log")
    static let logsDir = appDir.appendingPathComponent("Logs")
    static let exeName = "YandereSimulator.exe"
    static let shimName = "version.dll"
    static let downloadURL = "https://yanderesimulator.com/dl/latest.zip"
    static let wineTap = "gcenx/wine"
    static let wineCask = "gcenx/wine/game-porting-toolkit"

    static var appVersionString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "v\(version) (\(build))"
    }

    static let wineCandidates = [
        "/opt/homebrew/bin/wine64", "/opt/homebrew/bin/wine",
        "/usr/local/bin/wine64", "/usr/local/bin/wine",
    ]
    static let brewCandidates = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"]
    static let winetricksCandidates = ["/opt/homebrew/bin/winetricks", "/usr/local/bin/winetricks"]

    static var searchDirs: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            gameDir,
            home.appendingPathComponent("Downloads"),
            home.appendingPathComponent("Desktop"),
            home.appendingPathComponent("Games"),
        ]
    }

    static var bundledShimURL: URL? {
        Bundle.main.url(forResource: "version", withExtension: "dll")
    }

    static var savedExePath: String? {
        get { UserDefaults.standard.string(forKey: "YansimLauncher.savedExePath") }
        set { UserDefaults.standard.set(newValue, forKey: "YansimLauncher.savedExePath") }
    }

    static var lastDownloadedSize: Int? {
        get {
            let v = UserDefaults.standard.integer(forKey: "YansimLauncher.lastDownloadedSize")
            return v == 0 ? nil : v
        }
        set { UserDefaults.standard.set(newValue ?? 0, forKey: "YansimLauncher.lastDownloadedSize") }
    }

    static var coreFileHashes: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "YansimLauncher.coreFileHashes") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "YansimLauncher.coreFileHashes") }
    }

    static var lastDownloadedLastModified: String? {
        get { UserDefaults.standard.string(forKey: "YansimLauncher.lastDownloadedLastModified") }
        set { UserDefaults.standard.set(newValue, forKey: "YansimLauncher.lastDownloadedLastModified") }
    }

    static var savedTotalPlaySeconds: Int {
        get { UserDefaults.standard.integer(forKey: "YansimLauncher.totalPlaySeconds") }
        set { UserDefaults.standard.set(newValue, forKey: "YansimLauncher.totalPlaySeconds") }
    }

    static var savedPlaySessionCount: Int {
        get { UserDefaults.standard.integer(forKey: "YansimLauncher.playSessionCount") }
        set { UserDefaults.standard.set(newValue, forKey: "YansimLauncher.playSessionCount") }
    }

    static var savedLastPlayedAt: Date? {
        get {
            let t = UserDefaults.standard.double(forKey: "YansimLauncher.lastPlayedAt")
            return t == 0 ? nil : Date(timeIntervalSince1970: t)
        }
        set { UserDefaults.standard.set(newValue?.timeIntervalSince1970 ?? 0, forKey: "YansimLauncher.lastPlayedAt") }
    }

    static var backupsDir: URL { appDir.appendingPathComponent("Backups") }

    static var savedAppTheme: AppTheme {
        get {
            let raw = UserDefaults.standard.string(forKey: "YansimLauncher.appTheme") ?? AppTheme.system.rawValue
            return AppTheme(rawValue: raw) ?? .system
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "YansimLauncher.appTheme") }
    }

    static var savedAppLanguage: AppLanguage {
        get {
            let raw = UserDefaults.standard.string(forKey: "YansimLauncher.appLanguage") ?? AppLanguage.english.rawValue
            return AppLanguage(rawValue: raw) ?? .english
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "YansimLauncher.appLanguage") }
    }

    static var winePrefixPath: URL {
        if let custom = ProcessInfo.processInfo.environment["WINEPREFIX"], !custom.isEmpty {
            return URL(fileURLWithPath: custom)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".wine")
    }

    static var savedReduceMetalValidation: Bool {
        get { UserDefaults.standard.bool(forKey: "YansimLauncher.reduceMetalValidation") }
        set { UserDefaults.standard.set(newValue, forKey: "YansimLauncher.reduceMetalValidation") }
    }

    static var savedGraphicsModeIndex: Int {
        get { UserDefaults.standard.integer(forKey: "YansimLauncher.selectedModeIndex") }
        set { UserDefaults.standard.set(newValue, forKey: "YansimLauncher.selectedModeIndex") }
    }

    static var savedShowMetalHUD: Bool {
        get { UserDefaults.standard.bool(forKey: "YansimLauncher.showMetalHUD") }
        set { UserDefaults.standard.set(newValue, forKey: "YansimLauncher.showMetalHUD") }
    }

    static var fontsAutoInstallAttempted: Bool {
        get { UserDefaults.standard.bool(forKey: "YansimLauncher.fontsAutoInstallAttempted") }
        set { UserDefaults.standard.set(newValue, forKey: "YansimLauncher.fontsAutoInstallAttempted") }
    }

    @Published var stage: SetupStage = .checking
    @Published var winePath: String?
    @Published var wineVersionString: String?
    @Published var brewPath: String?
    @Published var gameExePath: String?
    @Published var availableExecutables: [String] = []
    @Published var statusLines: [String] = []
    @Published var statusMessage: String = ""
    @Published var isBusy: Bool = false
    @Published var isPlaying: Bool = false
    @Published var progressText: String = ""
    @Published var canCancelInstall: Bool = false
    @Published var downloadProgressFraction: Double?
    @Published var downloadProgressText: String?
    @Published var homebrewCheckMessage: String?
    var installWasCancelled = false
    var runningInstallProcess: Process?
    var downloadTask: Process?
    var downloadPollTimer: Timer?
    @Published var selectedModeIndex: Int = GameManager.savedGraphicsModeIndex {
        didSet { Self.savedGraphicsModeIndex = selectedModeIndex }
    }
    @Published var updateAvailable: Bool = false
    @Published var launcherUpdate: (tag: String, page: URL)?
    @Published var isCheckingUpdate: Bool = false
    @Published var updateCheckMessage: String?
    @Published var totalPlaySeconds: Int = GameManager.savedTotalPlaySeconds
    @Published var playSessionCount: Int = GameManager.savedPlaySessionCount
    @Published var lastPlayedAt: Date? = GameManager.savedLastPlayedAt
    @Published var mods: [ModEntry] = []
    @Published var modImportMessage: String?
    @Published var isImportingMods: Bool = false
    @Published var modImportProgressFraction: Double?
    @Published var modImportProgressText: String?
    @Published var isBackingUp: Bool = false
    @Published var backupMessage: String?
    @Published var isBackingUpGameFolder: Bool = false
    @Published var gameFolderBackupMessage: String?
    @Published var isOrganizingGameFolder: Bool = false
    @Published var organizeGameFolderMessage: String?
    @Published var isVerifying: Bool = false
    @Published var verifyResults: [String]?
    @Published var verifyProgressFraction: Double?
    @Published var isResettingSettings: Bool = false
    @Published var resetSettingsMessage: String?
    @Published var reportCopiedMessage: String?
    @Published var isInstallingFonts: Bool = false
    @Published var fontsInstallMessage: String?
    @Published var stuckGameHint: String?
    @Published var gameFileCheckMessage: String?
    @Published var reduceMetalValidation: Bool = GameManager.savedReduceMetalValidation {
        didSet { Self.savedReduceMetalValidation = reduceMetalValidation }
    }
    @Published var showMetalHUD: Bool = GameManager.savedShowMetalHUD {
        didSet { Self.savedShowMetalHUD = showMetalHUD }
    }
    @Published var appTheme: AppTheme = GameManager.savedAppTheme {
        didSet { Self.savedAppTheme = appTheme }
    }
    @Published var appLanguage: AppLanguage = GameManager.savedAppLanguage {
        didSet {
            Self.savedAppLanguage = appLanguage
            L10n.refresh(for: appLanguage)
        }
    }

    @Published var draftAppTheme: AppTheme = GameManager.savedAppTheme
    @Published var draftAppLanguage: AppLanguage = GameManager.savedAppLanguage
    @Published var draftGraphicsModeIndex: Int = GameManager.savedGraphicsModeIndex
    @Published var draftReduceMetalValidation: Bool = GameManager.savedReduceMetalValidation
    @Published var draftShowMetalHUD: Bool = GameManager.savedShowMetalHUD

    var hasUnsavedSettingsChanges: Bool {
        draftAppTheme != appTheme
            || draftAppLanguage != appLanguage
            || draftGraphicsModeIndex != selectedModeIndex
            || draftReduceMetalValidation != reduceMetalValidation
            || draftShowMetalHUD != showMetalHUD
    }

    func saveSettings() {
        appTheme = draftAppTheme
        appLanguage = draftAppLanguage
        selectedModeIndex = draftGraphicsModeIndex
        reduceMetalValidation = draftReduceMetalValidation
        showMetalHUD = draftShowMetalHUD
    }

    func resetSettingsDraft() {
        draftAppTheme = appTheme
        draftAppLanguage = appLanguage
        draftGraphicsModeIndex = selectedModeIndex
        draftReduceMetalValidation = reduceMetalValidation
        draftShowMetalHUD = showMetalHUD
    }

    var matchingDraftGraphicsProfile: GraphicsProfile? {
        GraphicsProfile.allCases.first {
            $0.graphicsModeIndex == draftGraphicsModeIndex && $0.reduceMetalValidation == draftReduceMetalValidation
        }
    }

    func applyGraphicsProfile(_ profile: GraphicsProfile) {
        draftGraphicsModeIndex = profile.graphicsModeIndex
        draftReduceMetalValidation = profile.reduceMetalValidation
    }

    var playTimeFormatted: String {
        let hours = totalPlaySeconds / 3600
        let minutes = (totalPlaySeconds % 3600) / 60
        return hours > 0 ? "\(hours) h \(minutes) min" : "\(minutes) min"
    }

    var lastPlayedFormatted: String {
        guard let lastPlayedAt else { return "Nunca" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        formatter.locale = Locale(identifier: appLanguage.localeIdentifier)
        return formatter.localizedString(for: lastPlayedAt, relativeTo: Date())
    }

    var currentGraphicsProfileLabel: String {
        GraphicsProfile.allCases.first {
            $0.graphicsModeIndex == selectedModeIndex && $0.reduceMetalValidation == reduceMetalValidation
        }?.label ?? "Personalizado"
    }

    var process: Process?

    var currentSessionLogFile: URL = GameManager.logFile

    var metalLogProcess: Process?

    var watchdogTimer: Timer?
    var lastSessionLogSize: Int = 0
    var lastSessionLogActivityAt: Date = Date()

    init() {
        L10n.refresh(for: appLanguage)
        if let failure = Self.ensureCoreDirectoriesExist() {
            statusMessage = String(format: L10n.t("⚠️ No se pudieron crear las carpetas de la app: %@"), "\(failure.localizedDescription)")
        }
        // No llamar refresh() aquí: publicar cambios mientras SwiftUI arma la vista
        // da el warning de "Publishing changes from within view updates".
        // ContentView lo llama desde onAppear. - JloorDev
        requestNotificationPermissionIfNeeded()
    }

    static func ensureCoreDirectoriesExist() -> Error? {
        let dirs = [appDir, gameDir, logsDir]
        for dir in dirs {
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            } catch {
                var isDir: ObjCBool = false
                if FileManager.default.fileExists(atPath: dir.path, isDirectory: &isDir), isDir.boolValue {
                    continue
                }
                return error
            }
        }
        return nil
    }

    func terminateAllChildProcesses() {
        watchdogTimer?.invalidate()
        watchdogTimer = nil
        if let proc = process, proc.isRunning {
            proc.terminate()
        }
        if let metal = metalLogProcess, metal.isRunning {
            metal.terminate()
        }
        if let install = runningInstallProcess, install.isRunning {
            install.terminate()
        }
        if let download = downloadTask, download.isRunning {
            download.terminate()
        }
    }

    func refresh() {
        winePath = Self.findWine()
        brewPath = Self.findBrew()
        wineVersionString = winePath.flatMap { Self.detectWineVersion(wine: $0) }

        if let saved = Self.savedExePath, FileManager.default.fileExists(atPath: saved) {
            gameExePath = saved
        } else {
            gameExePath = Self.findGameExe()
        }

        if let exe = gameExePath {
            installShimIfNeeded(nextTo: exe)
            Self.savedExePath = exe
        }
        refreshAvailableExecutables()

        if winePath == nil && brewPath == nil {
            stage = .needsHomebrew
        } else if winePath == nil {
            stage = .needsWine
        } else if gameExePath == nil {
            stage = .needsGame
        } else {
            stage = .ready
            statusMessage = L10n.t("Todo listo. Pulsa Jugar.")
            checkForUpdate()
            startPeriodicUpdateChecksIfNeeded()
            if !Self.fontsAutoInstallAttempted {
                Self.fontsAutoInstallAttempted = true
                installFonts(silent: true)
            }
        }

        if let exe = gameExePath {
            gameFileCheckMessage = String(format: L10n.t("✔ Juego encontrado: %@"), "\((exe as NSString).lastPathComponent)")
        } else {
            gameFileCheckMessage = L10n.t("No se encontró el ejecutable del juego.")
        }
    }

    var updateCheckTimer: Timer?

    func startPeriodicUpdateChecksIfNeeded() {
        guard updateCheckTimer == nil else { return }
        let twoHours: TimeInterval = 2 * 60 * 60
        updateCheckTimer = Timer.scheduledTimer(withTimeInterval: twoHours, repeats: true) { [weak self] _ in
            guard let self, !self.isBusy else { return }
            self.checkForUpdate()
        }
    }

    deinit {
        updateCheckTimer?.invalidate()
        downloadPollTimer?.invalidate()
        watchdogTimer?.invalidate()
        terminateAllChildProcesses()
    }

    static func findWine() -> String? {
        let fm = FileManager.default
        for candidate in wineCandidates where fm.isExecutableFile(atPath: candidate) {
            return candidate
        }
        if let found = runShell("command -v wine64 || command -v wine"), !found.isEmpty {
            return found
        }
        return nil
    }

    static func detectWineVersion(wine: String) -> String? {
        let result = runShell("\"\(wine)\" --version")?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (result?.isEmpty ?? true) ? nil : result
    }

    static func findBrew() -> String? {
        let fm = FileManager.default
        for candidate in brewCandidates where fm.isExecutableFile(atPath: candidate) {
            return candidate
        }
        if let found = runShell("command -v brew"), !found.isEmpty {
            return found
        }
        return nil
    }

    static func findGameExe() -> String? {
        let fm = FileManager.default
        for dir in searchDirs {
            guard let enumerator = fm.enumerator(at: dir, includingPropertiesForKeys: nil) else { continue }
            for case let file as URL in enumerator {
                if file.lastPathComponent.lowercased() == exeName.lowercased() {
                    return file.path
                }
            }
        }
        return nil
    }

    func chooseExeManually(_ path: String) {
        Self.savedExePath = path
        log(String(format: L10n.t("✔ Juego seleccionado manualmente: %@"), "\(path)"))
        refresh()
    }

    func installShimIfNeeded(nextTo exePath: String) {
        guard let shim = Self.bundledShimURL else { return }
        let dest = URL(fileURLWithPath: exePath)
            .deletingLastPathComponent()
            .appendingPathComponent(Self.shimName)
        guard !FileManager.default.fileExists(atPath: dest.path) else { return }
        try? FileManager.default.copyItem(at: shim, to: dest)
    }
}
