import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    var game: GameManager?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let bundleID = Bundle.main.bundleIdentifier else { return }

        // Dos instancias compartirían WINEPREFIX y carpeta del juego y se pisarían. - JloorDev
        let runningInstances = NSWorkspace.shared.runningApplications.filter {
            $0.bundleIdentifier == bundleID && $0.processIdentifier != ProcessInfo.processInfo.processIdentifier
        }
        if let existing = runningInstances.first {
            existing.activate()
            NSApp.terminate(nil)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let game else { return .terminateNow }

        guard game.isPlaying || game.isBusy else { return .terminateNow }

        let alert = NSAlert()
        alert.messageText = game.isPlaying ? "¿Cerrar YanMac Launcher mientras el juego está corriendo?" : "¿Cerrar YanMac Launcher mientras hay algo en progreso?"
        alert.informativeText = game.isPlaying
            ? "El juego se cerrará también. Si estabas jugando, podrías perder tu progreso si no habías guardado."
            : "Hay una instalación, descarga o subida de mod en curso. Si cierras ahora, podría quedar incompleta."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Cerrar de todas formas")
        alert.addButton(withTitle: "Cancelar")

        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            game.terminateAllChildProcesses()
            return .terminateNow
        }
        return .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        game?.terminateAllChildProcesses()
    }
}
