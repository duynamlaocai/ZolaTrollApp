import SwiftUI

@main
struct ZalovnApp: App {
    @StateObject private var store = ZolaAppStore()
    @StateObject private var webBridge = ZaloWebBridge()

    var body: some Scene {
        WindowGroup {
            Group {
                if webBridge.isLoggedIn || store.isAuthenticated {
                    MainTabView(store: store, webBridge: webBridge, settings: store.settings)
                } else {
                    LoginView(store: store, webBridge: webBridge)
                        .preferredColorScheme(store.settings.preferredColorScheme)
                }
            }
            .background {
                // .background never expands the root view's width!
                HiddenWebViewContainer(webView: webBridge.webView)
                    .frame(width: 1024, height: 768)
                    .opacity(0.001)
                    .allowsHitTesting(false)
            }
            .tint(Color(red: 0, green: 0.41, blue: 1))
            .task {
                ZolaSoundManager.shared.requestNotificationPermission()
            }
            .onChange(of: webBridge.conversations) { newList in
                let totalUnread = newList.reduce(0) { $0 + $1.unreadCount }
                if totalUnread > 0 {
                    ZolaSoundManager.shared.playNewMessage(mode: store.settings.messageSoundMode)
                    if store.settings.localNotificationsEnabled, let firstUnread = newList.first(where: { $0.unreadCount > 0 }) {
                        ZolaSoundManager.shared.postLocalNotification(
                            title: firstUnread.title.isEmpty ? "Tin nhắn mới" : firstUnread.title,
                            body: firstUnread.lastMessage,
                            soundMode: store.settings.messageSoundMode
                        )
                    }
                }
            }
        }
    }
}
