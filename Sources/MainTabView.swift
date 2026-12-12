import SwiftUI

struct MainTabView: View {
    @ObservedObject var store: ZolaAppStore
    @ObservedObject var webBridge: ZaloWebBridge
    @ObservedObject var settings: ZolaRKSettings

    var body: some View {
        TabView {
            InboxView(store: store, webBridge: webBridge, settings: settings)
                .tabItem {
                    Label("Tin nhắn", systemImage: "message.fill")
                }

            ContactsView(store: store)
                .tabItem {
                    Label("Danh bạ", systemImage: "person.2.fill")
                }

            TimelineView(store: store)
                .tabItem {
                    Label("Nhật ký", systemImage: "clock.fill")
                }

            SettingsView(store: store, webBridge: webBridge, settings: settings)
                .tabItem {
                    Label("Cài đặt", systemImage: "gearshape.fill")
                }
        }
        .preferredColorScheme(settings.preferredColorScheme)
    }
}
