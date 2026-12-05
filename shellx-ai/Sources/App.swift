import SwiftUI

@main
struct ShellXAIApp: App {
    @StateObject private var store = SettingsStore.shared
    @StateObject private var chat = ChatViewModel()

    var body: some Scene {
        WindowGroup {
            NavigationView {
                ChatView()
            }
            .navigationViewStyle(.stack)
            .environmentObject(store)
            .environmentObject(chat)
        }
    }
}
