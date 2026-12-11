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
    @State private var showDiagnostics = false

    private var canSubmitLogin: Bool {
        store.authPhase != .loading
            && !phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !password.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Header Logo
                    VStack(spacing: 10) {
                        Image("ZalovnLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 76, height: 76)
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                            .shadow(color: .black.opacity(0.12), radius: 8, y: 4)

                        Text("Zalovn")
                            .font(.largeTitle.bold())

                        Text("Đăng nhập bằng số điện thoại")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 16)

                    // Input Fields + Quên mật khẩu
                    VStack(spacing: 12) {
                        HStack(spacing: 10) {
                            Image(systemName: "phone.fill")
                                .foregroundStyle(.secondary)
                                .frame(width: 20)
                            TextField("Số điện thoại (09.., +84..)", text: $phone)
                                .keyboardType(.phonePad)
                                .textContentType(.telephoneNumber)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        .padding(14)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                        HStack(spacing: 10) {
                            Image(systemName: "lock.fill")
                                .foregroundStyle(.secondary)
                                .frame(width: 20)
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
                        .padding(14)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                        HStack {
                            Spacer()
                            Button("Quên mật khẩu?") {
                                showForgotSheet = true
                            }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color(red: 0, green: 0.41, blue: 1))
                        }
                    }

                    // Primary Login Button
                    Button {
                        Task { await store.login(phone: phone, password: password) }
                    } label: {
                        HStack {
                            Spacer()
                            if store.authPhase == .loading {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text("Đăng nhập")
                                    .font(.headline)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 14)
                        .background(canSubmitLogin ? Color(red: 0, green: 0.41, blue: 1) : Color.gray.opacity(0.35))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(!canSubmitLogin)

                    // Direct OTP Login Button (bypasses password endpoint if 2017/2027)
                    Button {
                        Task {
                            await store.requestOtp(phone: phone, method: otpMethod, isForgotPassword: false)
                        }
                    } label: {
                        HStack {
                            Spacer()
                            Text("Đăng nhập bằng mã OTP")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                        }
                        .padding(.vertical, 12)
                        .background(Color(.secondarySystemBackground))
                        .foregroundStyle(Color(red: 0, green: 0.41, blue: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(store.authPhase == .loading || phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    // OTP Block (when triggered)
                    if case .needsOtp(let info, let isForgot) = store.authPhase {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(isForgot ? "Xác thực OTP Quên mật khẩu" : "Xác thực OTP")
                                .font(.headline)
                            Text(info)
                                .font(.footnote)
                                .foregroundStyle(.secondary)

                            Picker("Nhận mã qua", selection: $otpMethod) {
                                Text("Gọi / SMS").tag(ZolaVerificationMethod.callOrSms)
                                Text("Thiết bị gần đây").tag(ZolaVerificationMethod.recentDevice)
                            }
                            .pickerStyle(.segmented)

                            TextField("Nhập mã OTP 6 số", text: $otpCode)
                                .keyboardType(.numberPad)
                                .textContentType(.oneTimeCode)
                                .padding(12)
                                .background(Color(.tertiarySystemBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 10))

                            HStack(spacing: 10) {
                                Button("Gửi lại mã") {
                                    Task {
                                        await store.requestOtp(
                                            phone: phone,
                                            method: otpMethod,
                                            isForgotPassword: isForgot
                                        )
                                    }
                                }
                                .buttonStyle(.bordered)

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
                        .padding(14)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    // Secure Verification Block
                    if case .needsSecureVerification(let urlString) = store.authPhase {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Yêu cầu xác minh bảo mật")
                                .font(.headline)
                            Text("Zalo yêu cầu hoàn tất bước xác minh trên trình duyệt:")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            if let url = URL(string: urlString) {
                                Link("Mở trang xác minh", destination: url)
                                    .buttonStyle(.borderedProminent)
                            } else {
                                Text(urlString).font(.caption).textSelection(.enabled)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    // Error Box (compact, below login button)
                    if let err = store.errorMessage {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(err)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .textSelection(.enabled)

                            if !store.authDiagnostics.isEmpty {
                                Button(showDiagnostics ? "Ẩn chi tiết kỹ thuật" : "Xem chi tiết kỹ thuật") {
                                    showDiagnostics.toggle()
                                }
                                .font(.caption)

                                if showDiagnostics {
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
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color.red.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showForgotSheet) {
                ForgotPasswordSheet(store: store, initialPhone: phone) { usedPhone in
                    phone = usedPhone
                }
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
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Khôi phục truy cập tài khoản")
                        .font(.headline)
                    Text("Nhập số điện thoại để nhận mã OTP quên mật khẩu từ Zalo (đăng nhập trực tiếp vào phiên mới trên máy này).")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                TextField("Số điện thoại đã đăng ký", text: $phone)
                    .keyboardType(.phonePad)
                    .textContentType(.telephoneNumber)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(14)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                Picker("Phương thức nhận mã", selection: $method) {
                    Text("Cuộc gọi / SMS").tag(ZolaVerificationMethod.callOrSms)
                    Text("Thiết bị gần đây").tag(ZolaVerificationMethod.recentDevice)
                }
                .pickerStyle(.segmented)

                Button {
                    onApplyPhone(phone)
                    Task {
                        await store.requestForgotPasswordOtp(phone: phone, method: method)
                        dismiss()
                    }
                } label: {
                    HStack {
                        Spacer()
                        Text("Gửi mã OTP")
                            .font(.headline)
                        Spacer()
                    }
                    .padding(.vertical, 14)
                    .background(phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray.opacity(0.35) : Color(red: 0, green: 0.41, blue: 1))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .disabled(phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if let url = URL(string: "https://id.zalo.me/account?continue=https%3A%2F%2Fchat.zalo.me") {
                    Link("Hoặc đổi mật khẩu trên web Zalo chính thức", destination: url)
                        .font(.footnote)
                        .padding(.top, 4)
                }

                Spacer()
            }
            .padding(20)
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
