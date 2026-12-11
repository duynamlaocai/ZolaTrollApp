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
    @Published var recalledMsgIds: Set<Int64> = []
    @Published var isSyncing = false

    // Contacts
    @Published var friends: [ZolaUser] = []
    @Published var friendRequests: [ZolaFriendRequest] = []
    @Published var isLoadingContacts = false

    // Timeline
    @Published var timelinePosts: [ZolaFeedPost] = []
    @Published var isLoadingTimeline = false
    @Published var timelineError: String?

    let settings = ZolaRKSettings()

    private let authClient = ZolaLoginClient()
    private var activeChallenge: ZolaLoginChallenge?
    private var api: ZolaClient?
    private var eventTask: Task<Void, Never>?
    private var messageStore: ZolaMessageStore?

    private static let lastUidKey = "zola_last_uid"

    private func openMessageStoreIfNeeded() {
        guard messageStore == nil else { return }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("Zalovn", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dbURL = dir.appendingPathComponent("messages.sqlite")
        messageStore = try? ZolaMessageStore(fileURL: dbURL)
    }

    func restoreSavedSession() async {
        let savedUid = UserDefaults.standard.integer(forKey: Self.lastUidKey)
        guard savedUid > 0 else { return }
        do {
            let client = try Zola().loadKeychainSession(uid: Int64(savedUid))
            self.api = client
            self.ownUidString = await client.getOwnId()
            self.isAuthenticated = true
            openMessageStoreIfNeeded()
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
                openMessageStoreIfNeeded()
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

    func checkSessionAlive() async -> Bool {
        guard let api else { return false }
        return (try? await api.keepAlive()) ?? false
    }

    // MARK: - Inbox & Messages

    func preloadCachedMessages(for threadId: Int64) {
        guard let messageStore, let uid = Int64(ownUidString) else { return }
        if let cached = try? messageStore.messages(accountUid: uid, threadId: threadId, limit: 80), !cached.isEmpty {
            let existing = messagesByThread[threadId] ?? []
            var merged = existing
            for m in cached where !merged.contains(where: { $0.id == m.id && $0.cliMsgId == m.cliMsgId }) {
                merged.append(m)
            }
            merged.sort { $0.tsMs < $1.tsMs }
            messagesByThread[threadId] = merged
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
            if let messageStore, let uid = Int64(ownUidString) {
                try? messageStore.upsertConversations(list.map { (accountUid: uid, conversation: $0) })
            }
            for conv in list {
                if !conv.messages.isEmpty {
                    var current = messagesByThread[conv.threadId] ?? []
                    for msg in conv.messages {
                        if !current.contains(where: { $0.id == msg.id && $0.cliMsgId == msg.cliMsgId }) {
                            current.append(msg)
                        }
                    }
                    current.sort { $0.tsMs < $1.tsMs }
                    messagesByThread[conv.threadId] = current
                } else if let last = conv.lastMessage, messagesByThread[conv.threadId] == nil {
                    messagesByThread[conv.threadId] = [last]
                }
            }
        } catch {
            errorMessage = "Đồng bộ hộp thư lỗi: \(error.localizedDescription)"
        }
    }

    func loadOlderGroupMessages(gid: Int64) async {
        guard let api,
              let oldest = messagesByThread[gid]?.first?.id else { return }
        do {
            let page = try await api.fetchOlderGroupHistory(gid: gid, beforeGlobalMsgId: oldest)
            guard !page.messages.isEmpty else { return }
            var current = messagesByThread[gid] ?? []
            for msg in page.messages where !current.contains(where: { $0.id == msg.id && $0.cliMsgId == msg.cliMsgId }) {
                current.append(msg)
            }
            current.sort { $0.tsMs < $1.tsMs }
            messagesByThread[gid] = current
        } catch {
            errorMessage = "Tải tin cũ hơn lỗi: \(error.localizedDescription)"
        }
    }

    func sendMessage(text: String, threadId: Int64, isGroup: Bool, replyTo: ZolaMessage? = nil) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let api else { return }
        do {
            let receipt: ZolaSendReceipt
            if let quote = replyTo?.quote, !isGroup {
                receipt = try await api.sendQuotedText(
                    text: trimmed,
                    threadId: threadId,
                    quote: quote,
                    dryRun: false
                )
            } else {
                receipt = try await api.sendMessage(
                    ZolaMessagePayload(msg: trimmed, quote: replyTo?.quote),
                    threadId: threadId,
                    type: isGroup ? .group : .user,
                    dryRun: false
                )
            }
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
                    quote: replyTo?.quote,
                    isSelf: true,
                    isCloud: false,
                    mcrypt: 0,
                    source: "local",
                    reactions: [],
                    hasReactionSnapshot: false
                )
                appendOrUpdateMessage(localMsg, isUpdate: false)
            }
        } catch {
            errorMessage = "Gửi tin lỗi: \(error.localizedDescription)"
        }
    }

    func sendPhoto(imageData: Data, threadId: Int64, isGroup: Bool) async {
        guard let api else { return }
        do {
            _ = try await api.uploadAndSendPhoto(
                imageData: imageData,
                threadId: threadId,
                type: isGroup ? .group : .user
            )
            await refreshInbox()
        } catch {
            errorMessage = "Gửi ảnh lỗi: \(error.localizedDescription)"
        }
    }

    func react(_ emoji: String, to msg: ZolaMessage) async {
        guard let api else { return }
        _ = try? await api.addReaction(emoji, message: msg, type: msg.isGroup ? .group : .user)
    }

    func recall(_ msg: ZolaMessage) async {
        guard let api else { return }
        do {
            _ = try await api.undo(message: msg, threadId: msg.threadId, type: msg.isGroup ? .group : .user)
            if settings.antiRecallEnabled && settings.showMyRecall {
                recalledMsgIds.insert(msg.id)
            } else {
                messagesByThread[msg.threadId]?.removeAll { $0.id == msg.id && $0.cliMsgId == msg.cliMsgId }
            }
        } catch {
            errorMessage = "Thu hồi tin lỗi: \(error.localizedDescription)"
        }
    }

    func deleteForMe(_ msg: ZolaMessage) async {
        guard let api else { return }
        do {
            _ = try await api.deleteMessage(msg, threadId: msg.threadId, type: msg.isGroup ? .group : .user, onlyMe: true)
            messagesByThread[msg.threadId]?.removeAll { $0.id == msg.id && $0.cliMsgId == msg.cliMsgId }
        } catch {
            errorMessage = "Xoá tin lỗi: \(error.localizedDescription)"
        }
    }

    func markSeenIfAllowed(_ messages: [ZolaMessage], isGroup: Bool) async {
        guard !settings.hideSeenStatus, let api, !messages.isEmpty else { return }
        _ = try? await api.sendSeenEvent(messages: messages, type: isGroup ? .group : .user)
    }

    func sendTypingIfAllowed(threadId: Int64, isGroup: Bool) async {
        guard !settings.hideTypingStatus, let api else { return }
        _ = try? await api.sendTypingEvent(threadId: threadId, type: isGroup ? .group : .user)
    }

    // MARK: - Contacts

    func loadContacts() async {
        guard let api else { return }
        isLoadingContacts = true
        defer { isLoadingContacts = false }
        if let list = try? await api.getAllFriends() {
            friends = list
        }
        if let reqs = try? await api.fetchFriendRequests() {
            friendRequests = reqs
        }
    }

    func searchUser(phone: String) async -> ZolaUser? {
        guard let api else { return nil }
        let clean = Self.cleanPhoneInput(phone)
        guard !clean.isEmpty else { return nil }
        if case .found(let user) = try? await api.findUserByPhone(clean) {
            return user
        }
        return nil
    }

    func sendFriendRequest(toUid: Int64, message: String) async -> Bool {
        guard let api else { return false }
        return (try? await api.sendFriendRequest(toUid: toUid, message: message)) != nil
    }

    func acceptFriendRequest(_ req: ZolaFriendRequest) async {
        guard let api else { return }
        if (try? await api.acceptFriendRequest(fromUid: req.uid)) != nil {
            friendRequests.removeAll { $0.id == req.id }
            await loadContacts()
        }
    }

    func rejectFriendRequest(_ req: ZolaFriendRequest) async {
        guard let api else { return }
        if (try? await api.rejectFriendRequest(fromUid: req.uid)) != nil {
            friendRequests.removeAll { $0.id == req.id }
        }
    }

    // MARK: - Timeline (No Video Tab)

    func loadTimeline() async {
        guard let api else { return }
        isLoadingTimeline = true
        timelineError = nil
        defer { isLoadingTimeline = false }
        do {
            if let page = try await api.fetchTimelineFeed(dryRun: false) {
                timelinePosts = page.posts
            }
        } catch {
            timelineError = "Tải Nhật ký lỗi: \(error.localizedDescription)"
        }
    }

    func toggleLike(post: ZolaFeedPost) async {
        guard let api else { return }
        _ = try? await api.reactToFeed(feedId: post.id, like: !post.isLiked, dryRun: false)
        await loadTimeline()
    }

    func postTimelineStatus(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let api else { return }
        _ = try? await api.postTimelineText(trimmed, privacy: .friends, dryRun: false)
        await loadTimeline()
    }

    // MARK: - Logout & Events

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
        recalledMsgIds = []
        friends = []
        friendRequests = []
        timelinePosts = []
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
                    case "message.new":
                        if let msg = event.message {
                            self.appendOrUpdateMessage(msg, isUpdate: false)
                        }
                    case "message.updated":
                        if let msg = event.message {
                            self.appendOrUpdateMessage(msg, isUpdate: true)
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

    private func appendOrUpdateMessage(_ msg: ZolaMessage, isUpdate: Bool) {
        var list = messagesByThread[msg.threadId] ?? []
        if let idx = list.firstIndex(where: { $0.id == msg.id && $0.cliMsgId == msg.cliMsgId }) {
            let old = list[idx]
            let looksRecalled = msg.kind == "recall" || msg.msgType.contains("undo") || (msg.text.isEmpty && !old.text.isEmpty)
            if isUpdate && looksRecalled && settings.antiRecallEnabled {
                if !old.isSelf || settings.showMyRecall {
                    recalledMsgIds.insert(old.id)
                    return
                }
            }
            list[idx] = msg
            messagesByThread[msg.threadId] = list
        } else {
            list.append(msg)
            list.sort { $0.tsMs < $1.tsMs }
            messagesByThread[msg.threadId] = list
        }
    }
}
