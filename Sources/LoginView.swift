import Photos
import SwiftUI
import UIKit

struct LoginView: View {
    @ObservedObject var store: ZolaAppStore
    @ObservedObject var webBridge: ZaloWebBridge
    @Binding var isInteractiveWebPresented: Bool

    @State private var saveStatusMessage: String?
    @State private var showShareSheet = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 10) {
                        Image("ZalovnLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 76, height: 76)
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                            .shadow(color: .black.opacity(0.12), radius: 8, y: 4)

                        Text("Zalovn")
                            .font(.largeTitle.bold())

                        Text("Đăng nhập Zalo Web — không đẩy Zalo chính")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 20)

                    ZStack {
                        RoundedRectangle(cornerRadius: 18)
                            .fill(Color(.secondarySystemBackground))
                            .frame(width: 250, height: 250)

                        if let qr = webBridge.qrImage {
                            Image(uiImage: qr)
                                .resizable()
                                .interpolation(.none)
                                .scaledToFit()
                                .frame(width: 216, height: 216)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        } else {
                            VStack(spacing: 12) {
                                ProgressView()
                                Text(webBridge.statusText)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal)
                            }
                        }
                    }

                    if let saveStatusMessage {
                        Text(saveStatusMessage)
                            .font(.caption.bold())
                            .foregroundStyle(saveStatusMessage.contains("lỗi") || saveStatusMessage.contains("Chưa") ? .red : .green)
                            .multilineTextAlignment(.center)
                    }

                    HStack(spacing: 10) {
                        Button {
                            saveQRToPhotos()
                        } label: {
                            Label("Lưu QR", systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(webBridge.qrImage == nil)

                        Button {
                            showShareSheet = true
                        } label: {
                            Label("Gửi QR", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.bordered)
                        .disabled(webBridge.qrImage == nil)

                        Button {
                            webBridge.reloadQR()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.bordered)
                    }

                    Divider()
                        .padding(.vertical, 4)

                    VStack(spacing: 10) {
                        Text("Lưu ý: Zalo chặn quét QR đăng nhập từ thư viện ảnh trên cùng 1 máy. Hãy gửi QR sang máy/màn hình khác để quét bằng camera, hoặc bấm nút bên dưới để đăng nhập SĐT trực tiếp trên Zalo Web:")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)

                        Button {
                            isInteractiveWebPresented = true
                        } label: {
                            HStack {
                                Spacer()
                                Label("Đăng nhập SĐT trên Zalo Web", systemImage: "globe")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                            }
                            .padding(.vertical, 12)
                            .background(Color(.secondarySystemBackground))
                            .foregroundStyle(Color(red: 0, green: 0.41, blue: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $isInteractiveWebPresented) {
                NavigationStack {
                    HiddenWebViewContainer(webView: webBridge.webView)
                        .navigationTitle("Đăng nhập Zalo Web")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("Đóng") { isInteractiveWebPresented = false }
                            }
                        }
                }
            }
            .sheet(isPresented: $showShareSheet) {
                if let qr = webBridge.qrImage {
                    ShareSheet(items: [qr])
                }
            }
        }
    }

    private func saveQRToPhotos() {
        guard let qr = webBridge.qrImage else { return }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            DispatchQueue.main.async {
                guard status == .authorized || status == .limited else {
                    saveStatusMessage = "Chưa có quyền lưu ảnh. Bật trong Cài đặt > Zalovn."
                    return
                }
                PHPhotoLibrary.shared().performChanges({
                    PHAssetChangeRequest.creationRequestForAsset(from: qr)
                }) { success, error in
                    DispatchQueue.main.async {
                        if success {
                            saveStatusMessage = "Đã lưu ảnh QR vào Thư viện ảnh"
                        } else {
                            saveStatusMessage = "Lưu ảnh lỗi: \(error?.localizedDescription ?? "Không rõ")"
                        }
                    }
                }
            }
        }
    }
}

private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
