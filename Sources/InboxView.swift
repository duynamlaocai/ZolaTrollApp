import SwiftUI
import ZolaKit

struct InboxView: View {
    @ObservedObject var store: ZolaAppStore
    @ObservedObject var webBridge: ZaloWebBridge
    @ObservedObject var settings: ZolaRKSettings

    @State private var searchText = ""
    @State private var showQRScanner = false
    @State private var selectedSegment = 0 // 0 = Ưu tiên, 1 = Khác

    private var filteredWebConversations: [WebConversation] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return webBridge.conversations }
        return webBridge.conversations.filter {
            $0.title.lowercased().contains(q) || $0.lastMessage.lowercased().contains(q)
        }
    }

    private var filteredNativeConversations: [ZolaConversation] {
        let base: [ZolaConversation]
        if selectedSegment == 1 {
            base = store.conversations.filter { $0.isGroup }
        } else {
            base = store.conversations
        }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return base }
        return base.filter {
            $0.title.lowercased().contains(query)
                || ($0.lastMessage?.text.lowercased().contains(query) ?? false)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Phân loại", selection: $selectedSegment) {
                    Text("Ưu tiên").tag(0)
                    Text("Khác").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .onChange(of: selectedSegment) { seg in
                    if webBridge.isLoggedIn {
                        webBridge.switchTab(seg == 1 ? "other" : "priority")
                    }
                }

                List {
                    if webBridge.isLoggedIn {
                        ForEach(filteredWebConversations) { conv in
                            NavigationLink {
                                WebChatDetailView(webBridge: webBridge, conversation: conv, settings: settings)
                            } label: {
                                webRow(conv)
                            }
                        }
                    } else {
                        if let err = store.errorMessage {
                            Text(err).font(.footnote).foregroundStyle(.red)
                        }
                        ForEach(filteredNativeConversations) { conv in
                            NavigationLink {
                                ChatDetailView(store: store, conversation: conv)
                            } label: {
                                nativeRow(conv)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .searchable(text: $searchText, prompt: "Tìm kiếm")
                .refreshable {
                    if webBridge.isLoggedIn {
                        webBridge.switchTab(selectedSegment == 1 ? "other" : "priority")
                    } else {
                        await store.refreshInbox()
                    }
                }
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
                            Task {
                                if webBridge.isLoggedIn {
                                    webBridge.switchTab(selectedSegment == 1 ? "other" : "priority")
                                } else {
                                    await store.refreshInbox()
                                }
                            }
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

    private func webRow(_ conv: WebConversation) -> some View {
        HStack(spacing: 12) {
            if !settings.antiPeekEnabled, let url = URL(string: conv.avatarUrl), !conv.avatarUrl.isEmpty {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFill()
                    } else {
                        Circle().fill(Color.blue.opacity(0.18))
                    }
                }
                .frame(width: 48, height: 48)
                .clipShape(Circle())
            } else {
                Circle()
                    .fill(conv.isGroup ? Color.blue.opacity(0.18) : Color.teal.opacity(0.18))
                    .frame(width: 48, height: 48)
                    .overlay {
                        Text(settings.antiPeekEnabled ? "•" : String(conv.title.prefix(1)).uppercased())
                            .font(.headline)
                            .foregroundStyle(conv.isGroup ? .blue : .teal)
                    }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(settings.antiPeekEnabled ? "Hội thoại ẩn" : conv.title)
                        .font(.headline)
                        .lineLimit(1)
                    Spacer()
                    Text(conv.timeText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text(settings.antiPeekEnabled ? "Nội dung đã ẩn" : conv.lastMessage)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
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

    private func nativeRow(_ conv: ZolaConversation) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(conv.isGroup ? Color.blue.opacity(0.18) : Color.teal.opacity(0.18))
                .frame(width: 48, height: 48)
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
                if !settings.antiPeekEnabled, let last = store.messagesByThread[conv.threadId]?.last ?? conv.lastMessage {
                    Text(last.text.isEmpty ? "[\(last.kind)]" : last.text)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 3)
    }
}

struct WebChatDetailView: View {
    @ObservedObject var webBridge: ZaloWebBridge
    let conversation: WebConversation
    @ObservedObject var settings: ZolaRKSettings

    @State private var draft = ""
    @State private var showWebCallSheet = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(webBridge.activeMessages) { msg in
                            HStack {
                                if msg.isSelf { Spacer(minLength: 44) }
                                VStack(alignment: msg.isSelf ? .trailing : .leading, spacing: 4) {
                                    if !msg.isSelf && !msg.senderName.isEmpty {
                                        Text(msg.senderName)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    VStack(alignment: .leading, spacing: 6) {
                                        ForEach(msg.imageUrls, id: \.self) { raw in
                                            if let url = URL(string: raw) {
                                                AsyncImage(url: url) { phase in
                                                    if case .success(let image) = phase {
                                                        image.resizable().scaledToFit()
                                                            .frame(maxWidth: 220, maxHeight: 220)
                                                            .clipShape(RoundedRectangle(cornerRadius: 10))
                                                    }
                                                }
                                            }
                                        }
                                        if !msg.text.isEmpty {
                                            Text(msg.text)
                                                .font(.system(size: 16 * settings.fontScale))
                                        }
                                        if !msg.timeText.isEmpty {
                                            Text(msg.timeText)
                                                .font(.caption2)
                                                .foregroundStyle(msg.isSelf ? Color.white.opacity(0.75) : .secondary)
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(msg.isSelf ? Color(red: 0, green: 0.41, blue: 1) : Color(.secondarySystemBackground))
                                    .foregroundStyle(msg.isSelf ? .white : .primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                                }
                                if !msg.isSelf { Spacer(minLength: 44) }
                            }
                            .id(msg.id)
                        }
                    }
                    .padding()
                }
                .onAppear {
                    webBridge.selectConversation(conversation)
                }
                .onChange(of: webBridge.activeMessages.count) { _ in
                    if let last = webBridge.activeMessages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }

            Divider()

            HStack(spacing: 8) {
                TextField("Nhắn tin...", text: $draft, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...4)

                Button {
                    let t = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !t.isEmpty else { return }
                    draft = ""
                    webBridge.sendText(t)
                } label: {
                    Image(systemName: "paperplane.fill")
                }
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(10)
        }
        .navigationTitle(conversation.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 12) {
                    Button {
                        ZolaSoundManager.shared.playRingback()
                        webBridge.startCall(isVideo: false)
                        showWebCallSheet = true
                    } label: {
                        Image(systemName: "phone.fill")
                    }
                    Button {
                        ZolaSoundManager.shared.playRingback()
                        webBridge.startCall(isVideo: true)
                        showWebCallSheet = true
                    } label: {
                        Image(systemName: "video.fill")
                    }
                }
            }
        }
        .sheet(isPresented: $showWebCallSheet, onDismiss: {
            ZolaSoundManager.shared.playHangup()
        }) {
            NavigationStack {
                HiddenWebViewContainer(webView: webBridge.webView)
                    .navigationTitle("Cuộc gọi Zalo")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Đóng") { showWebCallSheet = false }
                        }
                    }
            }
        }
    }
}
