import Foundation
import CryptoKit
import Combine
import SwiftUI
import AppKit
import UserNotifications

extension GameManager {
    func log(_ text: String) {
        statusLines.append(text)
    }

    func clearLog() {
        statusLines.removeAll()
    }

    func copyLogToClipboard() {
        #if canImport(AppKit)
        let text = statusLines.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }

    func copyDiagnosticReportToClipboard() {
        #if canImport(AppKit)
        let macOS = ProcessInfo.processInfo.operatingSystemVersionString
        let wine = wineVersionString ?? "no detectado"
        let profile = GraphicsProfile.allCases.first {
            $0.graphicsModeIndex == selectedModeIndex && $0.reduceMetalValidation == reduceMetalValidation
        }?.label ?? "Personalizado"
        let lastLog = Self.tail(currentSessionLogFile, lines: 40)

        let report = """
            YanMac Launcher \(Self.appVersionString)
            macOS: \(macOS)
            WINE: \(wine)
            Perfil de gráficos: \(profile) (modo: \(graphicsModes[selectedModeIndex].label), validación de Metal reducida: \(reduceMetalValidation ? "sí" : "no"))

            Últimas líneas del registro:
            \(lastLog.isEmpty ? "(sin registro todavía — juega una vez antes de reportar)" : lastLog)
            """

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        reportCopiedMessage = L10n.t("✔ Copiado. Pégalo donde quieras reportar el problema.")
        #endif
    }

    static func tail(_ url: URL, lines: Int) -> String {
        guard let content = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        let allLines = content.split(separator: "\n", omittingEmptySubsequences: false)
        return allLines.suffix(lines).joined(separator: "\n")
    }

    static func runShell(_ command: String) -> String? {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/zsh")
        task.arguments = ["-l", "-c", command]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            return nil
        }
    }

    static func runProcess(_ executable: String, _ arguments: [String]) throws {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: executable)
        task.arguments = arguments
        try task.run()
        task.waitUntilExit()
        if task.terminationStatus != 0 {
            throw NSError(
                domain: "YansimLauncher",
                code: Int(task.terminationStatus),
                userInfo: [NSLocalizedDescriptionKey: String(format: L10n.t("%@ terminó con código %@"), "\(executable)", "\(task.terminationStatus)")]
            )
        }
    }

    static func runProcessCapture(_ executable: String, _ arguments: [String]) -> String {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: executable)
        task.arguments = arguments
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8) ?? ""
        } catch {
            return String(format: L10n.t("No se pudo ejecutar %@: %@"), "\(executable)", "\(error.localizedDescription)")
        }
    }

    static func parsePercentage(from line: String) -> Double? {
        guard let regex = try? NSRegularExpression(pattern: #"(\d{1,3}(?:\.\d+)?)\s*%"#) else { return nil }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        guard let match = regex.firstMatch(in: line, range: range),
              let numberRange = Range(match.range(at: 1), in: line),
              let value = Double(line[numberRange]) else { return nil }
        return min(1.0, max(0.0, value / 100.0))
    }

    static func zipEntryNames(_ zipPath: String, timeout: TimeInterval = 20) -> [String]? {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        task.arguments = ["-Z1", zipPath]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice

        let semaphore = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in semaphore.signal() }

        do {
            try task.run()
        } catch {
            return nil
        }

        if semaphore.wait(timeout: .now() + timeout) == .timedOut {
            task.terminate()
            return nil
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        let names = text.components(separatedBy: "\n").filter { !$0.isEmpty }
        return names.isEmpty ? nil : names
    }

    static func sha256Hex(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try? handle.read(upToCount: 4 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    // Se revisan las rutas antes de extraer: un .zip con "../" o rutas absolutas
    // podría escribir fuera de la carpeta destino. - JloorDev
    static func unsafeZipEntry(in names: [String]) -> String? {
        names.first { $0.hasPrefix("/") || $0.split(separator: "/").contains("..") }
    }

    static func zipContainsSymlinks(_ zipPath: String) -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        task.arguments = ["-Z", zipPath]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        guard (try? task.run()) != nil else { return true }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard let text = String(data: data, encoding: .utf8) else { return true }
        return text.split(separator: "\n").contains { $0.hasPrefix("l") }
    }

    static func verifyZipIntegrity(_ zipPath: String, timeout: TimeInterval = 20) -> Bool {
        guard FileManager.default.fileExists(atPath: zipPath) else { return false }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        task.arguments = ["-t", zipPath]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice

        let semaphore = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in semaphore.signal() }

        do {
            try task.run()
        } catch {
            return false
        }

        if semaphore.wait(timeout: .now() + timeout) == .timedOut {
            task.terminate()
            return true
        }

        return task.terminationStatus == 0
    }

    static func unzipWithProgress(_ zipPath: String, to destPath: String, rejectSymlinks: Bool = false, onProgress: @escaping (_ extracted: Int, _ total: Int?) -> Void) throws {
        let names = zipEntryNames(zipPath, timeout: 20)
        let total = names?.count
        if let names, let bad = unsafeZipEntry(in: names) {
            throw NSError(domain: "YansimLauncher", code: 1, userInfo: [
                NSLocalizedDescriptionKey: String(format: L10n.t("El .zip tiene una ruta insegura (%@) y no se extrajo."), bad)
            ])
        }
        if rejectSymlinks, zipContainsSymlinks(zipPath) {
            throw NSError(domain: "YansimLauncher", code: 2, userInfo: [
                NSLocalizedDescriptionKey: L10n.t("El .zip contiene enlaces simbólicos y no se extrajo.")
            ])
        }

        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        task.arguments = ["-x", "-k", "-V", zipPath, destPath]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe

        var extracted = 0
        let lock = NSLock()
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            let lineCount = text.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
            guard lineCount > 0 else { return }
            lock.lock()
            extracted += lineCount
            let extractedSoFar = extracted
            lock.unlock()
            onProgress(extractedSoFar, total)
        }

        try task.run()
        task.waitUntilExit()
        pipe.fileHandleForReading.readabilityHandler = nil
        guard task.terminationStatus == 0 else {
            throw NSError(
                domain: "YansimLauncher",
                code: Int(task.terminationStatus),
                userInfo: [NSLocalizedDescriptionKey: String(format: L10n.t("ditto terminó con código %@"), "\(task.terminationStatus)")]
            )
        }
    }

    func runInTerminal(_ command: String) {
        #if canImport(AppKit)
        let escaped = command.replacingOccurrences(of: "\"", with: "\\\"")
        let appleScript = """
            tell application "Terminal"
                activate
                do script "\(escaped)"
            end tell
            """
        var error: NSDictionary?
        if let script = NSAppleScript(source: appleScript) {
            script.executeAndReturnError(&error)
        }
        #endif
    }
}
