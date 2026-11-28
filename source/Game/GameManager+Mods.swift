import Foundation
import Combine
import SwiftUI
import AppKit
import UserNotifications

extension GameManager {
    static let vanillaBackupFolderName = ".vanilla-backup"

    var modsDir: URL? {
        guard let exe = gameExePath else { return nil }
        return URL(fileURLWithPath: exe).deletingLastPathComponent().appendingPathComponent("Mods")
    }

    var gameFolderURL: URL? {
        gameExePath.map { URL(fileURLWithPath: $0).deletingLastPathComponent() }
    }

    var gameExeFileName: String? {
        gameExePath.map { URL(fileURLWithPath: $0).lastPathComponent }
    }

    func refreshAvailableExecutables() {
        guard let folder = gameFolderURL else { availableExecutables = []; return }
        let contents = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        availableExecutables = contents
            .map { $0.lastPathComponent }
            .filter { $0.lowercased().hasSuffix(".exe") }
            .sorted()
    }

    static var savedEnabledModIDs: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "YansimLauncher.enabledModIDs") ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: "YansimLauncher.enabledModIDs") }
    }

    func refreshMods() {
        guard let dir = modsDir else { mods = []; return }
        let fm = FileManager.default
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let enabledIDs = Self.savedEnabledModIDs
        let contents = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
        mods = contents
            .filter { $0.lastPathComponent != Self.vanillaBackupFolderName && !$0.lastPathComponent.hasPrefix(".") }
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
            .map { url in ModEntry(id: url.lastPathComponent, isEnabled: enabledIDs.contains(url.lastPathComponent), itemURL: url) }
            .sorted { $0.id.localizedCaseInsensitiveCompare($1.id) == .orderedAscending }
    }

    func importMods(from urls: [URL]) {
        guard !isBusy, !isImportingMods else { return }
        guard let dir = modsDir else {
            log(L10n.t("✘ No pude importar el mod: todavía no se detectó el .exe del juego."))
            return
        }
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            log(String(format: L10n.t("✘ No pude crear la carpeta de Mods en %@: %@"), "\(dir.path)", "\(error.localizedDescription)"))
            return
        }

        isImportingMods = true
        modImportMessage = nil
        modImportProgressFraction = 0
        modImportProgressText = nil

        let scopedURLs: [(url: URL, needsStop: Bool)] = urls.map { url in
            (url, url.startAccessingSecurityScopedResource())
        }
        let total = scopedURLs.count

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var importedCount = 0

            for (index, entry) in scopedURLs.enumerated() {
                let url = entry.url
                defer { if entry.needsStop { url.stopAccessingSecurityScopedResource() } }

                let baseName = url.pathExtension.lowercased() == "zip"
                    ? url.deletingPathExtension().lastPathComponent
                    : url.lastPathComponent
                let destFolder = Self.uniqueURL(in: dir, baseName: baseName)

                DispatchQueue.main.async {
                    self?.modImportProgressText = total > 1 ? "\(baseName) (\(index + 1) de \(total))" : baseName
                }

                do {
                    try fm.createDirectory(at: destFolder, withIntermediateDirectories: true)
                    if url.pathExtension.lowercased() == "zip" {
                        try Self.unzipWithProgress(url.path, to: destFolder.path, rejectSymlinks: true) { extracted, zipTotal in
                            guard let zipTotal, zipTotal > 0 else { return }
                            let fraction = min(1.0, Double(extracted) / Double(zipTotal))
                            DispatchQueue.main.async {
                                self?.modImportProgressFraction = (Double(index) + fraction) / Double(total)
                            }
                        }
                    } else if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                        for item in try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) {
                            try fm.copyItem(at: item, to: destFolder.appendingPathComponent(item.lastPathComponent))
                        }
                    } else {
                        try fm.copyItem(at: url, to: destFolder.appendingPathComponent(url.lastPathComponent))
                    }
                    Self.flattenSingleWrapperFolder(destFolder)
                    importedCount += 1
                } catch {
                    try? fm.removeItem(at: destFolder)
                    DispatchQueue.main.async {
                        self?.log(String(format: L10n.t("✘ No pude importar \"%@\": %@"), "\(url.lastPathComponent)", "\(error.localizedDescription)"))
                    }
                }

                DispatchQueue.main.async {
                    self?.modImportProgressFraction = Double(index + 1) / Double(total)
                }
            }

            DispatchQueue.main.async {
                guard let self else { return }
                self.isImportingMods = false
                self.modImportProgressFraction = nil
                self.modImportProgressText = nil
                self.modImportMessage = importedCount > 0
                    ? String(format: L10n.t("✔ %@ mod(s) agregado(s). Actívalo(s) para instalarlos sobre el juego."), "\(importedCount)")
                    : L10n.t("No se pudo agregar ningún mod. Revisa la Consola para más detalles.")
                self.refreshMods()
            }
        }
    }

    static func flattenSingleWrapperFolder(_ folder: URL) {
        let fm = FileManager.default
        for _ in 0..<3 {
            guard let items = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey]) else { return }
            let visible = items.filter { !$0.lastPathComponent.hasPrefix(".") }
            guard visible.count == 1,
                  (try? visible[0].resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { return }
            let wrapper = visible[0]
            let inner = (try? fm.contentsOfDirectory(at: wrapper, includingPropertiesForKeys: nil)) ?? []
            for item in inner {
                try? fm.moveItem(at: item, to: folder.appendingPathComponent(item.lastPathComponent))
            }
            try? fm.removeItem(at: wrapper)
        }
    }

    static func uniqueURL(in dir: URL, baseName: String) -> URL {
        let fm = FileManager.default
        var candidate = dir.appendingPathComponent(baseName)
        var attempt = 2
        while fm.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent("\(baseName) \(attempt)")
            attempt += 1
        }
        return candidate
    }

    static func relativeFilePaths(in folder: URL) -> [String] {
        guard let enumerator = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: [.isDirectoryKey]
        ) else { return [] }
        let basePath = folder.path
        var result: [String] = []
        for case let url as URL in enumerator {
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
            guard !isDir else { continue }
            var relative = url.path
            if relative.hasPrefix(basePath) {
                relative = String(relative.dropFirst(basePath.count))
                if relative.hasPrefix("/") { relative.removeFirst() }
            }
            result.append(relative)
        }
        return result
    }

    func reapplyMods() {
        guard let gameFolder = gameFolderURL, let dir = modsDir else { return }
        let fm = FileManager.default
        let backupDir = dir.appendingPathComponent(Self.vanillaBackupFolderName)
        try? fm.createDirectory(at: backupDir, withIntermediateDirectories: true)

        let modFolders = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey]))?
            .filter { $0.lastPathComponent != Self.vanillaBackupFolderName && !$0.lastPathComponent.hasPrefix(".") }
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true } ?? []

        var pathsByMod: [String: [String]] = [:]
        var allPaths = Set<String>()
        for folder in modFolders {
            let paths = Self.relativeFilePaths(in: folder)
            pathsByMod[folder.lastPathComponent] = paths
            allPaths.formUnion(paths)
        }

        for relPath in allPaths {
            let backupPath = backupDir.appendingPathComponent(relPath)
            let neverExistedMarker = URL(fileURLWithPath: backupPath.path + ".neverexisted")
            guard !fm.fileExists(atPath: backupPath.path), !fm.fileExists(atPath: neverExistedMarker.path) else { continue }

            let current = gameFolder.appendingPathComponent(relPath)
            try? fm.createDirectory(at: backupPath.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: current.path) {
                try? fm.copyItem(at: current, to: backupPath)
            } else {
                fm.createFile(atPath: neverExistedMarker.path, contents: nil)
            }
        }

        for relPath in allPaths {
            let target = gameFolder.appendingPathComponent(relPath)
            let backupPath = backupDir.appendingPathComponent(relPath)
            try? fm.removeItem(at: target)
            if fm.fileExists(atPath: backupPath.path) {
                try? fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? fm.copyItem(at: backupPath, to: target)
            }
        }

        let enabledIDs = Self.savedEnabledModIDs
        var extraExeNames: [String] = []
        for folder in modFolders.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let id = folder.lastPathComponent
            guard enabledIDs.contains(id) else { continue }
            let paths = pathsByMod[id] ?? []
            if paths.isEmpty {
                log(String(format: L10n.t("⚠️ El mod \"%@\" no tiene ningún archivo adentro — revisa que la carpeta \"Mods/%@\" no esté vacía."), "\(id)", "\(id)"))
                continue
            }
            var copied = 0
            var failed: [String] = []
            for relPath in paths {
                let source = folder.appendingPathComponent(relPath)
                let target = gameFolder.appendingPathComponent(relPath)
                do {
                    try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                    if fm.fileExists(atPath: target.path) {
                        try fm.removeItem(at: target)
                    }
                    try fm.copyItem(at: source, to: target)
                    copied += 1
                } catch {
                    failed.append("\(relPath) (\(error.localizedDescription))")
                }
                if relPath.lowercased().hasSuffix(".exe"), !relPath.contains("/") {
                    let exeName = (relPath as NSString).lastPathComponent
                    let currentExeName = gameExePath.map { (URL(fileURLWithPath: $0).lastPathComponent) }
                    if exeName != currentExeName { extraExeNames.append(exeName) }
                }
            }
            log(String(format: L10n.t("✔ Mod \"%@\" aplicado: %@ de %@ archivo(s) copiado(s) sobre el juego."), "\(id)", "\(copied)", "\(paths.count)"))
            for f in failed {
                log(String(format: L10n.t("✘ No se pudo copiar %@ del mod \"%@\"."), "\(f)", "\(id)"))
            }
        }

        refreshAvailableExecutables()

        if !extraExeNames.isEmpty {
            let names = extraExeNames.sorted().joined(separator: ", ")
            modImportMessage = String(format: L10n.t("Este mod trae su propio ejecutable (%@). Elígelo en el desplegable \"Jugar con\" de la sección Jugar para que el mod tenga efecto."), "\(names)")
        }
    }

    func toggleMod(_ mod: ModEntry) {
        let enabled: Set<String> = mod.isEnabled ? [] : [mod.id]
        Self.savedEnabledModIDs = enabled
        reapplyMods()
        refreshMods()
    }

    func disableAllMods() {
        guard !Self.savedEnabledModIDs.isEmpty else { return }
        Self.savedEnabledModIDs = []
        reapplyMods()
        refreshMods()
    }

    func deleteMod(_ mod: ModEntry) {
        var enabled = Self.savedEnabledModIDs
        let wasEnabled = enabled.contains(mod.id)
        enabled.remove(mod.id)
        Self.savedEnabledModIDs = enabled
        if wasEnabled { reapplyMods() }

        do {
            try FileManager.default.removeItem(at: mod.itemURL)
        } catch {
            log(String(format: L10n.t("✘ No pude quitar el mod \"%@\": %@"), "\(mod.id)", "\(error.localizedDescription)"))
        }
        refreshMods()
    }

    func openModsFolder() {
        #if canImport(AppKit)
        guard let dir = modsDir else {
            log(L10n.t("✘ No pude abrir la carpeta de Mods: todavía no se detectó el .exe del juego."))
            return
        }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            log(String(format: L10n.t("✘ No pude crear la carpeta de Mods en %@: %@"), "\(dir.path)", "\(error.localizedDescription)"))
            return
        }
        if !NSWorkspace.shared.open(dir) {
            log(String(format: L10n.t("✘ No pude abrir la carpeta de Mods en Finder (%@)."), "\(dir.path)"))
        }
        #endif
    }
}
