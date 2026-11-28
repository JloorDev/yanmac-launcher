import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var game: GameManager
    @State private var showFilePicker = false
    @State private var showModImporter = false
    @State private var selectedSection: LauncherSection = .play

    var body: some View {
        Group {
            switch game.stage {
            case .checking:
                CheckingView()
            case .needsHomebrew, .needsWine, .needsGame:
                SetupFlowView(showFilePicker: $showFilePicker)
            case .ready:
                MainLauncherView(
                    selectedSection: $selectedSection,
                    showFilePicker: $showFilePicker,
                    showModImporter: $showModImporter
                )
            }
        }
        // El picker vive aquí y no dentro de la sección de Mods: pegado a una rama
        // que aparece y desaparece, macOS a veces no lo presenta. - JloorDev
        .fileImporter(
            isPresented: Binding(
                get: { showFilePicker || showModImporter },
                set: { newValue in
                    if !newValue {
                        showFilePicker = false
                        showModImporter = false
                    }
                }
            ),
            allowedContentTypes: showFilePicker
                ? [UTType(filenameExtension: "exe") ?? .item]
                : [.item],
            allowsMultipleSelection: showModImporter
        ) { result in
            switch result {
            case .success(let urls):
                if showFilePicker, let first = urls.first {
                    game.chooseExeManually(first.path)
                } else if showModImporter {
                    game.importMods(from: urls)
                }
            case .failure:
                break
            }
            showFilePicker = false
            showModImporter = false
        }
        .preferredColorScheme(game.appTheme.colorScheme)
        .id(game.appLanguage)
        .onAppear {
            game.refresh()
            game.checkForLauncherUpdate()
        }
    }
}
