import SwiftData
import SwiftUI

struct StatsView: View {
    @Query private var todos: [TodoItem]

    private var stats: TodoStats { TodoStats(items: todos) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.md) {
                    progressCard

                    HStack(spacing: Spacing.md) {
                        StatCard(title: "Tổng", value: stats.total, systemImage: "list.bullet")
                        StatCard(title: "Đã xong", value: stats.done,
                                 systemImage: "checkmark.circle", tint: .success)
                    }

                    StatCard(title: "Còn lại", value: stats.pending,
                             systemImage: "hourglass", tint: .warning)
                }
                .padding(Spacing.md)
                .animation(.default, value: stats)
            }
            .background(Color.screenBackground)
            .navigationTitle("Thống kê")
        }
    }

    private var progressCard: some View {
        HStack(spacing: Spacing.lg) {
            Gauge(value: stats.completionRate) {
                Text("Tiến độ")
            } currentValueLabel: {
                Text(stats.completionRate, format: .percent.precision(.fractionLength(0)))
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(.brand)
            .scaleEffect(1.3)
            .frame(width: 70, height: 70)

            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("Tiến độ hoàn thành")
                    .font(.headline)
                Text(stats.total == 0 ? "Chưa có việc nào" : "Đã xong \(stats.done)/\(stats.total) việc")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .cardStyle()
    }
}

#Preview {
    let container = try! ModelContainer(
        for: TodoItem.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    SampleData.insert(into: container.mainContext)
    return StatsView().modelContainer(container)
}
