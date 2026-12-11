import SwiftData
import SwiftUI

/// Tab "Thống kê": tiến độ hoàn thành và các con số tổng / đã xong / còn lại.
///
/// View chỉ HIỂN THỊ. Mọi phép tính nằm trong `TodoStats` (struct thuần, có unit test).
struct StatsView: View {
    /// Không sort, không filter: lấy hết để đếm. Dữ liệu đổi thì View tự vẽ lại.
    @Query private var todos: [TodoItem]

    /// Tính lại mỗi lần `body` chạy, nên luôn khớp với `todos`.
    private var stats: TodoStats { TodoStats(items: todos) }

    var body: some View {
        NavigationStack {
            // ScrollView + VStack: nội dung tự do (không phải dạng List), cuộn được khi chữ to.
            ScrollView {
                VStack(spacing: Spacing.md) {
                    progressCard

                    HStack(spacing: Spacing.md) {
                        StatCard(title: "Tổng", value: stats.total, systemImage: "list.bullet")
                        StatCard(title: "Đã xong", value: stats.done,
                                 systemImage: "checkmark.circle", tint: .successText)
                    }

                    StatCard(title: "Còn lại", value: stats.pending,
                             systemImage: "hourglass", tint: .warningText)
                }
                .padding(Spacing.md)
                // Khi `stats` đổi (ví dụ vừa xoá việc), các thay đổi chạy kèm animation mặc định.
                .animation(.default, value: stats)
            }
            .background(Color.screenBackground)   // màu nền xám nhạt giống app Cài đặt
            .navigationTitle("Thống kê")
        }
    }

    /// Thẻ tiến độ: vòng tròn phần trăm và dòng mô tả.
    /// Tách ra thành property riêng cho `body` gọn và dễ đọc.
    private var progressCard: some View {
        HStack(spacing: Spacing.lg) {
            // ProgressRing (Design System): vòng tiến độ co giãn theo Dynamic Type.
            // Trước đây dùng Gauge, nhưng chữ trong Gauge có cỡ cố định.
            ProgressRing(progress: stats.completionRate)

            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("Tiến độ hoàn thành")
                    .font(.headline)
                progressDescription
                    .font(.subheadline)
                    .foregroundStyle(Color.secondaryText)   // đủ tương phản trên nền thẻ
            }
        }
        .cardStyle()
    }

    /// Dòng mô tả. Dùng if/else thay cho toán tử `? :` để chắc chắn mỗi nhánh là một
    /// `LocalizedStringKey` (được dịch). Khoá trong catalog: "Đã xong %lld/%lld việc".
    @ViewBuilder
    private var progressDescription: some View {
        if stats.total == 0 {
            Text("Chưa có việc nào")
        } else {
            Text("Đã xong \(stats.done)/\(stats.total) việc")
        }
    }
}

#Preview {
    // Preview có dữ liệu mẫu: tạo database tạm, chèn 5 việc, rồi gắn vào View.
    let container = try! ModelContainer(
        for: TodoItem.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    SampleData.insert(into: container.mainContext)
    return StatsView().modelContainer(container)
}
