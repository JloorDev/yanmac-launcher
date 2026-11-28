import Foundation
import Combine
import SwiftUI
import AppKit
import UserNotifications

extension GameManager {
    func openGameFolder() {
        #if canImport(AppKit)
        if let exe = gameExePath {
            NSWorkspace.shared.open(URL(fileURLWithPath: exe).deletingLastPathComponent())
        } else {
            NSWorkspace.shared.open(Self.gameDir)
        }
        #endif
    }

    func openScreenshotsFolder() {
        #if canImport(AppKit)
        guard let exe = gameExePath else { return }
        let gameFolder = URL(fileURLWithPath: exe).deletingLastPathComponent()
        let candidate = gameFolder.appendingPathComponent("Screenshots")
        if FileManager.default.fileExists(atPath: candidate.path) {
            NSWorkspace.shared.open(candidate)
        } else {
            NSWorkspace.shared.open(gameFolder)
        }
        #endif
    }
}
