import SwiftUI
import ZolaKit

struct InboxView: View {
    @ObservedObject var store: ZolaAppStore
    @ObservedObject var settings: ZolaRKSettings
    @State private var searchText = ""
    @State private var showQRScanner = false

    private var filteredConversations: [ZolaConversation] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return store.conversations }
        return store.conversations.filter {
            $0.title.lowercased().contains(query)
                || ($0.lastMessage?.text.lowercased().contains(query) ?? false)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if let err = store.errorMessage {
                    Text(err)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                ForEach(filteredConversations) { conv in
                    NavigationLink {
                        ChatDetailView(store: store, conversation: conv)
                    } label: {
                        HStack(spacing: 12) {
                            avatarView(for: conv)

                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(settings.antiPeekEnabled ? "Hội thoại ẩn" : (conv.title.isEmpty ? "Thread \(conv.threadId)" : conv.title))
                                        .font(.headline)
                                        .lineLimit(1)
                                    if conv.isGroup {
                                        Text("Nhóm")
                                            .font(.caption2)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Color(red: 0, green: 0.41, blue: 1).opacity(0.12))
                                            .foregroundStyle(Color(red: 0, green: 0.41, blue: 1))
                                            .clipShape(Capsule())
                                    }
                                    Spacer()
                                    if let last = store.messagesByThread[conv.threadId]?.last ?? conv.lastMessage, last.tsMs > 0 {
                                        Text(Self.shortTime(last.tsMs))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                HStack {
                                    if settings.antiPeekEnabled {
                                        Text("Nội dung đã ẩn (Chống nhìn trộm)")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    } else if let last = store.messagesByThread[conv.threadId]?.last ?? conv.lastMessage {
                                        Text(last.text.isEmpty ? "[\(last.kind)]" : last.text)
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if conv.unreadCount > 0 {
                                        Text("\(conv.unreadCount)")
                                            .font(.caption2.bold())
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.red)
                                            .clipShape(Capsule())
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
            .listStyle(.plain)
            .searchable(text: $searchText, prompt: "Tìm hội thoại")
            .refreshable {
                await store.refreshInbox()
            }
            .navigationTitle("Tin nhắn")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 14) {
                        Button {
                            showQRScanner = true
                        } label: {
                            Image(systemName: "qrcode.viewfinder")
                        }
                        Button {
                            Task { await store.refreshInbox() }
                        } label: {
                            if store.isSyncing {
                                ProgressView()
                            } else {
                                Image(systemName: "arrow.clockwise")
                            }
                        }
                    }
                }
            }
            .sheet(isPresented: $showQRScanner) {
                QRScannerView()
            }
        }
    }

    @ViewBuilder
    private func avatarView(for conv: ZolaConversation) -> some View {
        if !settings.antiPeekEnabled, let url = URL(string: conv.avatarUrl), !conv.avatarUrl.isEmpty {
            AsyncImage(url: url) { phase in
                if case .success(let image) = phase {
                    image.resizable().scaledToFill()
                } else {
                    placeholderAvatar(for: conv)
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(Circle())
        } else {
            placeholderAvatar(for: conv)
                .frame(width: 48, height: 48)
        }
    }

    private func placeholderAvatar(for conv: ZolaConversation) -> some View {
        Circle()
            .fill(conv.isGroup ? Color.blue.opacity(0.18) : Color.teal.opacity(0.18))
            .overlay {
                Text(settings.antiPeekEnabled ? "•" : String(conv.title.prefix(1)).uppercased())
                    .font(.headline)
                    .foregroundStyle(conv.isGroup ? .blue : .teal)
            }
    }

    private static func shortTime(_ ms: Int64) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(ms) / 1000)
        let f = DateFormatter()
        f.dateFormat = Calendar.current.isDateInToday(date) ? "HH:mm" : "dd/MM"
        return f.string(from: date)
    }
}
