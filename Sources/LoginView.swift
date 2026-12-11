import SwiftUI
import UIKit
import ZolaKit

struct LoginView: View {
    @ObservedObject var store: ZolaAppStore

    @State private var phone = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var otpCode = ""
    @State private var otpMethod: ZolaVerificationMethod = .callOrSms
    @State private var showForgotSheet = false
    @State private var showQRScanner = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        Image("ZalovnLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 56, height: 56)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Zalovn")
                                .font(.title2.bold())
                            Text("Đăng nhập tài khoản Zalo")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Thông tin đăng nhập") {
                    TextField("Số điện thoại (09.., 84.., +84..)", text: $phone)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    HStack {
                        Group {
                            if showPassword {
                                TextField("Mật khẩu", text: $password)
                            } else {
                                SecureField("Mật khẩu", text: $password)
                            }
                        }
                        .textContentType(.password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                        Button {
                            showPassword.toggle()
                        } label: {
                            Image(systemName: showPassword ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if case .needsOtp(let info, let isForgot) = store.authPhase {
                    Section(isForgot ? "Xác thực OTP Quên mật khẩu" : "Xác thực OTP") {
                        Text(info)
                            .font(.footnote)
                            .foregroundStyle(.secondary)

                        Picker("Nhận mã qua", selection: $otpMethod) {
                            Text("Gọi / SMS").tag(ZolaVerificationMethod.callOrSms)
                            Text("Thiết bị gần đây").tag(ZolaVerificationMethod.recentDevice)
                        }
                        .pickerStyle(.segmented)

                        Button("Gửi / Gửi lại mã OTP") {
                            Task {
                                await store.requestOtp(
                                    phone: phone,
                                    method: otpMethod,
                                    isForgotPassword: isForgot
                                )
                            }
                        }

                        TextField("Nhập mã OTP 6 số", text: $otpCode)
                            .keyboardType(.numberPad)
                            .textContentType(.oneTimeCode)

                        Button("Xác nhận OTP") {
                            Task {
                                await store.submitOtp(
                                    phone: phone,
                                    password: password,
                                    code: otpCode,
                                    isForgotPassword: isForgot
                                )
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(otpCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                if case .needsSecureVerification(let urlString) = store.authPhase {
                    Section("Xác minh bảo mật") {
                        Text("Zalo yêu cầu xác minh trên trình duyệt:")
                            .font(.footnote)
                        if let url = URL(string: urlString) {
                            Link("Mở trang xác minh", destination: url)
                        } else {
                            Text(urlString).font(.caption).textSelection(.enabled)
                        }
                    }
                }

                if let err = store.errorMessage {
                    Section("Thông báo lỗi") {
                        Text(err)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .textSelection(.enabled)

                        if !store.authDiagnostics.isEmpty {
                            DisclosureGroup("Chi tiết kỹ thuật") {
                                Text(store.authDiagnostics.joined(separator: "\n"))
                                    .font(.caption2.monospaced())
                                    .textSelection(.enabled)
                                Button("Sao chép log") {
                                    UIPasteboard.general.string = store.authDiagnostics.joined(separator: "\n")
                                }
                                .font(.caption)
                            }
                        }
                    }
                }

                Section {
                    Button {
                        Task { await store.login(phone: phone, password: password) }
                    } label: {
                        HStack {
                            Spacer()
                            if store.authPhase == .loading {
                                ProgressView()
                            } else {
                                Text("Đăng nhập")
                                    .fontWeight(.semibold)
                            }
                            Spacer()
                        }
                    }
                    .disabled(
                        store.authPhase == .loading
                            || phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || password.isEmpty
                    )

                    Button("Quên mật khẩu?") {
                        showForgotSheet = true
                    }
                    .foregroundStyle(.blue)

                    Button {
                        showQRScanner = true
                    } label: {
                        Label("Quét mã QR (PC / Kết bạn)", systemImage: "qrcode.viewfinder")
                    }
                }
            }
            .navigationTitle("Zalovn")
            .sheet(isPresented: $showForgotSheet) {
                ForgotPasswordSheet(store: store, initialPhone: phone) { usedPhone in
                    phone = usedPhone
                }
            }
            .sheet(isPresented: $showQRScanner) {
                QRScannerView()
            }
        }
    }
}

private struct ForgotPasswordSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: ZolaAppStore

    @State private var phone: String
    @State private var method: ZolaVerificationMethod = .callOrSms
    let onApplyPhone: (String) -> Void

    init(store: ZolaAppStore, initialPhone: String, onApplyPhone: @escaping (String) -> Void) {
        self.store = store
        self._phone = State(initialValue: initialPhone)
        self.onApplyPhone = onApplyPhone
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Khôi phục truy cập bằng OTP") {
                    TextField("Số điện thoại đã đăng ký", text: $phone)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Picker("Phương thức nhận mã", selection: $method) {
                        Text("Cuộc gọi / SMS").tag(ZolaVerificationMethod.callOrSms)
                        Text("Thiết bị gần đây").tag(ZolaVerificationMethod.recentDevice)
                    }
                    .pickerStyle(.segmented)

                    Text("Zalo sẽ gửi mã xác nhận quên mật khẩu để đăng nhập lại phiên mới trên máy này.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Button {
                        onApplyPhone(phone)
                        Task {
                            await store.requestForgotPasswordOtp(phone: phone, method: method)
                            dismiss()
                        }
                    } label: {
                        HStack {
                            Spacer()
                            Text("Gửi mã xác nhận")
                                .fontWeight(.semibold)
                            Spacer()
                        }
                    }
                    .disabled(phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                Section("Đổi mật khẩu trên web chính thức") {
                    if let url = URL(string: "https://id.zalo.me/account?continue=https%3A%2F%2Fchat.zalo.me") {
                        Link("Mở trang khôi phục Zalo chính thức", destination: url)
                    }
                }
            }
            .navigationTitle("Quên mật khẩu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}
