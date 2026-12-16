import CIFeatures
import CINetworking
import CIShared
import Observation
import SwiftUI
import UIKit

// LogViewModel nằm ở LogViewModel.swift (không phụ thuộc SwiftUI, test được trên Windows/Linux).

/// Màn hình log: chữ đơn cách (monospaced), tự cuộn xuống cuối khi có dòng mới.
/// Chia sẻ log thành file `.txt` hoặc sao chép cả log (Bài 17).
/// Job đang chạy thì log cập nhật trực tiếp; ô tìm kiếm chỉ hiện các dòng có chữ cần tìm (Bài 26).
struct LogView: View {
    @State private var model: LogViewModel
    /// Bật thì tự cuộn theo dòng mới nhất (giống `tail -f`).
    @State private var followsTail = true
    /// Vừa bấm "Sao chép log": nút đổi thành "Đã sao chép" trong chốc lát.
    @State private var copied = false
    private let jobID: String
    private let runNumber: Int?

    /// - Parameters:
    ///   - runNumber: số lần chạy ("#107"), để đặt tên file log khi chia sẻ.
    ///   - cache: bộ nhớ offline của máy chủ đang kết nối (Bài 15), `nil` = không lưu.
    ///   - liveLogs: log trực tiếp dùng chung của máy chủ (Bài 26), `nil` = tạo riêng (Preview).
    init(
        api: any CIAPI,
        jobID: String,
        runNumber: Int? = nil,
        isFinished: Bool,
        cache: OfflineCache? = nil,
        liveLogs: LiveLogHub? = nil
    ) {
        self.jobID = jobID
        self.runNumber = runNumber
        _model = State(initialValue: LogViewModel(api: api, jobID: jobID, isFinished: isFinished, cache: cache,
                                                  liveLogs: liveLogs))
    }

    /// Log đang hiện, đóng gói thành file để chia sẻ (tên file, nội dung: xem LogExport.swift).
    private var export: LogExport {
        LogExport(jobID: jobID, runNumber: runNumber, text: model.buffer.text)
    }

    /// Mỗi dòng log kèm số thứ tự, để `ForEach` và `scrollTo` nhận diện.
    /// Đang tìm kiếm thì chỉ còn các dòng khớp, vẫn giữ số thứ tự gốc.
    private var lines: [(offset: Int, element: String)] {
        let all = model.buffer.displayLines
        guard let matches = model.matchingLines else { return Array(all.enumerated()) }
        // Số thứ tự tính trên log lúc tìm; log có thể vừa đổi, nên bỏ số nằm ngoài log hiện tại
        return matches.filter { $0 < all.count }.map { (offset: $0, element: all[$0]) }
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
                // Log là chữ của terminal (lệnh, đường dẫn, mã lỗi), luôn đọc từ trái sang phải:
                // giữ nguyên chiều kể cả khi giao diện lật sang phải-sang-trái (Bài 28, docs/bai-28-ban-dia-hoa.md).
                .environment(\.layoutDirection, .leftToRight)
                .padding(Spacing.md)
                .accessibilityIdentifier(AccessibilityID.logText)

                // Chưa có dòng nào thì màn trống ở giữa đã nói "đang chờ": không thêm vòng xoay thứ hai
                if !model.isFinished, !model.buffer.displayLines.isEmpty {
                    ProgressView()
                        .padding(.bottom, Spacing.lg)
                        .accessibilityLabel(Text("Job đang chạy, log tự cập nhật"))
                }
            }
            // `updateCount` chứ không phải số dòng: chạm giới hạn 20.000 dòng thì số dòng đứng yên
            .onChange(of: model.updateCount) {
                guard followsTail, let last = lines.last else { return }
                withAnimation { proxy.scrollTo(last.offset, anchor: .bottom) }
            }
        }
        .overlay {
            if !model.hasLoaded, model.errorMessage == nil {
                ProgressView("Đang tải log…")
            } else if model.hasLoaded, model.buffer.displayLines.isEmpty {
                // Hai trường hợp khác nhau, không gộp làm một (Bài 33): job còn chạy thì log SẼ có, nói
                // "đang chờ" kèm vòng xoay; job đã xong mà không in gì mới thật sự là "Log trống".
                if model.isFinished {
                    ContentUnavailableView("Log trống", systemImage: "doc.plaintext",
                                           description: Text("Job chưa in ra dòng nào."))
                } else {
                    ContentUnavailableView {
                        Label {
                            Text("Đang chờ log")
                        } icon: {
                            ProgressView()
                        }
                    } description: {
                        Text("Job chưa in ra dòng nào. Log sẽ hiện ở đây ngay khi có.")
                    }
                }
            } else if model.matchingLines?.isEmpty == true {
                // Màn "Không có kết quả cho “…”" chuẩn của iOS 17, chữ đã được Apple dịch sẵn
                ContentUnavailableView.search(text: model.searchText.trimmingCharacters(in: .whitespaces))
            }
        }
        .navigationTitle("Log")
        // Tìm trong log (Bài 26). Ô tìm kiếm luôn hiện dưới tiêu đề, như danh sách job (Bài 17).
        // ViewModel chờ người dùng ngừng gõ 300 ms rồi mới tìm, tìm trên luồng nền (`LogSearch`).
        .searchable(text: $model.searchText,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: Text("Tìm trong log"))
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

                copyButton

                // ShareLink: bảng chia sẻ của iOS (AirDrop, Lưu vào Tệp, gửi tin nhắn…).
                // Chia sẻ một FILE "log-job-107.txt" (LogExport là `Transferable`), không phải một đoạn
                // chữ dài: bên nhận lưu thành file được, và tin nhắn không bị cắt.
                // `preview`: bắt buộc với kiểu Transferable tự viết (chỉ URL và String mới không cần).
                ShareLink(item: export,
                          preview: SharePreview(export.fileName, image: Image(systemName: "doc.text"))) {
                    Label("Chia sẻ log", systemImage: "square.and.arrow.up")
                }
                .disabled(model.buffer.displayLines.isEmpty)
                .accessibilityIdentifier(AccessibilityID.shareLogButton)
            }
        }
        .task { await model.follow() }
        // Đổi `copied` thành true thì chờ 2 giây rồi trả nút về như cũ. `.task(id:)` tự huỷ lần chờ
        // cũ khi bấm lại, và khi rời màn hình.
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }

    /// Sao chép cả log vào bộ nhớ tạm (dán vào Ghi chú, Slack…). Nhanh hơn mở bảng chia sẻ.
    private var copyButton: some View {
        Button {
            UIPasteboard.general.string = export.content
            copied = true
        } label: {
            // MỘT Label, chỉ đổi chữ và icon (xem chú thích ở nút "Thao tác" trong JobDetailView).
            // Ghi rõ kiểu `LocalizedStringKey` để chữ được dịch như `Label("…")` bình thường.
            let title: LocalizedStringKey = copied ? "Đã sao chép" : "Sao chép log"
            Label(title, systemImage: copied ? "checkmark" : "doc.on.doc")
        }
        .disabled(model.buffer.displayLines.isEmpty)
        .accessibilityIdentifier(AccessibilityID.copyLogButton)
    }
}

#Preview {
    NavigationStack {
        LogView(api: DemoCIServer.shared, jobID: "j-demo-107", runNumber: 107, isFinished: true)
    }
}
