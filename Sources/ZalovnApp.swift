import SwiftUI

@main
struct ZalovnApp: App {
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
            .tint(Color(red: 0, green: 0.41, blue: 1))
            .task {
                await store.restoreSavedSession()
            }
        }
    }
}
