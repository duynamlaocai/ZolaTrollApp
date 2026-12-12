import SwiftUI

@main
struct ZalovnApp: App {
    @StateObject private var store = ZolaAppStore()
    @StateObject private var webBridge = ZaloWebBridge()

    var body: some Scene {
        WindowGroup {
            ZStack {
                // Hidden WKWebView engine for Zalo Web (1024x768 desktop viewport so chat.zalo.me renders QR)
                HiddenWebViewContainer(webView: webBridge.webView)
                    .frame(width: 1024, height: 768)
                    .opacity(0.001)
                    .allowsHitTesting(false)

                if store.isAuthenticated || webBridge.isLoggedIn {
                    MainTabView(store: store, webBridge: webBridge, settings: store.settings)
                } else {
                    LoginView(store: store, webBridge: webBridge)
                        .preferredColorScheme(store.settings.preferredColorScheme)
                }
            }
            .tint(Color(red: 0, green: 0.41, blue: 1))
            .task {
                ZolaSoundManager.shared.requestNotificationPermission()
                await store.restoreSavedSession()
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
