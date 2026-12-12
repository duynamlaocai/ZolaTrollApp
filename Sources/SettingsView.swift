import SwiftUI
import ZolaKit

struct SettingsView: View {
    @ObservedObject var store: ZolaAppStore
    @ObservedObject var webBridge: ZaloWebBridge
    @ObservedObject var settings: ZolaRKSettings

    @State private var showQRScanner = false
    @State private var keepAliveStatus: String?

    private var appVersionString: String {
        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "5"
        return "v\(ver) (Build \(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Tài khoản") {
                    HStack(spacing: 12) {
                        Image("ZalovnLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 48, height: 48)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(webBridge.isLoggedIn ? "Zalo Web (Song song)" : (store.ownUser?.displayName ?? "Người dùng Zalovn"))
                                .font(.headline)
                            Text(webBridge.isLoggedIn ? "Không đẩy Zalo chính" : "UID: \(store.ownUidString)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button {
                        showQRScanner = true
                    } label: {
                        Label("Quét QR", systemImage: "qrcode.viewfinder")
                    }

                    if !webBridge.isLoggedIn {
                        Button {
                            Task {
                                let alive = await store.checkSessionAlive()
                                keepAliveStatus = alive ? "Phiên đang hoạt động bình thường." : "Phiên có thể đã hết hạn."
                            }
                        } label: {
                            Label("Kiểm tra kết nối phiên", systemImage: "waveform.path.ecg")
                        }

                        if let keepAliveStatus {
                            Text(keepAliveStatus)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Tuỳ chỉnh") {
                    NavigationLink {
                        ZolaRKSettingsView(settings: settings)
                    } label: {
                        Label("ZolaRK — Tuỳ chỉnh nâng cao", systemImage: "slider.horizontal.3")
                    }
                }

                Section {
                    Button("Đăng xuất", role: .destructive) {
                        if webBridge.isLoggedIn {
                            webBridge.logout()
                        } else {
                            store.logout()
                        }
                    }
                }

                Section("Giới thiệu") {
                    HStack {
                        Text("Ứng dụng")
                        Spacer()
                        Text("Zalovn")
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Phiên bản")
                        Spacer()
                        Text(appVersionString)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Cài đặt")
            .sheet(isPresented: $showQRScanner) {
                QRScannerView()
            }
        }
    }
}

struct ZolaRKSettingsView: View {
    @ObservedObject var settings: ZolaRKSettings

    var body: some View {
        Form {
            Section("Âm thanh & Thông báo (Zalo gốc)") {
                Picker("Âm thanh tin nhắn mới", selection: $settings.messageSoundMode) {
                    Text("Zalo gốc (ChatSound)").tag(0)
                    Text("Âm hệ thống").tag(1)
                    Text("Im lặng").tag(2)
                }

                Button("Nghe thử âm tin nhắn") {
                    ZolaSoundManager.shared.playNewMessage(mode: settings.messageSoundMode)
                }

                Picker("Nhạc chuông cuộc gọi", selection: $settings.callRingtoneMode) {
                    Text("Zalo gốc (phone2)").tag(0)
                    Text("Nhạc chờ Zalo").tag(1)
                    Text("Âm hệ thống").tag(2)
                    Text("Im lặng").tag(3)
                }

                HStack {
                    Button("Nghe thử chuông") {
                        ZolaSoundManager.shared.playCallRingtone(mode: settings.callRingtoneMode)
                    }
                    Spacer()
                    Button("Dừng") {
                        ZolaSoundManager.shared.stopCallRingtone()
                    }
                    .foregroundStyle(.red)
                }

                Toggle("Thông báo tiếng khi có tin mới", isOn: $settings.localNotificationsEnabled)
            }

            Section("Chống thu hồi & Tin nhắn") {
                Toggle("Chống thu hồi tin nhắn (Anti-Recall)", isOn: $settings.antiRecallEnabled)
                Toggle("Giữ cả tin mình đã thu hồi", isOn: $settings.showMyRecall)
                    .disabled(!settings.antiRecallEnabled)
                Toggle("Hiện giây trên giờ tin nhắn", isOn: $settings.showSeconds)
            }

            Section("Quyền riêng tư") {
                Toggle("Ẩn trạng thái Đã xem", isOn: $settings.hideSeenStatus)
                Toggle("Ẩn trạng thái Đang soạn", isOn: $settings.hideTypingStatus)
                Toggle("Chống nhìn trộm (ẩn tên & tin cuối)", isOn: $settings.antiPeekEnabled)
            }

            Section("Giao diện") {
                Picker("Chế độ hiển thị", selection: $settings.appearanceMode) {
                    Text("Hệ thống").tag(0)
                    Text("Sáng").tag(1)
                    Text("Tối").tag(2)
                }

                VStack(alignment: .leading) {
                    Text("Cỡ chữ tin nhắn: \(Int(settings.fontScale * 100))%")
                        .font(.subheadline)
                    Slider(value: $settings.fontScale, in: 0.85...1.35, step: 0.05)
                }
            }
        }
        .navigationTitle("ZolaRK")
        .navigationBarTitleDisplayMode(.inline)
    }
}
