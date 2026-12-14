import Observation
import SwiftUI

/// ViewModel của log: đọc log theo từng đoạn byte, đọc tiếp khi job còn chạy.
@MainActor
@Observable
final class LogViewModel {
    private(set) var buffer = LogBuffer()
    private(set) var errorMessage: String?
    private(set) var isFinished: Bool
    private(set) var hasLoaded = false

    private let api: any CIAPI
    private let jobID: String
    private var offset = 0

    init(api: any CIAPI, jobID: String, isFinished: Bool) {
        self.api = api
        self.jobID = jobID
        self.isFinished = isFinished
    }

    /// Đọc phần log mới (từ `offset`), lặp lại định kỳ (`AppConfig.Refresh.log`) cho tới khi job xong.
    ///
    /// Đây là kiểu "polling": hỏi máy chủ định kỳ. API này không có WebSocket/streaming,
    /// nên polling là cách đơn giản và đủ dùng.
    func follow() async {
        while !Task.isCancelled {
            await fetchNewPart()
            if isFinished { return }
            try? await Task.sleep(for: AppConfig.Refresh.log)
        }
    }

    private func fetchNewPart() async {
        do {
            let chunk = try await api.log(id: jobID, offset: offset)
            buffer.append(chunk.data)
            offset = chunk.nextOffset
            hasLoaded = true
            errorMessage = nil

            // Không có gì mới: hỏi xem job đã xong chưa. Xong rồi thì đọc lần cuối rồi dừng.
            if chunk.data.isEmpty, !isFinished {
                let job = try await api.job(id: jobID)
                if job.state.isFinished {
                    let last = try await api.log(id: jobID, offset: offset)
                    buffer.append(last.data)
                    offset = last.nextOffset
                    isFinished = true
                }
            }
        } catch {
            errorMessage = describe(error)
        }
    }
}

/// Màn hình log: chữ đơn cách (monospaced), tự cuộn xuống cuối khi có dòng mới.
struct LogView: View {
    @State private var model: LogViewModel
    /// Bật thì tự cuộn theo dòng mới nhất (giống `tail -f`).
    @State private var followsTail = true

    init(api: any CIAPI, jobID: String, isFinished: Bool) {
        _model = State(initialValue: LogViewModel(api: api, jobID: jobID, isFinished: isFinished))
    }

    /// Mỗi dòng log kèm số thứ tự, để `ForEach` và `scrollTo` nhận diện.
    private var lines: [(offset: Int, element: String)] {
        Array(model.buffer.displayLines.enumerated())
    }

    var body: some View {
        // ScrollViewReader cho phép cuộn bằng code tới một View có `.id(...)`.
        ScrollViewReader { proxy in
            ScrollView {
                if let message = model.errorMessage {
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
