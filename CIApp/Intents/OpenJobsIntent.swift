import AppIntents

// Biên dịch vào CẢ app lẫn widget extension (xem `sources` của CIAppWidget trong project.yml). Widget không
// phụ thuộc CIFeatures (không có IntentNavigator), nên phần mở màn hình chỉ có trong bản của app:
// target widget đặt cờ WIDGET_EXTENSION (SWIFT_ACTIVE_COMPILATION_CONDITIONS).
#if !WIDGET_EXTENSION
import CIFeatures
import CIShared
#endif

/// "Mở danh sách job": hành động của nút trong Trung tâm điều khiển (Bài 27, `OpenJobsControl`, iOS 18).
///
/// Nút điều khiển (control) nằm trong widget extension, nhưng intent có `openAppWhenRun` thì iOS mở app rồi
/// chạy `perform()` trong TIẾN TRÌNH CỦA APP. Apple yêu cầu intent như vậy có mặt ở cả hai target: widget
/// cần nó để dựng nút, app cần nó để chạy. Xem docs/bai-27-widget-tuong-tac.md.
struct OpenJobsIntent: AppIntent {
    static var title: LocalizedStringResource { "Mở danh sách job" }
    static var description: IntentDescription { IntentDescription("Mở app CI ở tab Job.") }
    /// Chạy xong thì đưa app lên màn hình. iOS 26 khuyên dùng `supportedModes`; app vẫn hỗ trợ iOS 17
    /// nên giữ `openAppWhenRun` (giống OpenLatestFailedJobIntent).
    static var openAppWhenRun: Bool { true }
    /// Không hiện trong app Phím tắt: intent có ở hai target, và "Mở job lỗi gần nhất" đã có sẵn ở đó.
    static var isDiscoverable: Bool { false }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        // Cùng đường với intent của Bài 11: cửa sổ đang dùng (SceneRoot.swift) đăng ký hàm mở link vào
        // IntentNavigator. App vừa được mở lạnh bởi nút này thì link được giữ lại và mở ngay khi cửa sổ đăng ký xong.
        IntentNavigator.open(.tab(.jobs))
        #endif
        return .result()
    }
}
