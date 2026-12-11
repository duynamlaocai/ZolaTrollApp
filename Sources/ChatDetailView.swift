import PhotosUI
import SwiftUI
import UIKit
import ZolaKit

struct ChatDetailView: View {
    @ObservedObject var store: ZolaAppStore
    let conversation: ZolaConversation

    @State private var draft = ""
    @State private var isSending = false
    @State private var replyingTo: ZolaMessage?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var copiedToast = false

    private var messages: [ZolaMessage] {
        store.messagesByThread[conversation.threadId] ?? conversation.messages
    }

    var body: some View {
        VStack(spacing: 0) {
            if copiedToast {
                Text("Đã sao chép tin nhắn")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.75))
                    .clipShape(Capsule())
                    .padding(.top, 6)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        if conversation.isGroup && !messages.isEmpty {
                            Button("Tải tin nhắn cũ hơn") {
                                Task { await store.loadOlderGroupMessages(gid: conversation.threadId) }
                            }
                            .font(.caption)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                        }

                        ForEach(messages) { msg in
                            MessageBubble(
                                message: msg,
                                isRecalledKept: store.recalledMsgIds.contains(msg.id),
                                showSeconds: store.settings.showSeconds,
                                fontScale: store.settings.fontScale
                            )
                            .id("\(msg.id)-\(msg.cliMsgId)")
                            .contextMenu {
                                Button {
                                    UIPasteboard.general.string = msg.text
                                    copiedToast = true
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                        copiedToast = false
                                    }
                                } label: {
                                    Label("Sao chép", systemImage: "doc.on.doc")
                                }

                                if !conversation.isGroup && msg.quote != nil {
                                    Button {
                                        replyingTo = msg
                                    } label: {
                                        Label("Trả lời", systemImage: "arrowshape.turn.up.left")
                                    }
                                }

                                Menu("Thả cảm xúc") {
                                    ForEach(["❤️", "👍", "😆", "😮", "😢", "😡"], id: \.self) { emoji in
                                        Button(emoji) {
                                            Task { await store.react(emoji, to: msg) }
                                        }
                                    }
                                }

                                if msg.isSelf {
                                    Button(role: .destructive) {
                                        Task { await store.recall(msg) }
                                    } label: {
                                        Label("Thu hồi", systemImage: "arrow.uturn.backward")
                                    }
                                }

                                Button(role: .destructive) {
                                    Task { await store.deleteForMe(msg) }
                                } label: {
                                    Label("Xoá phía tôi", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .padding()
                }
                .onAppear {
                    store.preloadCachedMessages(for: conversation.threadId)
                    if let last = messages.last {
                        proxy.scrollTo("\(last.id)-\(last.cliMsgId)", anchor: .bottom)
                        Task { await store.markSeenIfAllowed([last], isGroup: conversation.isGroup) }
                    }
                }
                .onChange(of: messages.count) { _ in
                    if let last = messages.last {
                        withAnimation {
                            proxy.scrollTo("\(last.id)-\(last.cliMsgId)", anchor: .bottom)
                        }
                    }
                }
            }

            if let replyingTo {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Đang trả lời \(replyingTo.senderName)")
                            .font(.caption.bold())
                        Text(replyingTo.text)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button {
                        self.replyingTo = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color(.secondarySystemBackground))
            }

            Divider()

            HStack(spacing: 8) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Image(systemName: "photo")
                        .font(.title3)
                }

                TextField("Nhắn tin...", text: $draft, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...4)
                    .onChange(of: draft) { newVal in
                        if !newVal.isEmpty {
                            Task { await store.sendTypingIfAllowed(threadId: conversation.threadId, isGroup: conversation.isGroup) }
                        }
                    }

                Button {
                    let text = draft
                    let quote = replyingTo
                    draft = ""
                    replyingTo = nil
                    isSending = true
                    Task {
                        await store.sendMessage(
                            text: text,
                            threadId: conversation.threadId,
                            isGroup: conversation.isGroup,
                            replyTo: quote
                        )
                        isSending = false
                    }
                } label: {
                    if isSending {
                        ProgressView()
                    } else {
                        Image(systemName: "paperplane.fill")
                    }
                }
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSending)
            }
            .padding(10)
        }
        .navigationTitle(conversation.title.isEmpty ? "Thread \(conversation.threadId)" : conversation.title)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: selectedPhotoItem) { item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    await store.sendPhoto(imageData: data, threadId: conversation.threadId, isGroup: conversation.isGroup)
                }
                selectedPhotoItem = nil
            }
        }
    }
}

private struct MessageBubble: View {
    let message: ZolaMessage
    let isRecalledKept: Bool
    let showSeconds: Bool
    let fontScale: Double

    var body: some View {
        HStack {
            if message.isSelf { Spacer(minLength: 48) }

            VStack(alignment: message.isSelf ? .trailing : .leading, spacing: 3) {
                if !message.isSelf && message.isGroup && !message.senderName.isEmpty {
                    Text(message.senderName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 4) {
                    if isRecalledKept {
                        Text("Đã thu hồi (Anti-Recall)")
                            .font(.caption2.bold())
                            .foregroundStyle(message.isSelf ? Color.white.opacity(0.85) : .orange)
                    }

                    Text(message.text.isEmpty ? "[\(message.kind)]" : message.text)
                        .font(.system(size: 16 * fontScale))

                    Text(Self.formatTime(message.tsMs, showSeconds: showSeconds))
                        .font(.caption2)
                        .foregroundStyle(message.isSelf ? Color.white.opacity(0.75) : .secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(message.isSelf ? Color(red: 0, green: 0.41, blue: 1) : Color(.secondarySystemBackground))
                .foregroundStyle(message.isSelf ? .white : .primary)
                .clipShape(RoundedRectangle(cornerRadius: 14))

                if !message.reactions.isEmpty {
                    Text(message.reactions.joined(separator: " "))
                        .font(.caption)
                }
            }

            if !message.isSelf { Spacer(minLength: 48) }
        }
    }

    private static func formatTime(_ ms: Int64, showSeconds: Bool) -> String {
        guard ms > 0 else { return "" }
        let date = Date(timeIntervalSince1970: TimeInterval(ms) / 1000)
        let f = DateFormatter()
        f.dateFormat = showSeconds ? "HH:mm:ss" : "HH:mm"
        return f.string(from: date)
    }
}
