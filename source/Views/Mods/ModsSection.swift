import SwiftUI
import AppKit
import UniformTypeIdentifiers


struct ModsSectionView: View {
    @EnvironmentObject var game: GameManager
    @Binding var showModImporter: Bool
    @State private var pendingDelete: ModEntry?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(L10n.t("Mods"))
                    .font(.title2.weight(.bold))
                Spacer()
                Button {
                    showModImporter = true
                } label: {
                    Label(L10n.t("Subir mod..."), systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.yanPink)
            }

            Text(L10n.t("Sube el .zip o la carpeta de un mod (como PoseMod). Solo uno puede estar activo a la vez — casi todos traen su propia copia completa del juego, así que activar dos juntos los mezclaría mal. Al activar uno, sus archivos se copian encima del juego y la app guarda una copia de tus archivos originales primero, para poder devolverlos si lo desactivas."))
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Button(L10n.t("Usar juego original (sin mods)")) { game.disableAllMods() }
                    .disabled(game.mods.allSatisfy { !$0.isEnabled })
                Spacer()
                Button(L10n.t("Abrir carpeta de Mods")) { game.openModsFolder() }
                    .buttonStyle(.borderless)
                Button(L10n.t("Actualizar")) { game.refreshMods() }
                    .buttonStyle(.borderless)
            }

            if game.isImportingMods {
                VStack(alignment: .leading, spacing: 4) {
                    if let fraction = game.modImportProgressFraction {
                        ProgressView(value: fraction) {
                            Text(L10n.t("Subiendo mod..."))
                        }
                    } else {
                        ProgressView(L10n.t("Subiendo mod..."))
                    }
                    if let text = game.modImportProgressText {
                        Text(text)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if let message = game.modImportMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if game.mods.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "puzzlepiece.extension")
                        .font(.system(size: 32))
                        .foregroundStyle(.tertiary)
                    Text(L10n.t("Todavía no subiste ningún mod."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                .background(RoundedRectangle(cornerRadius: 14).fill(.background.secondary))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(Color.primary.opacity(0.06))
                )
            } else {
                VStack(spacing: 8) {
                    ForEach(game.mods) { mod in
                        ModRow(
                            mod: mod,
                            onToggle: { game.toggleMod(mod) },
                            onDelete: { pendingDelete = mod }
                        )
                    }
                }
            }
        }
        .frame(maxWidth: 640, alignment: .leading)
        .onAppear { game.refreshMods() }
        .confirmationDialog(
            L10n.t("¿Quitar este mod?"),
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button(L10n.t("Quitar mod"), role: .destructive) {
                if let mod = pendingDelete { game.deleteMod(mod) }
                pendingDelete = nil
            }
            Button(L10n.t("Cancelar"), role: .cancel) { pendingDelete = nil }
        } message: {
            Text(L10n.t("Si estaba activado, primero se restauran tus archivos originales del juego. Después se borra la copia guardada del mod. No se puede deshacer."))
        }
    }
}

struct ModRow: View {
    let mod: ModEntry
    let onToggle: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill((mod.isEnabled ? Color.yanPink : Color.secondary).opacity(0.15))
                    .frame(width: 34, height: 34)
                Image(systemName: "puzzlepiece.extension.fill")
                    .foregroundStyle(mod.isEnabled ? Color.yanPink : .secondary)
                    .font(.system(size: 14, weight: .semibold))
            }
            Text(mod.id)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(mod.isEnabled ? .primary : .secondary)
                .lineLimit(1)
            Spacer()
            Toggle("", isOn: Binding(get: { mod.isEnabled }, set: { _ in onToggle() }))
                .toggleStyle(.switch)
                .tint(Color.yanPink)
                .labelsHidden()
            Button(action: onDelete) {
                Image(systemName: "trash")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(.background.secondary))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.primary.opacity(0.06))
        )
    }
}
