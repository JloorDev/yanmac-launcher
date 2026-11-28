import Foundation

enum SetupStage: Equatable {
    case checking
    case needsHomebrew
    case needsWine
    case needsGame
    case ready
}
