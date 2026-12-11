import SwiftUI
import ZolaKit

struct LoginView: View {
    @ObservedObject var store: ZolaAppStore

    @State private var phone = ""
    @State private var password = ""
    @State private var otpCode = ""
    @State private var otpMethod: ZolaVerificationMethod = .callOrSms

    var body: some View {
        NavigationStack {
            Form {
                Section("Tài khoản Zalo") {
                    TextField("Số điện thoại (vd: 0901234567)", text: $phone)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                    SecureField("Mật khẩu", text: $password)
                        .textContentType(.password)
                }

                if case .needsOtp(let info) = store.authPhase {
                    Section("Xác thực OTP") {
                        Text(info)
                            .font(.footnote)
                            .foregroundStyle(.secondary)

                        Picker("Nhận mã qua", selection: $otpMethod) {
                            Text("Gọi / SMS").tag(ZolaVerificationMethod.callOrSms)
                            Text("Thiết bị gần đây").tag(ZolaVerificationMethod.recentDevice)
                        }
                        .pickerStyle(.segmented)

                        Button("Gửi mã OTP") {
                            Task { await store.requestOtp(phone: phone, method: otpMethod) }
                        }

                        TextField("Nhập mã OTP", text: $otpCode)
                            .keyboardType(.numberPad)

                        Button("Xác nhận OTP") {
                            Task { await store.submitOtp(phone: phone, password: password, code: otpCode) }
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
                    Section {
                        Text(err)
                            .font(.footnote)
                            .foregroundStyle(.red)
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
                }
            }
            .navigationTitle("ZolaTroll")
        }
    }
}
