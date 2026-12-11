import Foundation
import SwiftUI
import ZolaKit

@MainActor
final class ZolaAppStore: ObservableObject {
    enum AuthPhase: Equatable {
        case idle
        case loading
        case needsOtp(message: String, isForgotPassword: Bool)
        case needsSecureVerification(urlString: String)
    }

    @Published var isAuthenticated = false
    @Published var authPhase: AuthPhase = .idle
    @Published var errorMessage: String?
    @Published var authDiagnostics: [String] = []

    @Published var ownUser: ZolaUser?
    @Published var ownUidString: String = ""
    @Published var conversations: [ZolaConversation] = []
    @Published var messagesByThread: [Int64: [ZolaMessage]] = [:]
    @Published var isSyncing = false

    private let authClient = ZolaLoginClient()
    private var activeChallenge: ZolaLoginChallenge?
    private var api: ZolaClient?
    private var eventTask: Task<Void, Never>?

    private static let lastUidKey = "zola_last_uid"

    func restoreSavedSession() async {
        let savedUid = UserDefaults.standard.integer(forKey: Self.lastUidKey)
        guard savedUid > 0 else { return }
        do {
            let client = try Zola().loadKeychainSession(uid: Int64(savedUid))
            self.api = client
            self.ownUidString = await client.getOwnId()
            self.isAuthenticated = true
            await refreshInbox()
            startEventLoop()
            await loadAccountInfo()
        } catch {
            UserDefaults.standard.removeObject(forKey: Self.lastUidKey)
        }
    }

    func login(phone rawPhone: String, password: String, preferDirectEndpoint: Bool = false) async {
        let phone = Self.cleanPhoneInput(rawPhone)
        errorMessage = nil
        authDiagnostics = []
        authPhase = .loading
        do {
            let outcome = try await authClient.login(
                phone: phone,
                password: password,
                sourceSwitch: 0,
                preferDirectPasswordEndpoint: preferDirectEndpoint
            )
            await handleLoginOutcome(outcome, isForgotPassword: false)
        } catch {
            authPhase = .idle
            errorMessage = error.localizedDescription
            authDiagnostics = await authClient.diagnostics()
        }
    }

    func requestForgotPasswordOtp(phone rawPhone: String, method: ZolaVerificationMethod) async {
        let phone = Self.cleanPhoneInput(rawPhone)
        errorMessage = nil
        authDiagnostics = []
        authPhase = .loading
        do {
            let prior = ZolaLoginChallenge(
                fields: ["otp"],
                method: method,
                isForgotPassword: true
            )
            let request = try await authClient.requestVerificationCode(
                phone: phone,
                method: method,
                existingChallenge: prior
            )
            activeChallenge = request.challenge
            if let secure = request.secureVerification {
                authPhase = .needsSecureVerification(urlString: secure.secureUrl)
            } else {
                authPhase = .needsOtp(message: request.deliveryMessage, isForgotPassword: true)
            }
        } catch {
            authPhase = .idle
            errorMessage = "Không gửi được OTP quên mật khẩu: \(error.localizedDescription)"
            authDiagnostics = await authClient.diagnostics()
        }
    }

    func requestOtp(phone rawPhone: String, method: ZolaVerificationMethod, isForgotPassword: Bool) async {
        let phone = Self.cleanPhoneInput(rawPhone)
        errorMessage = nil
        authPhase = .loading
        do {
            let existing = await authClient.latestChallenge()
            let seed: ZolaLoginChallenge?
            if isForgotPassword {
                seed = existing ?? ZolaLoginChallenge(fields: ["otp"], method: method, isForgotPassword: true)
            } else {
                seed = existing
            }
            let request = try await authClient.requestVerificationCode(
                phone: phone,
                method: method,
                existingChallenge: seed
            )
            activeChallenge = request.challenge
            if let secure = request.secureVerification {
                authPhase = .needsSecureVerification(urlString: secure.secureUrl)
            } else {
                authPhase = .needsOtp(message: request.deliveryMessage, isForgotPassword: isForgotPassword)
            }
        } catch {
            authPhase = .needsOtp(
                message: "Không gửi được yêu cầu OTP: \(error.localizedDescription)",
                isForgotPassword: isForgotPassword
            )
            authDiagnostics = await authClient.diagnostics()
        }
    }

    func submitOtp(phone rawPhone: String, password: String, code: String, isForgotPassword: Bool) async {
        let phone = Self.cleanPhoneInput(rawPhone)
        errorMessage = nil
        authPhase = .loading
        do {
            let challenge: ZolaLoginChallenge?
            if let activeChallenge {
                challenge = activeChallenge
            } else {
                challenge = await authClient.latestChallenge()
            }
            guard let challenge else {
                authPhase = .idle
                errorMessage = "Thiếu phiên challenge OTP, vui lòng thử lại."
                return
            }
            let outcome = try await authClient.submitVerificationCode(
                phone: phone,
                password: password,
                code: code,
                challenge: challenge
            )
            await handleLoginOutcome(outcome, isForgotPassword: isForgotPassword)
        } catch {
            authPhase = .needsOtp(
                message: "Lỗi xác thực OTP: \(error.localizedDescription)",
                isForgotPassword: isForgotPassword
            )
            authDiagnostics = await authClient.diagnostics()
        }
    }

    func resetAuthPhase() {
        authPhase = .idle
        errorMessage = nil
        authDiagnostics = []
    }

