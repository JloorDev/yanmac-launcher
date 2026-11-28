import SwiftUI
import AppKit
import UniformTypeIdentifiers


enum SettingsCategory: String, CaseIterable, Identifiable {
    case appearance, language, game, gameFile, updates, about

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .appearance: return "paintbrush.fill"
        case .language: return "globe"
        case .game: return "gamecontroller.fill"
        case .gameFile: return "doc.fill"
        case .updates: return "arrow.triangle.2.circlepath"
        case .about: return "info.circle.fill"
        }
    }

    var label: String {
        switch self {
        case .appearance: return "Apariencia"
        case .language: return "Idioma"
        case .game: return "Juego"
        case .gameFile: return "Archivo del juego"
        case .updates: return "Actualizaciones"
        case .about: return "Acerca de"
        }
    }
}

enum SettingsGroup: CaseIterable {
    case display, game, system

    var label: String {
        switch self {
        case .display: return "Pantalla"
        case .game: return "Juego"
        case .system: return "Sistema"
        }
    }

    var categories: [SettingsCategory] {
        switch self {
        case .display: return [.appearance, .language]
        case .game: return [.game, .gameFile]
        case .system: return [.updates, .about]
        }
    }
}

struct SettingsPaneView: View {
    @EnvironmentObject var game: GameManager
    @Binding var showFilePicker: Bool
    @State private var selectedCategory: SettingsCategory = .appearance

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                SettingsCategorySidebar(selected: $selectedCategory)
                    .frame(width: 200)
                    .frame(maxHeight: .infinity)

                Divider()

                ScrollView {
                    SettingsCategoryContent(category: selectedCategory, showFilePicker: $showFilePicker)
                        .padding(24)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }

            if game.hasUnsavedSettingsChanges {
                Divider()
                UnsavedChangesBar()
            }
        }
    }
}

struct SettingsCategorySidebar: View {
    @Binding var selected: SettingsCategory

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(L10n.t("Opciones"))
                    .font(.title3.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.top, 2)

                ForEach(SettingsGroup.allCases, id: \.label) { group in
                    VStack(alignment: .leading, spacing: 3) {
                        SectionLabel(group.label)
                            .padding(.horizontal, 10)
                            .padding(.bottom, 2)
                        ForEach(group.categories) { category in
                            SettingsCategoryButton(
                                category: category,
                                isSelected: selected == category,
                                action: { selected = category }
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 16)
        }
        .background(Color.primary.opacity(0.03))
    }
}

struct SettingsCategoryButton: View {
    let category: SettingsCategory
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: category.icon)
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 16)
                Text(L10n.t(category.label))
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(isSelected ? .white : .primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isSelected ? Color.yanPink : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }
}

struct UnsavedChangesBar: View {
    @EnvironmentObject var game: GameManager

    var body: some View {
        HStack {
            Text(L10n.t("Tienes cambios sin guardar."))
                .foregroundStyle(.secondary)
            Spacer()
            Button(L10n.t("Restablecer")) { game.resetSettingsDraft() }
                .buttonStyle(.bordered)
            Button(L10n.t("Guardar")) { game.saveSettings() }
                .buttonStyle(.borderedProminent)
                .tint(.yanPink)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(.background.secondary)
    }
}

struct SectionLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(L10n.t(text))
            .font(.caption.weight(.bold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .kerning(0.5)
    }
}

struct SettingsCategoryContent: View {
    @EnvironmentObject var game: GameManager
    let category: SettingsCategory
    @Binding var showFilePicker: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L10n.t(category.label))
                .font(.title2.weight(.bold))

