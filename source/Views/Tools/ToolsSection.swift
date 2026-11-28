import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ToolsSectionView: View {
    @EnvironmentObject var game: GameManager
    @State private var showResetConfirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(L10n.t("Herramientas"))
                .font(.title2.weight(.bold))

            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.t("Accesos rápidos"))
                    .font(.headline)
                HStack {
                    Button(L10n.t("Abrir carpeta del juego")) { game.openGameFolder() }
                    Button(L10n.t("Abrir capturas")) { game.openScreenshotsFolder() }
                }
            }
            .sectionCard()

            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.t("Organizar carpeta del juego"))
                    .font(.headline)
                Text(L10n.t("Antes de mover nada, se hace un respaldo completo de tu carpeta del juego (juego + mods tal como están). Después, solo se guardan aparte los archivos de texto sueltos (instrucciones, changelog) en una carpeta \"Documentación y extras\" — las carpetas de mods y los archivos del juego NO se tocan, para no arriesgarse a romper algo."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack {
                    Button(L10n.t(game.isBackingUpGameFolder ? "Respaldando..." : "Solo hacer respaldo completo")) {
                        game.backupGameFolder()
                    }
                    .disabled(game.isBackingUpGameFolder || game.isOrganizingGameFolder)

                    Button(L10n.t(game.isOrganizingGameFolder ? "Organizando..." : "Respaldar y organizar")) {
                        game.organizeGameFolder()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.yanPink)
                    .disabled(game.isBackingUpGameFolder || game.isOrganizingGameFolder)

                    if game.isBackingUpGameFolder || game.isOrganizingGameFolder {
                        ProgressView().controlSize(.small)
                    }
                }
                if let message = game.gameFolderBackupMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let message = game.organizeGameFolderMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .sectionCard()

            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.t("Copia de seguridad de partidas"))
                    .font(.headline)
                Text(L10n.t("Busca tus partidas guardadas y guarda una copia aparte, por si algo sale mal."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack {
                    Button(L10n.t(game.isBackingUp ? "Respaldando..." : "Hacer copia de seguridad")) {
                        game.backupSaves()
                    }
                    .disabled(game.isBackingUp)
                    if game.isBackingUp {
                        ProgressView().controlSize(.small)
                    }
                    Button(L10n.t("Abrir copias de seguridad")) { game.openBackupsFolder() }
                }
                if let message = game.backupMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .sectionCard()

            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.t("Verificar archivos del juego"))
                    .font(.headline)
                Button(L10n.t(game.isVerifying ? "Revisando..." : "Verificar archivos")) {
                    game.verifyGameFiles()
                }
                .disabled(game.isVerifying)
                if game.isVerifying {
                    if let fraction = game.verifyProgressFraction {
                        ProgressView(value: fraction) {
                            Text("\(Int(fraction * 100))%")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
                if let results = game.verifyResults {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(results.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.caption.monospaced())
                                .foregroundStyle(
                                    line.hasPrefix("✘") ? .red :
                                    (line.hasPrefix("✔") ? .green : .secondary)
                                )
                        }
                    }
                }
            }
            .sectionCard()

            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.t("Texto que no aparece (HUD)"))
                    .font(.headline)
                Text(L10n.t("Las fuentes de Windows que necesita el HUD (vida, misiones, menús) ya se instalan solas la primera vez que todo queda listo. Usa este botón solo si ese texto sigue sin verse, o si crees que la instalación automática falló."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack {
                    Button(L10n.t(game.isInstallingFonts ? "Instalando..." : "Reinstalar fuentes de Windows")) {
                        game.installFonts()
                    }
                    .disabled(game.isInstallingFonts || game.isBusy)
                    if game.isInstallingFonts {
                        ProgressView().controlSize(.small)
                    }
                }
                if let message = game.fontsInstallMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .sectionCard()

            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.t("Si algo no funciona"))
                    .font(.headline)
                HStack {
                    Button(L10n.t("Reparar parche")) { game.repairShim() }
                    Button(L10n.t("Reinstalar el juego"), role: .destructive) { game.reinstallGame() }
                }
                Text(L10n.t("\"Reparar parche\" vuelve a copiar el archivo que arregla el mouse y los gráficos. \"Reinstalar el juego\" borra la copia actual (solo si la descargaste desde aquí) para bajarla de nuevo."))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Divider().padding(.vertical, 2)

                Button(L10n.t("Diagnóstico seguro")) { game.runDiagnosticMode() }
                    .disabled(game.isBusy)
                Text(L10n.t("Abre el juego en una ventana chica, con Direct3D 11 y validación de Metal reducida, sin tocar tus ajustes guardados. Sirve para saber si el problema es de la instalación en general o de algún ajuste gráfico en particular: si aquí corre bien pero con \"Jugar\" no, el problema está en tus ajustes."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .sectionCard()

            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.t("Restablecer ajustes del juego"))
                    .font(.headline)
                Text(L10n.t("Si activaste una opción gráfica (como el pasto) y ahora el juego se congela siempre al abrir, esto borra esos ajustes guardados para que abra \"de fábrica\", como la primera vez. No borra tus partidas guardadas."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button(L10n.t(game.isResettingSettings ? "Restableciendo..." : "Restablecer ajustes"), role: .destructive) {
                    showResetConfirm = true
                }
                .disabled(game.isResettingSettings || game.isBusy)
                if let message = game.resetSettingsMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .sectionCard()
        }
        .frame(maxWidth: 900, alignment: .leading)
        .confirmationDialog(
            L10n.t("¿Restablecer los ajustes del juego?"),
            isPresented: $showResetConfirm,
            titleVisibility: .visible
        ) {
            Button(L10n.t("Restablecer ajustes"), role: .destructive) {
                game.resetGameSettings()
            }
            Button(L10n.t("Cancelar"), role: .cancel) {}
        } message: {
            Text(L10n.t("Esto borra la resolución, calidad gráfica, controles y otras opciones guardadas del juego. Tus partidas guardadas no se tocan."))
        }
    }
}
