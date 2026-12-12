import SwiftUI
import UIKit

struct LoginView: View {
    @ObservedObject var store: ZolaAppStore
    @ObservedObject var webBridge: ZaloWebBridge

    @State private var savedToast = false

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
                    .padding(.top, 24)

                    ZStack {
                        RoundedRectangle(cornerRadius: 18)
                            .fill(Color(.secondarySystemBackground))
                            .frame(width: 260, height: 260)

                        if let qr = webBridge.qrImage {
                            Image(uiImage: qr)
                                .resizable()
                                .interpolation(.none)
                                .scaledToFit()
                                .frame(width: 224, height: 224)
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

                    if savedToast {
                        Text("Đã lưu ảnh QR vào Thư viện ảnh")
                            .font(.caption.bold())
                            .foregroundStyle(.green)
                    }

                    HStack(spacing: 12) {
                        Button {
                            if let qr = webBridge.qrImage {
                                UIImageWriteToSavedPhotosAlbum(qr, nil, nil, nil)
                                savedToast = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { savedToast = false }
                            }
                        } label: {
                            Label("Lưu ảnh QR", systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(webBridge.qrImage == nil)

                        Button {
                            webBridge.reloadQR()
                        } label: {
                            Label("Tải lại QR", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.bordered)
                    }

                    Text("1. Bấm Lưu ảnh QR\n2. Mở app Zalo chính → Quét QR → Chọn ảnh vừa lưu\n3. Xác nhận đăng nhập, app sẽ tự vào Hộp thư")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
