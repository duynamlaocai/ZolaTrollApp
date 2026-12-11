import SwiftUI
import ZolaKit

struct SettingsView: View {
    @ObservedObject var store: ZolaAppStore
    @ObservedObject var settings: ZolaRKSettings

    @State private var showQRScanner = false
    @State private var keepAliveStatus: String?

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
                            Text(store.ownUser?.displayName ?? "Người dùng Zalovn")
                                .font(.headline)
                            Text("UID: \(store.ownUidString)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button {
                        showQRScanner = true
                    } label: {
                        Label("Quét QR đăng nhập Zalo PC", systemImage: "qrcode.viewfinder")
                    }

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

                Section("ZolaRK — Chống thu hồi & Tin nhắn") {
                    Toggle("Chống thu hồi tin nhắn (Anti-Recall)", isOn: $settings.antiRecallEnabled)
                    Toggle("Giữ cả tin mình đã thu hồi", isOn: $settings.showMyRecall)
                        .disabled(!settings.antiRecallEnabled)
                    Toggle("Hiện giây trên giờ tin nhắn", isOn: $settings.showSeconds)
                }

                Section("ZolaRK — Quyền riêng tư") {
                    Toggle("Ẩn trạng thái Đã xem", isOn: $settings.hideSeenStatus)
                    Toggle("Ẩn trạng thái Đang soạn", isOn: $settings.hideTypingStatus)
                    Toggle("Chống nhìn trộm (ẩn tên & tin cuối)", isOn: $settings.antiPeekEnabled)
                }

                Section("ZolaRK — Giao diện") {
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

                Section {
                    Button("Đăng xuất", role: .destructive) {
                        store.logout()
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
