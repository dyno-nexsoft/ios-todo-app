import Observation
import SwiftUI

// LogViewModel nằm ở LogViewModel.swift (không phụ thuộc SwiftUI, test được trên Windows/Linux).

/// Màn hình log: chữ đơn cách (monospaced), tự cuộn xuống cuối khi có dòng mới.
struct LogView: View {
    @State private var model: LogViewModel
    /// Bật thì tự cuộn theo dòng mới nhất (giống `tail -f`).
    @State private var followsTail = true

    /// - Parameter cache: bộ nhớ offline của máy chủ đang kết nối (Bài 15), `nil` = không lưu.
    init(api: any CIAPI, jobID: String, isFinished: Bool, cache: OfflineCache? = nil) {
        _model = State(initialValue: LogViewModel(api: api, jobID: jobID, isFinished: isFinished, cache: cache))
    }

    /// Mỗi dòng log kèm số thứ tự, để `ForEach` và `scrollTo` nhận diện.
    private var lines: [(offset: Int, element: String)] {
        Array(model.buffer.displayLines.enumerated())
    }

    var body: some View {
        // ScrollViewReader cho phép cuộn bằng code tới một View có `.id(...)`.
        ScrollViewReader { proxy in
            ScrollView {
                if let savedAt = model.cachedAt, let message = model.errorMessage {
                    // Không đọc được log mới nhưng có log đã lưu từ lần xem trước (Bài 15)
                    OfflineBanner(savedAt: savedAt, message: message)
                        .padding()
                } else if let message = model.errorMessage {
                    ErrorRow(message: message)
                        .padding()
                }

                // LazyVStack: chỉ tạo View cho các dòng đang hiện trên màn hình,
                // log 10.000 dòng vẫn mượt.
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(lines, id: \.offset) { line in
                        Text(verbatim: line.element.isEmpty ? " " : line.element)
                            .font(.caption.monospaced())
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(line.offset)
                    }
                }
                // Không bật .textSelection cho từng dòng: mỗi dòng sẽ thành phần tử tương tác
                // cao 16pt, audit báo "Hit area is too small". Sao chép cả log bằng nút Chia sẻ.
                .padding(Spacing.md)
                .accessibilityIdentifier(AccessibilityID.logText)

                if !model.isFinished {
                    ProgressView()
                        .padding(.bottom, Spacing.lg)
                        .accessibilityLabel(Text("Job đang chạy, log tự cập nhật"))
                }
            }
            .onChange(of: model.buffer.displayLines.count) { _, count in
                guard followsTail, count > 0 else { return }
                withAnimation { proxy.scrollTo(count - 1, anchor: .bottom) }
            }
        }
        .overlay {
            if !model.hasLoaded, model.errorMessage == nil {
                ProgressView("Đang tải log…")
            } else if model.hasLoaded, model.buffer.displayLines.isEmpty {
                ContentUnavailableView("Log trống", systemImage: "doc.plaintext",
                                       description: Text("Job chưa in ra dòng nào."))
            }
        }
        .navigationTitle("Log")
        .hidesTabBarDuringAudit()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                // Toggle dạng nút: bật/tắt tự cuộn
                Toggle(isOn: $followsTail) {
                    Label("Tự cuộn xuống cuối", systemImage: "arrow.down.to.line")
                }
                .toggleStyle(.button)
                .accessibilityIdentifier(AccessibilityID.followTailToggle)

                // ShareLink: bảng chia sẻ của iOS (AirDrop, Lưu vào Tệp, gửi tin nhắn…)
                ShareLink(item: model.buffer.text) {
                    Label("Chia sẻ log", systemImage: "square.and.arrow.up")
                }
                .disabled(model.buffer.displayLines.isEmpty)
            }
        }
        .task { await model.follow() }
    }
}

#Preview {
    NavigationStack {
        LogView(api: DemoCIServer.shared, jobID: "j-demo-107", isFinished: true)
    }
}
