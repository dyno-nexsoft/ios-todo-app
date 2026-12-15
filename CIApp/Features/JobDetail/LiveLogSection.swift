import CIFeatures
import CINetworking
import CIShared
import SwiftUI

/// Mục "Log trực tiếp" của màn chi tiết job đang chạy (Bài 26): vài trăm dòng log cuối, cập nhật
/// theo thời gian thực, tự cuộn xuống dòng mới nhất, có nút tạm dừng cuộn để đọc lại dòng cũ.
///
/// Log đến từ `LiveLogHub` (một `AsyncStream`, xem docs/bai-26-swift-concurrency.md). `.task(id:)` gắn việc
/// nghe log vào vòng đời của View: rời màn hình, job xong (mục này bị ẩn), hay đổi sang job khác thì
/// SwiftUI huỷ Task, vòng `for await` dừng, stream kết thúc và hub thôi hỏi máy chủ nếu không còn ai nghe.
struct LiveLogSection: View {
    /// Chỉ giữ chừng này dòng cuối: mục nhỏ, xem đầy đủ thì mở màn Log.
    static let maxLines = 200

    @State private var model: LogViewModel
    /// Bật thì không tự cuộn nữa (log vẫn cập nhật), để đọc dòng cũ mà không bị kéo xuống.
    @State private var isPaused = false
    /// Chiều cao khung log, to lên theo cỡ chữ (Dynamic Type).
    @ScaledMetric(relativeTo: .caption) private var height: CGFloat = 180
    private let jobID: String

    /// - Parameter liveLogs: hub dùng chung của máy chủ đang kết nối (`ServerStore.liveLogs`).
    ///   `nil` (Xcode Preview) thì mục tự tạo hub riêng.
    init(api: any CIAPI, jobID: String, liveLogs: LiveLogHub?) {
        self.jobID = jobID
        _model = State(initialValue: LogViewModel(api: api, jobID: jobID, isFinished: false,
                                                  liveLogs: liveLogs, maxLines: Self.maxLines))
    }

    /// Mỗi dòng kèm số thứ tự, để `ForEach` và `scrollTo` nhận diện.
    private var lines: [(offset: Int, element: String)] {
        Array(model.buffer.displayLines.enumerated())
    }

    var body: some View {
        Section {
            // ScrollViewReader: cuộn bằng code tới một dòng có `.id(...)`.
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(lines, id: \.offset) { line in
                            Text(verbatim: line.element.isEmpty ? " " : line.element)
                                .font(.caption.monospaced())
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(line.offset)
                        }
                    }
                    // Log luôn trái sang phải, kể cả giao diện RTL (xem LogView)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityIdentifier(AccessibilityID.liveLogText)
                }
                .frame(height: height)
                .overlay {
                    if !model.hasLoaded, model.errorMessage == nil {
                        ProgressView()
                    }
                }
                // Có chữ mới, hoặc vừa bỏ tạm dừng: cuộn xuống dòng cuối
                .onChange(of: model.updateCount) { scrollToEnd(proxy) }
                .onChange(of: isPaused) { scrollToEnd(proxy) }
            }
            // Gắn vào MỘT dòng của mục (không gắn vào Section: List áp modifier của Section cho từng
            // dòng, sẽ có hai vòng nghe). `id: jobID`: đổi job thì huỷ Task cũ, chạy Task mới.
            .task(id: jobID) { await model.follow() }

            if let message = model.errorMessage {
                ErrorRow(message: message)
            }

            pauseButton
        } header: {
            SectionHeader("Log trực tiếp")
        }
    }

    private var pauseButton: some View {
        Button {
            isPaused.toggle()
        } label: {
            // Ghi rõ kiểu `LocalizedStringKey` để chữ được dịch như `Label("…")` bình thường.
            let title: LocalizedStringKey = isPaused ? "Tiếp tục cuộn" : "Tạm dừng cuộn"
            Label(title, systemImage: isPaused ? "arrow.down.to.line" : "pause.circle")
        }
        .accessibilityIdentifier(AccessibilityID.liveLogPauseButton)
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy) {
        guard !isPaused, let last = lines.last else { return }
        proxy.scrollTo(last.offset, anchor: .bottom)
    }
}

#Preview {
    NavigationStack {
        List {
            LiveLogSection(api: DemoCIServer.shared, jobID: "j-demo-108", liveLogs: nil)
        }
    }
}
