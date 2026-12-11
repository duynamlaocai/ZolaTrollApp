import Foundation
import SwiftUI
import ZolaKit

@MainActor
final class ZolaAppStore: ObservableObject {
    enum AuthPhase: Equatable {
        case idle
        case loading
        case needsOtp(message: String)
        case needsSecureVerification(urlString: String)
    }

    @Published var isAuthenticated = false
    @Published var authPhase: AuthPhase = .idle
    @Published var errorMessage: String?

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

    func login(phone: String, password: String) async {
        errorMessage = nil
        authPhase = .loading
        do {
            let outcome = try await authClient.login(phone: phone, password: password)
            await handleLoginOutcome(outcome)
        } catch {
            authPhase = .idle
            errorMessage = error.localizedDescription
        }
    }

    func requestOtp(phone: String, method: ZolaVerificationMethod) async {
        errorMessage = nil
        authPhase = .loading
        do {
            let challenge = await authClient.latestChallenge()
            let request = try await authClient.requestVerificationCode(
                phone: phone,
                method: method,
                existingChallenge: challenge
            )
            activeChallenge = request.challenge
            authPhase = .needsOtp(message: request.deliveryMessage)
        } catch {
            authPhase = .needsOtp(message: "Không gửi được yêu cầu OTP: \(error.localizedDescription)")
        }
    }

    func submitOtp(phone: String, password: String, code: String) async {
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
                errorMessage = "Thiếu phiên challenge OTP, vui lòng đăng nhập lại."
                return
            }
            let outcome = try await authClient.submitVerificationCode(
                phone: phone,
                password: password,
                code: code,
                challenge: challenge
            )
            await handleLoginOutcome(outcome)
        } catch {
            authPhase = .needsOtp(message: "Lỗi xác thực OTP: \(error.localizedDescription)")
        }
    }

    private func handleLoginOutcome(_ outcome: ZolaLoginOutcome) async {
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
            authPhase = .needsOtp(message: "Zalo yêu cầu mã OTP trên thiết bị mới.")
        case .secureVerification(let check):
            authPhase = .needsSecureVerification(urlString: check.secureUrl)
        case .rejected(let code, let message, _):
            authPhase = .idle
            errorMessage = "Đăng nhập thất bại (\(code ?? -1)): \(message ?? "Không rõ nguyên nhân")"
        }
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
