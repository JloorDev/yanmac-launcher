import SwiftUI
import AppKit
import UniformTypeIdentifiers


struct ConsoleSectionView: View {
    @EnvironmentObject var game: GameManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L10n.t("Consola"))
                    .font(.title2.weight(.bold))
                Spacer()
                Button(L10n.t("Copiar")) { game.copyLogToClipboard() }
                    .buttonStyle(.borderless)
                Button(L10n.t("Limpiar")) { game.clearLog() }
                    .buttonStyle(.borderless)
                Button(L10n.t("Abrir archivo de registro")) { game.openLog() }
                    .buttonStyle(.borderless)
                Button(L10n.t("Abrir carpeta de registros")) { game.openLogsFolder() }
                    .buttonStyle(.borderless)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    if game.statusLines.isEmpty {
                        Text(L10n.t("Aquí va a aparecer lo que pase al instalar, descargar o jugar."))
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                    } else {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(game.statusLines.enumerated()), id: \.offset) { _, line in
                                Text(line)
                                    .font(.system(.callout, design: .monospaced))
                                    .foregroundStyle(color(for: line))
                                    .textSelection(.enabled)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .id("log-bottom")
                    }
                }
                .frame(minHeight: 380)
                .background(RoundedRectangle(cornerRadius: 12).fill(.background.secondary))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.06)))
                .onChange(of: game.statusLines.count) {
                    proxy.scrollTo("log-bottom", anchor: .bottom)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func color(for line: String) -> Color {
        if line.hasPrefix("✔") { return .green }
        if line.hasPrefix("✘") { return .red }
        if line.hasPrefix("•") { return .orange }
        if line.hasPrefix("==") { return .secondary }
        return .primary
    }
}
