import Foundation
import Combine
import SwiftUI
import AppKit
import UserNotifications

extension GameManager {
    func requestNotificationPermissionIfNeeded() {
        #if canImport(UserNotifications)
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
        #endif
    }

    func notify(_ title: String, _ body: String) {
        #if canImport(UserNotifications)
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
        #endif
    }
}
