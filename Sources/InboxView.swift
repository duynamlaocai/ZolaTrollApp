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
                            Circle()
                                .fill(conv.isGroup ? Color.blue.opacity(0.18) : Color.teal.opacity(0.18))
                                .frame(width: 44, height: 44)
                                .overlay {
                                    Text(settings.antiPeekEnabled ? "•" : String(conv.title.prefix(1)).uppercased())
                                        .font(.headline)
                                        .foregroundStyle(conv.isGroup ? .blue : .teal)
                                }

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
                                            .background(Color.blue.opacity(0.12))
                                            .clipShape(Capsule())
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
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Tìm hội thoại")
            .refreshable {
                await store.refreshInbox()
            }
            .navigationTitle("Tin nhắn")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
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
}
