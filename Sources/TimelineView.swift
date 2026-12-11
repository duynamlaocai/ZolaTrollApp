import SwiftUI
import ZolaKit

struct TimelineView: View {
    @ObservedObject var store: ZolaAppStore
    @State private var newStatusText = ""
    @State private var showComposer = false

    var body: some View {
        NavigationStack {
            List {
                if let err = store.timelineError {
                    Text(err)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                if store.isLoadingTimeline && store.timelinePosts.isEmpty {
                    ProgressView("Đang tải Nhật ký...")
                } else if store.timelinePosts.isEmpty {
                    Text("Chưa có bài viết Nhật ký. Kéo xuống để tải lại.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.timelinePosts) { post in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(post.authorName.isEmpty ? "UID \(post.authorUid)" : post.authorName)
                                    .font(.headline)
                                Spacer()
                                Text(Self.formatTime(post.createdAtMs))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            if !post.caption.isEmpty {
                                Text(post.caption)
                                    .font(.body)
                                    .textSelection(.enabled)
                            }

                            if !post.photos.isEmpty {
                                Text("[\(post.photos.count) ảnh đính kèm]")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            HStack(spacing: 16) {
                                Button {
                                    Task { await store.toggleLike(post: post) }
                                } label: {
                                    Label("\(post.likeCount)", systemImage: post.isLiked ? "heart.fill" : "heart")
                                        .foregroundStyle(post.isLiked ? .red : .secondary)
                                }
                                .buttonStyle(.plain)

                                Label("\(post.commentCount)", systemImage: "bubble.right")
                                    .foregroundStyle(.secondary)
                            }
                            .font(.subheadline)
                            .padding(.top, 2)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .refreshable {
                await store.loadTimeline()
            }
            .navigationTitle("Nhật ký")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showComposer = true
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                }
            }
            .task {
                if store.timelinePosts.isEmpty {
                    await store.loadTimeline()
                }
            }
            .sheet(isPresented: $showComposer) {
                NavigationStack {
                    VStack(spacing: 16) {
                        TextEditor(text: $newStatusText)
                            .frame(minHeight: 160)
                            .padding(8)
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12))

                        Button("Đăng lên Nhật ký") {
                            let content = newStatusText
                            newStatusText = ""
                            showComposer = false
                            Task { await store.postTimelineStatus(content) }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(newStatusText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Spacer()
                    }
                    .padding()
                    .navigationTitle("Đăng Nhật ký")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Huỷ") { showComposer = false }
                        }
                    }
                }
            }
        }
    }

    private static func formatTime(_ ms: Int64) -> String {
        guard ms > 0 else { return "" }
        let date = Date(timeIntervalSince1970: TimeInterval(ms) / 1000)
        let f = DateFormatter()
        f.dateFormat = "dd/MM HH:mm"
        return f.string(from: date)
    }
}
