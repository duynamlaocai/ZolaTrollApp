import SwiftUI
import ZolaKit

struct ContactsView: View {
    @ObservedObject var store: ZolaAppStore

    @State private var searchText = ""
    @State private var phoneSearch = ""
    @State private var foundUser: ZolaUser?
    @State private var searchStatus: String?
    @State private var showAddFriendSheet = false

    private var filteredFriends: [ZolaUser] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return store.friends }
        return store.friends.filter {
            $0.displayName.lowercased().contains(q)
                || $0.zaloName.lowercased().contains(q)
                || $0.phone.contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if !store.friendRequests.isEmpty {
                    Section("Lời mời kết bạn (\(store.friendRequests.count))") {
                        ForEach(store.friendRequests) { req in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(req.displayName.isEmpty ? "UID \(req.uid)" : req.displayName)
                                    .font(.headline)
                                if !req.message.isEmpty {
                                    Text(req.message)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                HStack(spacing: 10) {
                                    Button("Chấp nhận") {
                                        Task { await store.acceptFriendRequest(req) }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)

                                    Button("Từ chối", role: .destructive) {
                                        Task { await store.rejectFriendRequest(req) }
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                Section("Bạn bè (\(filteredFriends.count))") {
                    if store.isLoadingContacts && filteredFriends.isEmpty {
                        ProgressView("Đang tải danh bạ...")
                    } else if filteredFriends.isEmpty {
                        Text("Chưa có dữ liệu bạn bè. Kéo xuống để tải lại.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(filteredFriends) { user in
                            NavigationLink {
                                ChatDetailView(
                                    store: store,
                                    conversation: ZolaConversation(
                                        threadId: user.uid,
                                        isGroup: false,
                                        title: user.displayName.isEmpty ? user.zaloName : user.displayName,
                                        avatarUrl: user.avatarUrl
                                    )
                                )
                            } label: {
                                HStack(spacing: 12) {
                                    Circle()
                                        .fill(Color.blue.opacity(0.16))
                                        .frame(width: 40, height: 40)
                                        .overlay {
                                            Text(String((user.displayName.isEmpty ? "Z" : user.displayName).prefix(1)).uppercased())
                                                .font(.headline)
                                                .foregroundStyle(.blue)
                                        }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(user.displayName.isEmpty ? user.zaloName : user.displayName)
                                            .font(.body.weight(.medium))
                                        if !user.statusText.isEmpty {
                                            Text(user.statusText)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Tìm bạn bè")
            .refreshable {
                await store.loadContacts()
            }
            .navigationTitle("Danh bạ")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        foundUser = nil
                        searchStatus = nil
                        phoneSearch = ""
                        showAddFriendSheet = true
                    } label: {
                        Image(systemName: "person.badge.plus")
                    }
                }
            }
            .task {
                if store.friends.isEmpty {
                    await store.loadContacts()
                }
            }
            .sheet(isPresented: $showAddFriendSheet) {
                NavigationStack {
                    Form {
                        Section("Tìm qua số điện thoại") {
                            TextField("Nhập SĐT (vd: 0901234567)", text: $phoneSearch)
                                .keyboardType(.phonePad)
                            Button("Tìm kiếm") {
                                Task {
                                    searchStatus = "Đang tìm..."
                                    foundUser = await store.searchUser(phone: phoneSearch)
                                    searchStatus = foundUser == nil ? "Không tìm thấy tài khoản Zalo." : nil
                                }
                            }
                        }

                        if let user = foundUser {
                            Section("Kết quả") {
                                Text(user.displayName.isEmpty ? "UID \(user.uid)" : user.displayName)
                                    .font(.headline)
                                Button("Gửi lời mời kết bạn") {
                                    Task {
                                        let ok = await store.sendFriendRequest(toUid: user.uid, message: "Xin chào, kết bạn với mình nhé!")
                                        searchStatus = ok ? "Đã gửi lời mời kết bạn." : "Không gửi được lời mời."
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }

                        if let searchStatus {
                            Section {
                                Text(searchStatus)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .navigationTitle("Thêm bạn")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Đóng") { showAddFriendSheet = false }
                        }
                    }
                }
            }
        }
    }
}