    private func handleLoginOutcome(_ outcome: ZolaLoginOutcome, isForgotPassword: Bool) async {
        switch outcome {
        case .success(let result):
            do {
                let session = try result.makeSession()
                try ZolaKeychainSessionStore().save(session)
                UserDefaults.standard.set(Int(session.uid), forKey: Self.lastUidKey)
                let client = Zola().login(session: session)
                self.api = client
                self.ownUidString = await client.getOwnId()
                self.authPhase = .idle
                self.authDiagnostics = []
                self.isAuthenticated = true
                await refreshInbox()
                startEventLoop()
                await loadAccountInfo()
            } catch {
                authPhase = .idle
                errorMessage = "Lưu phiên thất bại: \(error.localizedDescription)"
            }
        case .challenge:
            activeChallenge = await authClient.latestChallenge()
            authPhase = .needsOtp(
                message: "Zalo yêu cầu xác minh OTP trên thiết bị mới.",
                isForgotPassword: isForgotPassword
            )
        case .secureVerification(let check):
            authPhase = .needsSecureVerification(urlString: check.secureUrl)
        case .rejected(let code, let message, let rawPreview):
            authPhase = .idle
            if code == 2027 {
                errorMessage = "Zalo đang giới hạn tần suất đăng nhập (mã 2027: Too many request). Vui lòng đợi 5–15 phút hoặc dùng nút Đăng nhập bằng OTP bên dưới."
            } else if code == 2017 {
                errorMessage = "Zalo từ chối xác thực mật khẩu (mã 2017). Bạn có thể thử Đăng nhập bằng mã OTP bên dưới."
            } else {
                let detail = message?.isEmpty == false ? message! : rawPreview
                errorMessage = "Đăng nhập thất bại (mã \(code ?? -1)): \(detail)"
            }
            authDiagnostics = await authClient.diagnostics()
        }
    }

    private static func cleanPhoneInput(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\u{00A0}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func loadAccountInfo() async {
        guard let api else { return }
        if let info = try? await api.fetchAccountInfo() {
            ownUser = info
        }
    }

    func refreshInbox() async {
        guard let api else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            let list = try await api.syncInbox(discoverGroups: true)
            await api.primeWatermarks(from: list)
            conversations = list
            for conv in list {
                if !conv.messages.isEmpty {
                    messagesByThread[conv.threadId] = conv.messages
                } else if let last = conv.lastMessage, messagesByThread[conv.threadId] == nil {
                    messagesByThread[conv.threadId] = [last]
                }
            }
        } catch {
            errorMessage = "Đồng bộ hộp thư lỗi: \(error.localizedDescription)"
        }
    }

    func sendMessage(text: String, threadId: Int64, isGroup: Bool) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let api else { return }
        do {
            let receipt = try await api.sendMessage(
                ZolaMessagePayload(msg: trimmed),
                threadId: threadId,
                type: isGroup ? .group : .user,
                dryRun: false
            )
            if receipt.sent {
                let localMsg = ZolaMessage(
                    id: receipt.serverGlobalMsgId ?? Int64(Date().timeIntervalSince1970 * 1000),
                    cliMsgId: receipt.clientIdMs,
                    threadId: threadId,
                    isGroup: isGroup,
                    senderId: Int64(ownUidString) ?? 0,
                    senderName: ownUser?.displayName ?? "Tôi",
                    toId: threadId,
                    tsMs: Int64(Date().timeIntervalSince1970 * 1000),
                    msgType: "webchat",
                    kind: "text",
                    text: trimmed,
                    attachments: [],
                    quote: nil,
                    isSelf: true,
                    isCloud: false,
                    mcrypt: 0,
                    source: "local",
                    reactions: [],
                    hasReactionSnapshot: false
                )
                appendMessage(localMsg)
            }
        } catch {
            errorMessage = "Gửi tin lỗi: \(error.localizedDescription)"
        }
    }

    func logout() {
        eventTask?.cancel()
        eventTask = nil
        if let uid = Int64(ownUidString) {
            try? ZolaKeychainSessionStore().delete(account: String(uid))
        }
        UserDefaults.standard.removeObject(forKey: Self.lastUidKey)
        api = nil
        isAuthenticated = false
        ownUser = nil
        ownUidString = ""
        conversations = []
        messagesByThread = [:]
        authPhase = .idle
        errorMessage = nil
        authDiagnostics = []
    }

    private func startEventLoop() {
        eventTask?.cancel()
        guard let api else { return }
        eventTask = Task { [weak self] in
            do {
                for try await event in api.events(intervalSeconds: 2) {
                    guard !Task.isCancelled, let self else { break }
                    switch event.type {
                    case "message.new", "message.updated":
                        if let msg = event.message {
                            self.appendMessage(msg)
                        }
                    case "session.expired":
                        self.errorMessage = "Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại."
                        self.logout()
                        return
                    default:
                        break
                    }
                }
            } catch {
                if !Task.isCancelled {
                    self?.errorMessage = "Mất kết nối realtime: \(error.localizedDescription)"
                }
            }
        }
    }

    private func appendMessage(_ msg: ZolaMessage) {
        var list = messagesByThread[msg.threadId] ?? []
        if !list.contains(where: { $0.id == msg.id && $0.cliMsgId == msg.cliMsgId }) {
            list.append(msg)
            list.sort { $0.tsMs < $1.tsMs }
            messagesByThread[msg.threadId] = list
        }
    }
}
