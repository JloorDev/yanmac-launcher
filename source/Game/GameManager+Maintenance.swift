import Foundation
import Combine
import SwiftUI
import AppKit
import UserNotifications

extension GameManager {
    func verifyGameFiles() {
        guard let exe = gameExePath, !isBusy, !isVerifying else { return }
        isVerifying = true
        verifyResults = nil
        verifyProgressFraction = 0

        let gameFolder = URL(fileURLWithPath: exe).deletingLastPathComponent()
        let exeBaseName = (exe as NSString).lastPathComponent
            .replacingOccurrences(of: ".exe", with: "", options: .caseInsensitive)
        let dataFolderName = "\(exeBaseName)_Data"
        let dataFolder = gameFolder.appendingPathComponent(dataFolderName)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let fm = FileManager.default
            var results: [String] = []

            let knownHashes = Self.coreFileHashes
            for name in Self.coreFileNames(exe: exe) {
                let url = gameFolder.appendingPathComponent(name)
                guard fm.fileExists(atPath: url.path) else {
                    results.append("✘ Falta \(name)")
                    continue
                }
                if let expected = knownHashes[name], Self.sha256Hex(of: url) != expected {
                    results.append(String(format: L10n.t("✘ %@ cambió desde la descarga (¿un mod activo o un archivo dañado?)"), "\(name)"))
                } else {
                    results.append("✔ \(name)")
                }
            }

            guard fm.fileExists(atPath: dataFolder.path) else {
                results.append(String(format: L10n.t("✘ Falta la carpeta %@"), "\(dataFolderName)"))
                DispatchQueue.main.async { self?.finishVerify(results: results) }
                return
            }

            let allFiles: [URL] = (fm.enumerator(at: dataFolder, includingPropertiesForKeys: [.isRegularFileKey])
                .map { Array($0) } ?? [])
                .compactMap { $0 as? URL }
                .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true }

            let total = allFiles.count
            var emptyFiles: [String] = []
            for (index, fileURL) in allFiles.enumerated() {
                let size = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                if size == 0 {
                    emptyFiles.append(fileURL.lastPathComponent)
                }
                if total > 0, index % 25 == 0 || index == total - 1 {
                    let fraction = Double(index + 1) / Double(total)
                    DispatchQueue.main.async { self?.verifyProgressFraction = fraction }
                }
            }

            results.append("✔ Carpeta \(dataFolderName) (\(total) archivo(s) revisado(s))")
            if !emptyFiles.isEmpty {
                let preview = emptyFiles.prefix(5).joined(separator: ", ")
                let suffix = emptyFiles.count > 5 ? "…" : ""
                results.append(String(format: L10n.t("✘ %@ archivo(s) vacío(s) o corrupto(s): %@"), "\(emptyFiles.count)", preview + suffix))
            }

