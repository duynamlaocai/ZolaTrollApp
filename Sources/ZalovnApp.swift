import SwiftUI

@main
struct ZalovnApp: App {
    @StateObject private var store = ZolaAppStore()
    @StateObject private var webBridge = ZaloWebBridge()
    @State private var isInteractiveWebPresented = false

    var body: some Scene {
        WindowGroup {
            ZStack {
                if !isInteractiveWebPresented {
                    // Full-opacity 390x844 WKWebView behind opaque app background so WebKit never throttles JS/rendering
                    HiddenWebViewContainer(webView: webBridge.webView)
                        .frame(width: 390, height: 844)
                }

                Color(.systemBackground)
                    .ignoresSafeArea()

                if webBridge.isLoggedIn || store.isAuthenticated {
                    MainTabView(store: store, webBridge: webBridge, settings: store.settings)
                } else {
                    LoginView(
                        store: store,
                        webBridge: webBridge,
                        isInteractiveWebPresented: $isInteractiveWebPresented
                    )
                    .preferredColorScheme(store.settings.preferredColorScheme)
                }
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
