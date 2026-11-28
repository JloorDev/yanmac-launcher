import SwiftUI
import AppKit
import UniformTypeIdentifiers


enum LauncherSection: String, CaseIterable {
    case play, settings, mods, tools, console

    var icon: String {
        switch self {
        case .play: return "play.fill"
        case .settings: return "gearshape.fill"
        case .mods: return "puzzlepiece.extension.fill"
        case .tools: return "wrench.and.screwdriver.fill"
        case .console: return "terminal.fill"
        }
    }

    var label: String {
        switch self {
        case .play: return "Jugar"
        case .settings: return "Opciones"
        case .mods: return "Mods"
        case .tools: return "Herramientas"
        case .console: return "Consola"
        }
    }
}

struct MainLauncherView: View {
    @EnvironmentObject var game: GameManager
    @Binding var selectedSection: LauncherSection
    @Binding var showFilePicker: Bool
    @Binding var showModImporter: Bool

    var body: some View {
        VStack(spacing: 0) {
            if game.isBusy {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(L10n.t("Trabajando..."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Color.yanSidebarBackground)
            }

            HStack(spacing: 0) {
                SidebarView(selectedSection: $selectedSection)

                Divider()

                if selectedSection == .settings {
                    SettingsPaneView(showFilePicker: $showFilePicker)
                } else {
                    ScrollView {
                        Group {
                            switch selectedSection {
                            case .play:
                                PlaySectionView()
                            case .mods:
                                ModsSectionView(showModImporter: $showModImporter)
                            case .tools:
                                ToolsSectionView()
                            case .console:
                                ConsoleSectionView()
                            case .settings:
                                EmptyView()
                            }
                        }
                        .padding(24)
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
            }
        }
        .frame(minWidth: 760, minHeight: 560)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}


struct SidebarView: View {
    @EnvironmentObject var game: GameManager
    @Binding var selectedSection: LauncherSection

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.yanPink.gradient)
                    .frame(width: 38, height: 38)
                Image(systemName: "gamecontroller.fill")
                    .foregroundStyle(.white)
                    .font(.system(size: 16, weight: .semibold))
            }
            .padding(.top, 16)
            .padding(.bottom, 14)

            ForEach(LauncherSection.allCases, id: \.self) { section in
                SidebarButton(
                    section: section,
                    isSelected: selectedSection == section,
                    action: { selectedSection = section }
                )
                if section == .play {
                    Rectangle()
                        .fill(Color.primary.opacity(0.08))
                        .frame(width: 32, height: 1)
                        .padding(.vertical, 6)
                }
            }

            Spacer()

            if game.isBusy {
                ProgressView()
                    .controlSize(.small)
                    .padding(.bottom, 16)
            }
        }
        .frame(width: 78)
        .frame(maxHeight: .infinity)
        .background(Color.yanSidebarBackground)
        .zIndex(1)
    }
}

struct TooltipBubble: Shape {
    var cornerRadius: CGFloat
    var tailSize: CGFloat

    func path(in rect: CGRect) -> Path {
        let bodyRect = CGRect(
            x: rect.minX + tailSize, y: rect.minY,
            width: rect.width - tailSize, height: rect.height
        )
        var path = Path(roundedRect: bodyRect, cornerRadius: cornerRadius)

        let midY = rect.midY
        var tail = Path()
        tail.move(to: CGPoint(x: bodyRect.minX, y: midY - tailSize))
        tail.addLine(to: CGPoint(x: rect.minX, y: midY))
        tail.addLine(to: CGPoint(x: bodyRect.minX, y: midY + tailSize))
        tail.closeSubpath()

        path.addPath(tail)
        return path
    }
}

struct SidebarButton: View {
    let section: LauncherSection
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovering = false
    private let buttonWidth: CGFloat = 62

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(
                        isSelected ? Color.yanPink :
                            (isHovering ? Color.primary.opacity(0.08) : Color.clear)
                    )
                    .frame(width: 46, height: 46)
                Image(systemName: section.icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(isSelected ? .white : .secondary)
            }
            .frame(width: buttonWidth, height: 54)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovering = hovering
            }
        }
        .overlay(alignment: .leading) {
            if isHovering {
                Text(L10n.t(section.label))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.vertical, 8)
                    .padding(.trailing, 14)
                    .padding(.leading, 22)
                    .background(
                        TooltipBubble(cornerRadius: 8, tailSize: 8)
                            .fill(Color.black.opacity(0.92))
                    )
                    .fixedSize()
                    .offset(x: buttonWidth)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .zIndex(isHovering ? 10 : 0)
    }
}