            switch category {
            case .appearance: appearanceContent
            case .language: languageContent
            case .game: gameContent
            case .gameFile: gameFileContent
            case .updates: updatesContent
            case .about: aboutContent
            }
        }
        .frame(maxWidth: 760, alignment: .leading)
    }

    @ViewBuilder private var appearanceContent: some View {
        HStack(spacing: 12) {
            ThemeOptionCard(theme: .system, selection: $game.draftAppTheme)
            ThemeOptionCard(theme: .light, selection: $game.draftAppTheme)
            ThemeOptionCard(theme: .dark, selection: $game.draftAppTheme)
        }
        .frame(maxWidth: 640)
    }

    @ViewBuilder private var languageContent: some View {
        HStack(spacing: 12) {
            LanguageOptionCard(language: .english, selection: $game.draftAppLanguage)
            LanguageOptionCard(language: .spanish, selection: $game.draftAppLanguage)
        }
        .frame(maxWidth: 420)
    }

    @ViewBuilder private var gameContent: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(GraphicsProfile.allCases) { profile in
                GraphicsProfileCard(
                    profile: profile,
                    isSelected: game.matchingDraftGraphicsProfile == profile,
                    action: { game.applyGraphicsProfile(profile) }
                )
            }
        }
        .frame(maxWidth: 640, alignment: .leading)

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.t("Modo gráfico:"))
                Picker("", selection: $game.draftGraphicsModeIndex) {
                    ForEach(graphicsModes.indices, id: \.self) { i in
                        Text(L10n.t(graphicsModes[i].label)).tag(i)
                    }
                }
                .labelsHidden()
                .frame(width: 200)
            }
            Text(L10n.t("Si el juego se cierra solo, prueba cambiar esto antes que nada."))
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()

            Toggle(L10n.t("Reducir validación de Metal (experimental)"), isOn: $game.draftReduceMetalValidation)
                .toggleStyle(.switch)
            Text(L10n.t("Si el juego se congela (la imagen se queda pegada pero el audio sigue), esto puede evitarlo, a cambio de algún glitch visual pasajero. No es un arreglo garantizado."))
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()

            Toggle(L10n.t("Mostrar FPS mientras juegas"), isOn: $game.draftShowMetalHUD)
                .toggleStyle(.switch)
            Text(L10n.t("Muestra el contador de FPS nativo de macOS encima del juego. Útil para comparar de verdad el rendimiento entre un perfil de gráficos y otro."))
                .font(.caption)
                .foregroundStyle(.secondary)

            if game.matchingDraftGraphicsProfile == nil {
                Text(L10n.t("Personalizado (no coincide con ningún perfil de arriba)."))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(16)
        .frame(maxWidth: 640, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(.background.secondary))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color.primary.opacity(0.06))
        )
    }

    @ViewBuilder private var gameFileContent: some View {
        HStack {
            Button(L10n.t("Elegir otro .exe...")) { showFilePicker = true }
            Button(L10n.t("Revisar de nuevo")) {
                game.gameFileCheckMessage = L10n.t("Revisando...")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    game.refresh()
                }
            }
        }
        if let message = game.gameFileCheckMessage {
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var updatesContent: some View {
        HStack {
            Button(L10n.t(game.isCheckingUpdate ? "Buscando..." : "Buscar actualizaciones")) {
                game.checkForUpdate(manual: true)
            }
            .disabled(game.isCheckingUpdate)
            if game.isCheckingUpdate {
                ProgressView().controlSize(.small)
            }
        }
        if let message = game.updateCheckMessage {
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        if let update = game.launcherUpdate {
            Link("\(L10n.t("Hay una versión nueva del Launcher:")) \(update.tag)", destination: update.page)
                .font(.caption)
        }
    }

    @ViewBuilder private var aboutContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("YanMac Launcher").font(.subheadline.weight(.semibold))
                Text(GameManager.appVersionString)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(L10n.t("WINE detectado:") + " " + (game.wineVersionString ?? L10n.t("No detectado")))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        Button(L10n.t("Copiar informe para reportar un problema")) {
            game.copyDiagnosticReportToClipboard()
        }
        Text(L10n.t("Junta la versión de la app, de WINE, tus ajustes gráficos y las últimas líneas del registro en un solo texto, listo para pegar donde reportes el problema."))
            .font(.caption)
            .foregroundStyle(.secondary)
        if let message = game.reportCopiedMessage {
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct ThemeOptionCard: View {
    let theme: AppTheme
    @Binding var selection: AppTheme

    private var isSelected: Bool { selection == theme }

    var body: some View {
        Button(action: { selection = theme }) {
            VStack(alignment: .leading, spacing: 10) {
                ThemePreviewMock(theme: theme)
                    .frame(height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                HStack(spacing: 6) {
                    Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                        .foregroundStyle(isSelected ? Color.yanPink : .secondary)
                    Text(L10n.t(theme.label))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: theme.icon)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 14).fill(.background.secondary))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(isSelected ? Color.yanPink : Color.primary.opacity(0.08), lineWidth: isSelected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
    }
}

struct GraphicsProfileCard: View {
    let profile: GraphicsProfile
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: profile.icon)
                        .foregroundStyle(isSelected ? Color.yanPink : .secondary)
                    Text(L10n.t(profile.label))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                        .foregroundStyle(isSelected ? Color.yanPink : .secondary)
                }
                Text(L10n.t(profile.summary))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(.background.secondary))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(isSelected ? Color.yanPink : Color.primary.opacity(0.08), lineWidth: isSelected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
    }
}

struct ThemePreviewMock: View {
    let theme: AppTheme

    var body: some View {
        ZStack(alignment: .topLeading) {
            background
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(iconColor)
                    .frame(width: 20, height: 20)
                VStack(alignment: .leading, spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).fill(lineColor).frame(width: 44, height: 5)
                    RoundedRectangle(cornerRadius: 2).fill(lineColor.opacity(0.6)).frame(width: 28, height: 5)
                }
            }
            .padding(10)
        }
    }

    @ViewBuilder
    private var background: some View {
        switch theme {
        case .light:
            Color.white
        case .dark:
            Color(white: 0.15)
        case .system:
            LinearGradient(colors: [Color.white, Color(white: 0.15)], startPoint: .leading, endPoint: .trailing)
        }
    }

    private var iconColor: Color {
        switch theme {
        case .light: return Color.black.opacity(0.12)
        case .dark: return Color.white.opacity(0.2)
        case .system: return Color.gray.opacity(0.35)
        }
    }

    private var lineColor: Color {
        switch theme {
        case .light: return Color.black.opacity(0.6)
        case .dark: return Color.white.opacity(0.75)
        case .system: return Color.gray
        }
    }
}

struct LanguageOptionCard: View {
    let language: AppLanguage
    @Binding var selection: AppLanguage

    private var isSelected: Bool { selection == language }

    var body: some View {
        Button(action: { selection = language }) {
            HStack(spacing: 10) {
                Text(language.flag)
                    .font(.title2)
                Text(language.label)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isSelected ? Color.yanPink : .secondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 14).fill(.background.secondary))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(isSelected ? Color.yanPink : Color.primary.opacity(0.08), lineWidth: isSelected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
    }
}
