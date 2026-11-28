import Foundation

struct GraphicsMode: Identifiable, Hashable {
    let id = UUID()
    let label: String
    let args: [String]
}

// Sin OpenGL a propósito: GPTK solo traduce Direct3D a Metal y forzarlo
// causa "InitializeEngineGraphics failed". - JloorDev
let graphicsModes: [GraphicsMode] = [
    GraphicsMode(label: "Automático", args: []),
    GraphicsMode(label: "Forzar Direct3D 11", args: ["-force-d3d11"]),
]

enum GraphicsProfile: String, CaseIterable, Identifiable, Hashable {
    case performance, quality, compatibility

    var id: String { rawValue }

    var label: String {
        switch self {
        case .performance: return "Rendimiento"
        case .quality: return "Calidad"
        case .compatibility: return "Compatibilidad"
        }
    }

    var summary: String {
        switch self {
        case .performance:
            return "La combinación más rápida: traducción automática de gráficos, sin la validación extra de Metal."
        case .quality:
            return "La más fiel a como se ve el juego, con todas las verificaciones de Metal activas."
        case .compatibility:
            return "Si el juego no abre o se congela seguido, suele ser la más estable, a cambio de algo de calidad visual."
        }
    }

    var icon: String {
        switch self {
        case .performance: return "hare.fill"
        case .quality: return "sparkles"
        case .compatibility: return "wrench.and.screwdriver.fill"
        }
    }

    var graphicsModeIndex: Int {
        switch self {
        case .performance, .quality: return 0
        case .compatibility: return 1
        }
    }

    var reduceMetalValidation: Bool {
        switch self {
        case .performance, .compatibility: return true
        case .quality: return false
        }
    }
}
