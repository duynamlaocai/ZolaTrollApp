import SwiftUI

@main
struct ZolaTrollApp: App {
    @StateObject private var store = ZolaAppStore()

    var body: some Scene {
        WindowGroup {
            Group {
                if store.isAuthenticated {
                    InboxView(store: store)
                } else {
                    LoginView(store: store)
                }
            }
            .task {
                await store.restoreSavedSession()
            }
        }
    }
}
