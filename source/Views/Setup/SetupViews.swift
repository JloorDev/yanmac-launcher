import SwiftUI
import AppKit
import UniformTypeIdentifiers


struct CheckingView: View {
    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.yanPink.gradient)
                    .frame(width: 40, height: 40)
                Image(systemName: "gamecontroller.fill")
                    .foregroundStyle(.white)
                    .font(.system(size: 18, weight: .semibold))
            }
            Text("YanMac Launcher")
                .font(.headline)
            ProgressView(L10n.t("Revisando tu Mac..."))
        }
        .frame(minWidth: 680, minHeight: 560)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}


struct SetupFlowView: View {
    @EnvironmentObject var game: GameManager
    @Binding var showFilePicker: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.yanPink.gradient)
                        .frame(width: 40, height: 40)
                    Image(systemName: "gamecontroller.fill")
                        .foregroundStyle(.white)
                        .font(.system(size: 18, weight: .semibold))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("YanMac Launcher")
                        .font(.headline)
                    Text(L10n.t("Para Yandere Simulator — no afiliado a YandereDev"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if game.isBusy {
                    ProgressView().controlSize(.small)
                }
            }
            .padding(.leading, 64)
            .padding(.trailing, 20)
            .padding(.vertical, 14)
            .background(
                LinearGradient(
                    colors: [Color.yanPinkSoft, Color.clear],
                    startPoint: .top, endPoint: .bottom
                )
            )
            .shadow(color: Color.black.opacity(0.08), radius: 3, x: 0, y: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    StepIndicator(stage: game.stage)

                    Card {
                        Group {
                            switch game.stage {
                            case .needsHomebrew:
                                HomebrewStepView()
                            case .needsWine:
                                WineStepView()
                            case .needsGame:
                                GameStepView(showFilePicker: $showFilePicker)
                            default:
                                EmptyView()
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(24)
            }
        }
        .frame(minWidth: 680, minHeight: 560)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}


struct Card<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(20)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(.background.secondary)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(Color.primary.opacity(0.06))
            )
    }
}


extension View {
    func sectionCard() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(.background.secondary))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.06)))
    }
}

struct StepIndicator: View {
    let stage: SetupStage

    private var stepNumber: Int {
        switch stage {
        case .checking: return 0
        case .needsHomebrew, .needsWine: return 1
        case .needsGame: return 2
        case .ready: return 3
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            pill(1, "Preparar WINE", active: stepNumber == 1, done: stepNumber > 1)
            connector(done: stepNumber > 1)
            pill(2, "Descargar el juego", active: stepNumber == 2, done: stepNumber > 2)
            connector(done: stepNumber > 2)
            pill(3, "Jugar", active: stepNumber == 3, done: false)
        }
    }

    private func connector(done: Bool) -> some View {
        Rectangle()
            .frame(height: 2)
            .foregroundStyle(done ? Color.yanPink.opacity(0.5) : Color.primary.opacity(0.1))
    }

    private func pill(_ number: Int, _ text: String, active: Bool, done: Bool) -> some View {
        HStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(done ? Color.yanPink : (active ? Color.yanPink.opacity(0.15) : Color.primary.opacity(0.08)))
                    .frame(width: 20, height: 20)
                if done {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                } else {
                    Text("\(number)")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(active ? Color.yanPink : .secondary)
                }
            }
            Text(L10n.t(text))
                .font(.subheadline.weight(active ? .semibold : .regular))
                .foregroundStyle(active ? Color.primary : .secondary)
        }
        .padding(.horizontal, 4)
    }
}


struct HomebrewStepView: View {
    @EnvironmentObject var game: GameManager

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L10n.t("Primero necesitamos Homebrew"), systemImage: "shippingbox.fill")
                .font(.headline)
            Text(L10n.t("Homebrew es el instalador que usa esta app para traer WINE (lo que permite correr el juego de Windows en tu Mac). Solo se instala una vez."))
                .foregroundStyle(.secondary)

            Button(L10n.t("Instalar Homebrew...")) {
                game.openHomebrewInstallInTerminal()
            }
            .buttonStyle(.borderedProminent)
            .tint(.yanPink)

            Text(L10n.t("Esto abre la Terminal con el comando ya escrito. Pulsa Enter, escribe tu contraseña de Mac cuando la pida (no se ve mientras escribes, es normal) y espera a que termine. Luego vuelve aquí y pulsa \"Ya lo instalé\"."))
                .font(.callout)
                .foregroundStyle(.secondary)

            Button(L10n.t("Ya lo instalé, revisar de nuevo")) { game.recheckHomebrew() }
                .padding(.top, 4)

            if let message = game.homebrewCheckMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
    }
}


struct WineStepView: View {
    @EnvironmentObject var game: GameManager

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L10n.t("Ahora instalemos WINE"), systemImage: "wineglass.fill")
                .font(.headline)
            Text(L10n.t("Esto permite correr el juego de Windows en tu Mac. Puede tardar varios minutos."))
                .foregroundStyle(.secondary)

            if game.isBusy {
                ProgressView(game.progressText)

                if !game.statusLines.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(game.statusLines.suffix(6), id: \.self) { line in
                            Text(line)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.04)))
                }

                if game.canCancelInstall {
                    Button(L10n.t("Cancelar instalación"), role: .destructive) {
                        game.cancelInstall()
                    }
                    .padding(.top, 2)
                }
            } else {
                Button(L10n.t("Instalar WINE")) { game.installWine() }
                    .buttonStyle(.borderedProminent)
                    .tint(.yanPink)
            }
        }
    }
}


struct GameStepView: View {
    @EnvironmentObject var game: GameManager
    @Binding var showFilePicker: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L10n.t("Ahora, el juego"), systemImage: "arrow.down.circle.fill")
                .font(.headline)
            Text(L10n.t("Descarga Yandere Simulator, o si ya lo tienes en tu Mac, elige el archivo .exe a mano."))
                .foregroundStyle(.secondary)

            if game.isBusy {
                VStack(alignment: .leading, spacing: 8) {
                    if let fraction = game.downloadProgressFraction {
                        ProgressView(value: fraction) {
                            Text(game.progressText)
                        }
                    } else {
                        ProgressView(game.progressText)
                    }
                    if let text = game.downloadProgressText {
                        Text(text)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if game.canCancelInstall {
                        Button(L10n.t("Cancelar descarga"), role: .destructive) {
                            game.cancelInstall()
                        }
                    }
                }
            } else {
                HStack {
                    Button(L10n.t("Descargar el juego")) { game.downloadGame() }
                        .buttonStyle(.borderedProminent)
                        .tint(.yanPink)
                    Button(L10n.t("Ya lo tengo, elegir el .exe...")) { showFilePicker = true }
                }
            }
        }
    }
}
