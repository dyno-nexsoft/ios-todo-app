import CIFeatures
import CINetworking
import CIShared
import Observation
import SwiftUI
import UIKit

// LogViewModel nằm ở LogViewModel.swift (không phụ thuộc SwiftUI, test được trên Windows/Linux).

/// Màn hình log: chữ đơn cách (monospaced), tự cuộn xuống cuối khi có dòng mới.
/// Chia sẻ log thành file `.txt` hoặc sao chép cả log (Bài 17).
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
    init(api: any CIAPI, jobID: String, runNumber: Int? = nil, isFinished: Bool, cache: OfflineCache? = nil) {
        self.jobID = jobID
        self.runNumber = runNumber
        _model = State(initialValue: LogViewModel(api: api, jobID: jobID, isFinished: isFinished, cache: cache))
    }

    /// Log đang hiện, đóng gói thành file để chia sẻ (tên file, nội dung: xem LogExport.swift).
    private var export: LogExport {
        LogExport(jobID: jobID, runNumber: runNumber, text: model.buffer.text)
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
