import SwiftUI

@main
struct ZolaTrollApp: App {
    @StateObject private var store = ZolaAppStore()

    var body: some Scene {
        WindowGroup {
            Group {
                if store.isAuthenticated {
                    MainTabView(store: store, settings: store.settings)
                } else {
                    LoginView(store: store)
                        .preferredColorScheme(store.settings.preferredColorScheme)
                }
            }
            .task {
                await store.restoreSavedSession()
            }
        }
    }
}