            if knownHashes.isEmpty, !results.contains(where: { $0.hasPrefix("✘") }) {
                self?.recordCoreFileHashes()
            }
            DispatchQueue.main.async { self?.finishVerify(results: results) }
        }
    }

    func finishVerify(results: [String]) {
        var results = results
        let hasProblems = results.contains { $0.hasPrefix("✘") }
        results.append("")
        results.append(hasProblems
            ? L10n.t("Falta algo. Usa 'Reinstalar el juego' para descargarlo de nuevo.")
            : L10n.t("Todo parece estar en orden."))

        verifyResults = results
        isVerifying = false
        verifyProgressFraction = nil
        log(L10n.t("== Verificación de archivos del juego =="))
        for line in results { log(line) }
        notify(
            L10n.t("Verificación de archivos terminada"),
            hasProblems ? L10n.t("Falta algo — revisa Herramientas para más detalles.") : L10n.t("Todo parece estar en orden.")
        )
    }

    func resetGameSettings() {
        guard let wine = winePath, !isBusy, !isResettingSettings else { return }
        isResettingSettings = true
        resetSettingsMessage = nil
        log(L10n.t("Restableciendo los ajustes del juego a los valores de fábrica..."))

        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "")
        env["WINEPREFIX"] = Self.winePrefixPath.path
        env["WINEDEBUG"] = "-all"

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let deletedCount = Self.deleteYandereRegistryKeys(wine: wine, env: env)

            DispatchQueue.main.async {
                guard let self else { return }
                self.isResettingSettings = false
                if deletedCount > 0 {
                    self.resetSettingsMessage = L10n.t("✔ Ajustes del juego restablecidos.")
                    self.log(String(format: L10n.t("✔ Se borraron %@ clave(s) de configuración. La próxima vez que abras el juego, va a pedir configurar todo de nuevo (resolución, gráficos, controles), como la primera vez."), "\(deletedCount)"))
                    self.notify(L10n.t("Ajustes del juego restablecidos"), L10n.t("El juego va a abrir \"de fábrica\" la próxima vez."))
                } else {
                    self.resetSettingsMessage = L10n.t("No encontré ajustes guardados para borrar.")
                    self.log(L10n.t("No encontré ninguna clave de configuración del juego en el registro. Puede que ya esté en su configuración por defecto, o que el juego guarde sus ajustes de otra forma."))
                }
            }
        }
    }

    static func findYandereRegistryKeys() -> [String] {
        let userRegPath = winePrefixPath.appendingPathComponent("user.reg")
        guard let contents = try? String(contentsOf: userRegPath, encoding: .utf8) else { return [] }

        var keys: [String] = []
        for line in contents.components(separatedBy: "\n") {
            guard line.hasPrefix("["), let closeIndex = line.firstIndex(of: "]") else { continue }
            let rawKey = String(line[line.index(after: line.startIndex)..<closeIndex])
            let key = rawKey.replacingOccurrences(of: "\\\\", with: "\\")
            guard key.lowercased().hasPrefix("software\\"), key.lowercased().contains("yandere") else { continue }

            let parts = key.components(separatedBy: "\\")
            guard parts.count >= 2 else { continue }
            let topLevel = parts[0] + "\\" + parts[1]
            if !keys.contains(topLevel) {
                keys.append(topLevel)
            }
        }
        return keys
    }

    static func deleteYandereRegistryKeys(wine: String, env: [String: String]) -> Int {
        var deletedCount = 0
        for key in findYandereRegistryKeys() {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: wine)
            task.arguments = ["reg", "delete", "HKEY_CURRENT_USER\\" + key, "/f"]
            task.environment = env
            task.standardOutput = FileHandle.nullDevice
            task.standardError = FileHandle.nullDevice
            do {
                try task.run()
                task.waitUntilExit()
                if task.terminationStatus == 0 {
                    deletedCount += 1
                }
            } catch {
            }
        }
        return deletedCount
    }

    static func findWinetricks() -> String? {
        let fm = FileManager.default
        for candidate in winetricksCandidates where fm.isExecutableFile(atPath: candidate) {
            return candidate
        }
        if let found = runShell("command -v winetricks"), !found.isEmpty {
            return found
        }
        return nil
    }

    static func findOrInstallWinetricks(logLine: @escaping (String) -> Void) -> String? {
        if let found = findWinetricks() { return found }
        guard let brew = findBrew() else { return nil }
        logLine(L10n.t("winetricks no estaba instalado. Instalándolo con Homebrew..."))
        let installResult = runProcessCapture(brew, ["install", "winetricks", "cabextract"])
        logLine(installResult)
        return findWinetricks()
    }

    func installFonts(verb: String = "allfonts", silent: Bool = false) {
        guard !isBusy, !isInstallingFonts else { return }
        isInstallingFonts = true
        fontsInstallMessage = nil
        if !silent {
            log(String(format: L10n.t("Instalando fuentes de Windows (%@) para arreglar texto que no aparece..."), "\(verb)"))
        }

        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "")
        env["WINEPREFIX"] = Self.winePrefixPath.path

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let winetricks = Self.findOrInstallWinetricks(logLine: { line in
                DispatchQueue.main.async { self?.log(line) }
            }) else {
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.isInstallingFonts = false
                    self.fontsInstallMessage = L10n.t("No pude instalar winetricks. Revisa la Consola para más detalles.")
                    self.log(L10n.t("✘ No pude instalar las fuentes de Windows (no encontré ni pude instalar winetricks)."))
                }
                return
            }

            let result = Self.runProcessCapture(winetricks, ["-q", verb])

            DispatchQueue.main.async {
                guard let self else { return }
                self.isInstallingFonts = false
                self.log(result)
                if result.lowercased().contains("error") {
                    self.fontsInstallMessage = L10n.t("Algo falló al instalar las fuentes. Revisa la Consola para más detalles.")
                    self.log(String(format: L10n.t("✘ winetricks reportó un error instalando %@."), "\(verb)"))
                    if !silent {
                        self.notify(L10n.t("Falló la instalación de fuentes"), L10n.t("Revisa la Consola para más detalles."))
                    }
                } else {
                    self.fontsInstallMessage = String(format: L10n.t("✔ Fuentes instaladas (%@)."), "\(verb)")
                    self.log(String(format: L10n.t("✔ %@ instalado en el WINEPREFIX."), "\(verb)"))
                    if !silent {
                        self.notify(L10n.t("Fuentes de Windows instaladas"), L10n.t("Abre el juego de nuevo para ver si el texto ya aparece."))
                    }
                }
            }
        }
    }
}
