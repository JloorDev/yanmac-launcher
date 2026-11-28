import Foundation
import Combine
import SwiftUI
import AppKit
import UserNotifications

extension GameManager {
    func installHomebrewInstructions() -> String {
        "/bin/bash -c \"$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\""
    }

    func openHomebrewInstallInTerminal() {
        let script = installHomebrewInstructions()
        runInTerminal(script)
    }

    func recheckHomebrew() {
        refresh()
        if brewPath == nil {
            homebrewCheckMessage = L10n.t("Todavía no encuentro Homebrew instalado. Si acabas de terminar el comando en Terminal, confirma que no se haya quedado esperando tu contraseña a la mitad, y que haya terminado sin errores en rojo.")
        } else {
            homebrewCheckMessage = nil
        }
    }

    // Mejor esfuerzo: brew puede dejar la instalación a medias, se puede reintentar. - JloorDev
    func cancelInstall() {
        guard isBusy, canCancelInstall else { return }
        installWasCancelled = true
        runningInstallProcess?.terminate()
        downloadTask?.terminate()
        downloadPollTimer?.invalidate()
        downloadPollTimer = nil
    }

    func installWine() {
        guard let brew = brewPath, !isBusy else { return }
        isBusy = true
        canCancelInstall = true
        installWasCancelled = false
        downloadProgressFraction = nil
        downloadProgressText = nil
        progressText = L10n.t("Paso 1 de 2: preparando el repositorio de WINE...")
        statusLines.removeAll()
        log(progressText)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let tapOK = self.runStreamed(brew, ["tap", Self.wineTap])
            if !tapOK && !self.installWasCancelled {
                DispatchQueue.main.async {
                    self.log(String(format: L10n.t("⚠ No pude agregar el repositorio %@. Revisa tu conexión a internet; intento instalar de todos modos."), "\(Self.wineTap)"))
                }
            }

            DispatchQueue.main.async {
                self.progressText = L10n.t("Paso 2 de 2: descargando e instalando WINE (Game Porting Toolkit)... esto puede tardar varios minutos.")
                self.downloadProgressFraction = nil
                self.downloadProgressText = nil
            }

            let installOK = self.installWasCancelled
                ? false
                : self.runStreamed(brew, ["install", "--cask", Self.wineCask]) { [weak self] line in
                    guard let self, let fraction = Self.parsePercentage(from: line) else { return }
                    self.downloadProgressFraction = fraction
                    self.downloadProgressText = "\(Int(fraction * 100))%"
                }

            DispatchQueue.main.async {
                self.finishWineInstall(installOK: installOK)
            }
        }
    }

    func finishWineInstall(installOK: Bool) {
        let cancelled = installWasCancelled
        isBusy = false
        canCancelInstall = false
        installWasCancelled = false
        downloadProgressFraction = nil
        downloadProgressText = nil
        if cancelled {
            log(L10n.t("Instalación de WINE cancelada."))
            return
        }
        refresh()
        if winePath != nil {
            log(L10n.t("✔ WINE instalado correctamente."))
            notify(L10n.t("WINE instalado"), L10n.t("Ya puedes continuar con el juego."))
        } else {
            log(String(format: L10n.t("✘ No pude confirmar que WINE haya quedado instalado. Revisa el mensaje de arriba. Causas comunes: sin internet, poco espacio en disco (el paquete pesa ~1 GB), o que Homebrew haya cambiado el nombre del paquete (%@) — en ese caso abre un issue en GitHub."), "\(Self.wineCask)"))
            notify(L10n.t("Falló la instalación de WINE"), L10n.t("Revisa el mensaje en la app para más detalles."))
        }
    }

    func runStreamed(_ executable: String, _ arguments: [String], onLine: ((String) -> Void)? = nil) -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: executable)
        task.arguments = arguments
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            let lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
            DispatchQueue.main.async {
                for line in lines {
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    guard !trimmed.isEmpty else { continue }
                    self?.log(trimmed)
                    onLine?(trimmed)
                }
            }
        }

        DispatchQueue.main.async { [weak self] in self?.runningInstallProcess = task }

        do {
            try task.run()
        } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            DispatchQueue.main.async { [weak self] in
                self?.log(String(format: L10n.t("✘ No pude ejecutar %@: %@"), "\(executable)", "\(error.localizedDescription)"))
                self?.runningInstallProcess = nil
            }
            return false
        }
        task.waitUntilExit()
        pipe.fileHandleForReading.readabilityHandler = nil
        DispatchQueue.main.async { [weak self] in self?.runningInstallProcess = nil }
        return task.terminationStatus == 0
    }
}
