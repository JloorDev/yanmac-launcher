import Foundation
import Combine
import SwiftUI
import AppKit
import UserNotifications

extension GameManager {
    func downloadGame() {
        guard !isBusy else { return }
        isBusy = true
        canCancelInstall = true
        installWasCancelled = false
        downloadProgressFraction = nil
        downloadProgressText = nil
        progressText = L10n.t("Descargando Yandere Simulator...")
        statusLines.removeAll()
        log(progressText)

        let zipPath = Self.appDir.appendingPathComponent("yansim.zip")
        try? FileManager.default.removeItem(at: zipPath)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let remoteSignature = Self.remoteFileSignature(Self.downloadURL)
            let expectedTotal = remoteSignature?.size

            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
            // no-cache para no bajar una copia vieja de algún CDN. - JloorDev
            task.arguments = [
                "-L", "--fail",
                "-H", "Cache-Control: no-cache",
                "-H", "Pragma: no-cache",
                "-o", zipPath.path, Self.downloadURL
            ]

            DispatchQueue.main.async {
                self.downloadTask = task
                self.startDownloadProgressPolling(fileURL: zipPath, expectedTotal: expectedTotal)
            }

            do {
                try task.run()
            } catch {
                DispatchQueue.main.async {
                    self.finishDownload(success: false, message: String(format: L10n.t("No pude iniciar la descarga: %@"), "\(error.localizedDescription)"))
                }
                return
            }
            task.waitUntilExit()
            DispatchQueue.main.async { self.stopDownloadProgressPolling() }

            if self.installWasCancelled {
                DispatchQueue.main.async { self.finishDownload(success: false, cancelled: true) }
                return
            }
            guard task.terminationStatus == 0 else {
                DispatchQueue.main.async {
                    self.finishDownload(success: false, message: Self.curlFailureMessage(task.terminationStatus))
                }
                return
            }

            DispatchQueue.main.async {
                self.log(L10n.t("Descarga completa. Comprobando que el archivo esté íntegro..."))
                self.progressText = L10n.t("Comprobando descarga...")
                self.downloadProgressFraction = nil
                self.downloadProgressText = nil
            }

            // Sin esta comprobación un .zip cortado se extraía igual y dejaba la
            // carpeta del juego incompleta, con síntomas difíciles de diagnosticar. - JloorDev
            guard Self.verifyZipIntegrity(zipPath.path) else {
                try? FileManager.default.removeItem(at: zipPath)
                DispatchQueue.main.async {
                    self.finishDownload(success: false, message: L10n.t("El archivo descargado llegó incompleto o dañado. Vuelve a intentar la descarga."))
                }
                return
            }

            DispatchQueue.main.async {
                self.log(L10n.t("Archivo íntegro. Extrayendo..."))
                self.progressText = "Extrayendo..."
            }

            if let attrs = try? FileManager.default.attributesOfItem(atPath: zipPath.path),
               let size = attrs[.size] as? Int {
                Self.lastDownloadedSize = size
            }
            Self.lastDownloadedLastModified = remoteSignature?.lastModified

            do {
                try Self.unzipWithProgress(zipPath.path, to: Self.gameDir.path) { extracted, total in
                    DispatchQueue.main.async {
                        if let total, total > 0 {
                            let fraction = min(1.0, Double(extracted) / Double(total))
                            self.downloadProgressFraction = fraction
                            self.downloadProgressText = "\(Int(fraction * 100))% (\(extracted) de \(total) archivos)"
                        } else {
                            self.downloadProgressFraction = nil
                            self.downloadProgressText = String(format: L10n.t("%@ archivos extraídos..."), "\(extracted)")
                        }
                    }
                }
                try? FileManager.default.removeItem(at: zipPath)
                DispatchQueue.main.async { self.finishDownload(success: true) }
            } catch {
                DispatchQueue.main.async {
                    self.finishDownload(success: false, message: String(format: L10n.t("Falló la extracción: %@"), "\(error.localizedDescription)"))
                }
            }
        }
    }

    func startDownloadProgressPolling(fileURL: URL, expectedTotal: Int?) {
        downloadPollTimer?.invalidate()
        downloadPollTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            guard let self else { return }
            let size = (try? FileManager.default.attributesOfItem(atPath: fileURL.path))?[.size] as? Int ?? 0
            if let total = expectedTotal, total > 0 {
                self.downloadProgressFraction = min(1.0, Double(size) / Double(total))
                self.downloadProgressText = "\(Self.formatBytes(size)) de \(Self.formatBytes(total))"
            } else {
                self.downloadProgressFraction = nil
                self.downloadProgressText = "\(Self.formatBytes(size)) descargados"
            }
        }
    }

    func stopDownloadProgressPolling() {
        downloadPollTimer?.invalidate()
        downloadPollTimer = nil
    }

    func finishDownload(success: Bool, cancelled: Bool = false, message: String? = nil) {
        isBusy = false
        canCancelInstall = false
        downloadTask = nil
        downloadProgressFraction = nil
        downloadProgressText = nil
        installWasCancelled = false
        if cancelled {
            log(L10n.t("Descarga cancelada."))
            try? FileManager.default.removeItem(at: Self.appDir.appendingPathComponent("yansim.zip"))
            return
        }
        if success {
            updateAvailable = false
            refresh()
            recordCoreFileHashes()
            log(String(format: L10n.t("✔ Juego instalado en %@"), "\(Self.gameDir.path)"))
            notify(L10n.t("Yandere Simulator instalado"), L10n.t("El juego ya está listo para jugar."))
        } else {
            log("✘ \(message ?? L10n.t("Falló la descarga o la extracción."))")
        }
    }

    static func coreFileNames(exe: String) -> [String] {
        [(exe as NSString).lastPathComponent, "UnityPlayer.dll", shimName]
    }

    // Hashes de los archivos clave guardados al instalar; luego "Verificar
    // archivos" los compara para detectar cambios o corrupción. - JloorDev
    func recordCoreFileHashes(only names: [String]? = nil) {
        guard let exe = gameExePath else { return }
        let folder = URL(fileURLWithPath: exe).deletingLastPathComponent()
        let targets = names ?? Self.coreFileNames(exe: exe)
        DispatchQueue.global(qos: .utility).async {
            var hashes = Self.coreFileHashes
            for name in targets {
                if let hash = Self.sha256Hex(of: folder.appendingPathComponent(name)) { hashes[name] = hash }
            }
            Self.coreFileHashes = hashes
        }
    }

    static func curlFailureMessage(_ code: Int32) -> String {
        switch code {
        case 6, 7: return L10n.t("No pude conectarme a yanderesimulator.com. Revisa tu conexión a internet y vuelve a intentar.")
        case 35, 51, 58, 60: return L10n.t("El certificado de seguridad de yanderesimulator.com no es de confianza. Suele pasar cuando una red (escuela, trabajo o proveedor) inspecciona el tráfico y bloquea el sitio. Prueba con otra red, como los datos del teléfono, o descarga el .zip por tu cuenta y usa 'Ya lo tengo, elegir el .exe...'.")
        case 22: return L10n.t("El servidor rechazó la descarga (el enlace pudo haber cambiado). Intenta más tarde o abre un issue en GitHub.")
        case 23: return L10n.t("No pude guardar el archivo: probablemente no hay espacio suficiente en el disco (el juego pesa unos 3.5 GB).")
        case 28: return L10n.t("La descarga tardó demasiado y se cortó. Vuelve a intentar.")
        default: return String(format: L10n.t("Falló la descarga (código %@)."), "\(code)")
        }
    }

    static func formatBytes(_ bytes: Int) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: Int64(bytes))
    }

    func repairShim() {
        guard let exe = gameExePath else { return }
        let dest = URL(fileURLWithPath: exe)
            .deletingLastPathComponent()
            .appendingPathComponent(Self.shimName)
        try? FileManager.default.removeItem(at: dest)
        installShimIfNeeded(nextTo: exe)
        recordCoreFileHashes(only: [Self.shimName])
        log(L10n.t("✔ Parche de Unity 6 vuelto a copiar junto al juego."))
    }

    func reinstallGame() {
        guard let exe = gameExePath, exe.hasPrefix(Self.gameDir.path), !isBusy else {
            log(L10n.t("✘ Solo puedo reinstalar el juego si lo descargaste con el botón 'Descargar el juego'."))
            return
        }
        try? FileManager.default.removeItem(at: Self.gameDir)
        try? FileManager.default.createDirectory(at: Self.gameDir, withIntermediateDirectories: true)
        Self.savedExePath = nil
        log(L10n.t("Carpeta del juego borrada. Usa 'Descargar el juego' para instalarlo de nuevo."))
        refresh()
    }

    func checkForUpdate(manual: Bool = false) {
        updateCheckMessage = nil

        guard let exe = gameExePath, exe.hasPrefix(Self.gameDir.path) else {
            if manual {
                updateCheckMessage = L10n.t("Esto solo funciona si descargaste el juego con el botón \"Descargar el juego\" de aquí.")
            }
            return
        }
        guard let lastSize = Self.lastDownloadedSize else {
            if manual {
                updateCheckMessage = L10n.t("Todavía no tengo con qué comparar. Vuelve a descargar el juego una vez desde aquí y luego podré avisarte de futuras actualizaciones.")
            }
            return
        }

        isCheckingUpdate = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let remoteSignature = Self.remoteFileSignature(Self.downloadURL)
            DispatchQueue.main.async {
                guard let self else { return }
                self.isCheckingUpdate = false
                guard let remoteSignature else {
                    if manual {
                        self.updateCheckMessage = L10n.t("No pude conectarme para revisar. Intenta de nuevo en un momento.")
                    }
                    return
                }
                let wasAlreadyAvailable = self.updateAvailable
                self.updateAvailable = remoteSignature.size != lastSize
                if manual {
                    self.updateCheckMessage = self.updateAvailable
                        ? nil
                        : L10n.t("Ya tienes la última versión instalada.")
                } else if self.updateAvailable && !wasAlreadyAvailable {
                    self.notify(L10n.t("Actualización disponible"), L10n.t("Hay una versión nueva de Yandere Simulator. Descárgala desde Jugar."))
                }
            }
        }
    }

    static func remoteContentLength(_ urlString: String) -> Int? {
        remoteFileSignature(urlString)?.size
    }

    static func remoteFileSignature(_ urlString: String) -> (size: Int, lastModified: String?)? {
        let command = "curl -sIL -H 'Cache-Control: no-cache' -H 'Pragma: no-cache' '\(urlString)'"
        guard let output = runShell(command) else { return nil }

        var size: Int?
        var lastModified: String?
        for rawLine in output.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = line.lowercased()
            if lower.hasPrefix("content-length:") {
                let value = line.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)
                if let parsed = Int(value) { size = parsed }
            } else if lower.hasPrefix("last-modified:") {
                lastModified = line.dropFirst("last-modified:".count).trimmingCharacters(in: .whitespaces)
            }
        }
        guard let size else { return nil }
        return (size, lastModified)
    }
}
