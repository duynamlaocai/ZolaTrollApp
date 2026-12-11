import SwiftUI
import ZolaKit

struct ChatDetailView: View {
    @ObservedObject var store: ZolaAppStore
    let conversation: ZolaConversation

    @State private var draft = ""
    @State private var isSending = false

    private var messages: [ZolaMessage] {
        store.messagesByThread[conversation.threadId] ?? conversation.messages
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(messages) { msg in
                            MessageBubble(message: msg)
                                .id("\(msg.id)-\(msg.cliMsgId)")
                        }
                    }
                    .padding()
                }
                .onChange(of: messages.count) { _ in
                    if let last = messages.last {
                        withAnimation {
                            proxy.scrollTo("\(last.id)-\(last.cliMsgId)", anchor: .bottom)
                        }
                    }
                }
            }

            Divider()

            HStack(spacing: 8) {
                TextField("Nhắn tin...", text: $draft, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...4)

                Button {
                    let text = draft
                    draft = ""
                    isSending = true
                    Task {
                        await store.sendMessage(
                            text: text,
                            threadId: conversation.threadId,
                            isGroup: conversation.isGroup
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
    }
}

private struct MessageBubble: View {
    let message: ZolaMessage

    var body: some View {
        HStack {
            if message.isSelf { Spacer(minLength: 48) }

            VStack(alignment: message.isSelf ? .trailing : .leading, spacing: 2) {
                if !message.isSelf && message.isGroup && !message.senderName.isEmpty {
                    Text(message.senderName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Text(message.text.isEmpty ? "[\(message.kind)]" : message.text)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(message.isSelf ? Color.blue : Color(.secondarySystemBackground))
                    .foregroundStyle(message.isSelf ? .white : .primary)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }

            if !message.isSelf { Spacer(minLength: 48) }
        }
    }
}
