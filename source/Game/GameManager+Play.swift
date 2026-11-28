import Foundation
import Combine
import SwiftUI
import AppKit
import UserNotifications

extension GameManager {
    func play() {
        guard let exe = gameExePath else { return }

        let isVanillaExe = gameExeFileName?.caseInsensitiveCompare(Self.exeName) == .orderedSame
        let args = isVanillaExe ? graphicsModes[selectedModeIndex].args : []

        runWithWine(exe: exe, extraArgs: args,
                    startMessage: L10n.t("El juego se está ejecutando..."),
                    startLog: L10n.t("Iniciando el juego... (la primera vez puede tardar un minuto)"))
    }

    func runDiagnosticMode() {
        guard let exe = gameExePath else { return }
        runWithWine(
            exe: exe,
            extraArgs: ["-force-d3d11", "-screen-width", "800", "-screen-height", "600", "-popupwindow"],
            startMessage: L10n.t("Ejecutando diagnóstico seguro..."),
            startLog: L10n.t("Iniciando modo de diagnóstico seguro (ventana chica, Direct3D 11, validación de Metal reducida)..."),
            forceSafeMetal: true
        )
    }

    func runWithWine(exe: String, extraArgs: [String], startMessage: String, startLog: String, forceSafeMetal: Bool = false) {
        guard let wine = winePath, !isBusy else { return }

        isBusy = true
        isPlaying = true
        statusMessage = startMessage
        statusLines.removeAll()
        log(startLog)

        let task = Process()
        task.executableURL = URL(fileURLWithPath: wine)
        task.arguments = [exe] + extraArgs
        task.currentDirectoryURL = URL(fileURLWithPath: exe).deletingLastPathComponent()

        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "")
        if env["WINEPREFIX"] == nil {
            env["WINEPREFIX"] = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".wine").path
        }
        env["WINEDEBUG"] = "err+all,fixme-all"
        env["WINEDLLOVERRIDES"] = "version=n,b"

        if reduceMetalValidation || forceSafeMetal {
            env["MTL_DEBUG_LAYER"] = "0"
            env["MTL_SHADER_VALIDATION"] = "0"
            env["METAL_DEVICE_WRAPPER_TYPE"] = "0"
        }

        if showMetalHUD {
            env["MTL_HUD_ENABLED"] = "1"
        }

        task.environment = env

        let sessionLog = Self.newSessionLogFile()
        currentSessionLogFile = sessionLog
        FileManager.default.createFile(atPath: sessionLog.path, contents: nil)
        guard let logHandle = FileHandle(forWritingAtPath: sessionLog.path) else {
            log(L10n.t("✘ No pude crear el archivo de registro."))
            isBusy = false
            isPlaying = false
            return
        }
        task.standardOutput = logHandle
        task.standardError = logHandle

        let startedAt = Date()

        task.terminationHandler = { [weak self] proc in
            logHandle.closeFile()
            DispatchQueue.main.async {
                self?.onGameExit(exitCode: proc.terminationStatus, startedAt: startedAt)
            }
        }

        do {
            try task.run()
            process = task
            startMetalLogCapture(writingTo: logHandle)
            startStuckGameWatchdog(logFile: sessionLog)
        } catch {
            log(String(format: L10n.t("✘ No se pudo iniciar: %@"), "\(error.localizedDescription)"))
            isBusy = false
            isPlaying = false
        }
    }

    func startStuckGameWatchdog(logFile: URL) {
        watchdogTimer?.invalidate()
        lastSessionLogSize = (try? FileManager.default.attributesOfItem(atPath: logFile.path))?[.size] as? Int ?? 0
        lastSessionLogActivityAt = Date()
        stuckGameHint = nil

        let gracePeriod: TimeInterval = 120
        let stuckThreshold: TimeInterval = 45
        let startedWatchingAt = Date()

        watchdogTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            guard let self else { return }
            guard Date().timeIntervalSince(startedWatchingAt) > gracePeriod else { return }

            let currentSize = (try? FileManager.default.attributesOfItem(atPath: logFile.path))?[.size] as? Int ?? self.lastSessionLogSize
            if currentSize != self.lastSessionLogSize {
                self.lastSessionLogSize = currentSize
                self.lastSessionLogActivityAt = Date()
                self.stuckGameHint = nil
                return
            }

            let idleFor = Date().timeIntervalSince(self.lastSessionLogActivityAt)
            if idleFor > stuckThreshold {
                self.stuckGameHint = String(format: L10n.t("El juego no ha mostrado actividad en el registro desde hace %@ segundos. Si parece congelado, puedes usar \"Forzar cierre\" abajo."), "\(Int(idleFor))")
            }
        }
    }

    func stopStuckGameWatchdog() {
        watchdogTimer?.invalidate()
        watchdogTimer = nil
        stuckGameHint = nil
    }

    func startMetalLogCapture(writingTo handle: FileHandle) {
        let predicate = """
        (eventMessage CONTAINS[c] "shader" OR eventMessage CONTAINS[c] "Metal" OR \
        eventMessage CONTAINS[c] "error" OR eventMessage CONTAINS[c] "failed") AND \
        processImagePath CONTAINS[c] "wine"
        """
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        task.arguments = ["stream", "--style", "compact", "--level", "debug", "--predicate", predicate]
        task.standardOutput = handle
        task.standardError = nil
        do {
            try task.run()
            metalLogProcess = task
        } catch {
        }
    }

    func onGameExit(exitCode: Int32, startedAt: Date) {
        isBusy = false
        isPlaying = false
        stopStuckGameWatchdog()
        metalLogProcess?.terminate()
        metalLogProcess = nil
        process = nil
        let elapsed = Date().timeIntervalSince(startedAt)
        let wineLog = Self.tail(currentSessionLogFile, lines: 80)

        if elapsed < 90 || exitCode != 0 {
            statusMessage = L10n.t("El juego se cerró pronto. Mira el diagnóstico abajo.")
            log(String(format: L10n.t("El juego terminó a los %@ segundos (código de salida %@)."), "\(Int(elapsed))", "\(exitCode)"))
            log("")
            log(L10n.t("== Qué puede estar pasando =="))
            for hint in Self.diagnose(wineLog) {
                log("• \(hint)")
            }
            log("")
            log(L10n.t("== Registro de WINE (últimas líneas) =="))
            log(wineLog)
        } else {
            statusMessage = L10n.t("Juego cerrado. ¡Hasta la próxima!")
            totalPlaySeconds += Int(elapsed)
            Self.savedTotalPlaySeconds = totalPlaySeconds
            playSessionCount += 1
            Self.savedPlaySessionCount = playSessionCount
            lastPlayedAt = Date()
            Self.savedLastPlayedAt = lastPlayedAt
        }
    }

    func openLog() {
        #if canImport(AppKit)
        NSWorkspace.shared.open(currentSessionLogFile)
        #endif
    }

    func openLogsFolder() {
        #if canImport(AppKit)
        NSWorkspace.shared.open(Self.logsDir)
        #endif
    }

    static func newSessionLogFile() -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let name = formatter.string(from: Date()) + ".log"

        let existing = (try? FileManager.default.contentsOfDirectory(
            at: logsDir, includingPropertiesForKeys: nil))?
            .filter { $0.pathExtension == "log" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent } ?? []
        let maxKept = 20
        if existing.count >= maxKept {
            for old in existing.prefix(existing.count - maxKept + 1) {
                try? FileManager.default.removeItem(at: old)
            }
        }

        return logsDir.appendingPathComponent(name)
    }

    func forceQuitGame() {
        guard let proc = process else {
            log(L10n.t("No hay ningún proceso del juego corriendo ahora mismo."))
            return
        }
        log(L10n.t("Forzando el cierre del juego..."))
        proc.terminate()

        let pid = proc.processIdentifier
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 2) {
            if proc.isRunning {
                kill(pid, SIGKILL)
            }
        }
    }
}
