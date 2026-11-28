import SwiftUI
import AppKit
import UniformTypeIdentifiers


struct PlaySectionView: View {
    @EnvironmentObject var game: GameManager

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(L10n.t("Jugar"))
                .font(.title2.weight(.bold))

            PlayHeroCard()

            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    StatTile(icon: "clock.fill", label: "Tiempo jugado", value: game.playTimeFormatted)
                    StatTile(icon: "number", label: "Sesiones jugadas", value: "\(game.playSessionCount)")
                    StatTile(icon: "calendar", label: "Última vez", value: game.lastPlayedFormatted)
                }
                HStack(spacing: 12) {
                    StatTile(icon: "square.stack.3d.up.fill", label: "Perfil", value: game.currentGraphicsProfileLabel)
                    StatTile(
                        icon: game.updateAvailable ? "arrow.triangle.2.circlepath" : "checkmark.circle.fill",
                        label: "Versión",
                        value: game.updateAvailable ? "Actualización disponible" : "Al día"
                    )
                }
            }

            if game.updateAvailable {
                HStack {
                    Label(L10n.t("Hay una actualización del juego disponible"), systemImage: "arrow.triangle.2.circlepath")
                        .font(.callout.weight(.medium))
                    Spacer()
                    Button(L10n.t(game.isBusy ? "Descargando..." : "Actualizar ahora")) {
                        game.downloadGame()
                    }
                    .disabled(game.isBusy)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.yanPinkSoft))
            }

            if game.isBusy {
                VStack(alignment: .leading, spacing: 6) {
                    if let hint = game.stuckGameHint {
                        Label(hint, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.orange)
                    }
                    Button(role: .destructive) {
                        game.forceQuitGame()
                    } label: {
                        Label(L10n.t("Forzar cierre"), systemImage: "xmark.octagon.fill")
                    }
                    Text(L10n.t("Úsalo si el juego se queda congelado (por ejemplo, en una cinemática) y no responde."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: 900, alignment: .leading)
    }
}

struct PlayHeroCard: View {
    @EnvironmentObject var game: GameManager

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 20) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color.yanPink.gradient)
                        .frame(width: 64, height: 64)
                    Image(systemName: "gamecontroller.fill")
                        .foregroundStyle(.white)
                        .font(.system(size: 28, weight: .semibold))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Yandere Simulator")
                        .font(.title3.weight(.bold))
                    Label(game.statusMessage, systemImage: "checkmark.seal.fill")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button(action: { game.play() }) {
                    Label(L10n.t(game.isPlaying ? "Jugando..." : "Jugar"), systemImage: "play.fill")
                        .font(.headline)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .tint(.yanPink)
                .controlSize(.large)
                .disabled(game.isBusy)
            }

            if game.availableExecutables.count > 1 {
                Divider()
                HStack {
                    Text(L10n.t("Jugar con:"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Picker("", selection: Binding(
                        get: { game.gameExeFileName ?? "" },
                        set: { newName in
                            if let folder = game.gameFolderURL {
                                game.chooseExeManually(folder.appendingPathComponent(newName).path)
                            }
                        }
                    )) {
                        ForEach(game.availableExecutables, id: \.self) { name in
                            Text(name.caseInsensitiveCompare(GameManager.exeName) == .orderedSame
                                 ? L10n.t("Sin mods (original)")
                                 : name)
                                .tag(name)
                        }
                    }
                    .labelsHidden()
                    .disabled(game.isBusy)
                    Spacer()
                }
            }
        }
        .padding(20)
        .frame(maxWidth: 640)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.yanPinkSoft))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(Color.yanPink.opacity(0.15))
        )
    }
}

struct StatTile: View {
    let icon: String
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(L10n.t(label), systemImage: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(L10n.t(value))
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(.background.secondary))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.primary.opacity(0.06))
        )
    }
}
