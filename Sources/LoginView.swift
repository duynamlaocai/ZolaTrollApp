import SwiftUI
import UIKit
import ZolaKit

struct LoginView: View {
    @ObservedObject var store: ZolaAppStore
    @ObservedObject var webBridge: ZaloWebBridge

    @State private var loginMode = 0 // 0 = QR Web (no kick), 1 = SĐT / OTP
    @State private var phone = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var otpCode = ""
    @State private var otpMethod: ZolaVerificationMethod = .callOrSms
    @State private var showForgotSheet = false
    @State private var showDiagnostics = false
    @State private var showRawWebSheet = false
    @State private var savedToast = false

    private var canSubmitLogin: Bool {
        store.authPhase != .loading
            && !phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !password.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    // Header Logo
                    VStack(spacing: 8) {
                        Image("ZalovnLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 72, height: 72)
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                            .shadow(color: .black.opacity(0.12), radius: 8, y: 4)

                        Text("Zalovn")
                            .font(.largeTitle.bold())
                    }
                    .padding(.top, 12)

                    Picker("Cách đăng nhập", selection: $loginMode) {
                        Text("QR Web (Không đẩy Zalo chính)").tag(0)
                        Text("SĐT / OTP").tag(1)
                    }
                    .pickerStyle(.segmented)

                    if loginMode == 0 {
                        qrWebLoginSection
                    } else {
                        phoneLoginSection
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
            .sheet(isPresented: $showRawWebSheet) {
                NavigationStack {
                    HiddenWebViewContainer(webView: webBridge.webView)
                        .navigationTitle("Zalo Web")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("Đóng") { showRawWebSheet = false }
                            }
                        }
                }
            }
        }
    }

    private var qrWebLoginSection: some View {
        VStack(spacing: 14) {
            Text("Đăng nhập như Zalo Web — chạy song song, không đẩy tài khoản khỏi Zalo chính trên điện thoại.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(.secondarySystemBackground))
                    .frame(width: 240, height: 240)

                if let qr = webBridge.qrImage {
                    Image(uiImage: qr)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(width: 210, height: 210)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    VStack(spacing: 10) {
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

            Button("Mở trang Web gốc (nếu cần xác minh)") {
                showRawWebSheet = true
            }
            .font(.footnote)
            .padding(.top, 4)
        }
        .padding(.top, 6)
    }

    private var phoneLoginSection: some View {
        VStack(spacing: 14) {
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

            Button {
                Task { await store.login(phone: phone, password: password) }
            } label: {
                HStack {
                    Spacer()
                    if store.authPhase == .loading {
                        ProgressView().tint(.white)
                    } else {
                        Text("Đăng nhập").font(.headline)
                    }
                    Spacer()
                }
                .padding(.vertical, 14)
                .background(canSubmitLogin ? Color(red: 0, green: 0.41, blue: 1) : Color.gray.opacity(0.35))
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .disabled(!canSubmitLogin)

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

            if case .needsOtp(let info, let isForgot) = store.authPhase {
                VStack(alignment: .leading, spacing: 12) {
                    Text(isForgot ? "Xác thực OTP Quên mật khẩu" : "Xác thực OTP")
                        .font(.headline)
                    Text(info).font(.footnote).foregroundStyle(.secondary)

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
                                await store.requestOtp(phone: phone, method: otpMethod, isForgotPassword: isForgot)
                            }
                        }
                        .buttonStyle(.bordered)

                        Button("Xác nhận OTP") {
                            Task {
                                await store.submitOtp(phone: phone, password: password, code: otpCode, isForgotPassword: isForgot)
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

            if let err = store.errorMessage {
                VStack(alignment: .leading, spacing: 8) {
                    Text(err).font(.footnote).foregroundStyle(.red).textSelection(.enabled)
                    if !store.authDiagnostics.isEmpty {
                        Button(showDiagnostics ? "Ẩn chi tiết kỹ thuật" : "Xem chi tiết kỹ thuật") {
                            showDiagnostics.toggle()
                        }
                        .font(.caption)
                        if showDiagnostics {
                            Text(store.authDiagnostics.joined(separator: "\n"))
                                .font(.caption2.monospaced())
                                .textSelection(.enabled)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color.red.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12))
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
                Text("Nhập số điện thoại để nhận mã OTP quên mật khẩu từ Zalo.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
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
                        Text("Gửi mã OTP").font(.headline)
                        Spacer()
                    }
                    .padding(.vertical, 14)
                    .background(phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray.opacity(0.35) : Color(red: 0, green: 0.41, blue: 1))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .disabled(phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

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
