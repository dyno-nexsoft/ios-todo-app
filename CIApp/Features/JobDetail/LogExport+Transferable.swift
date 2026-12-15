import CIFeatures
import CoreTransferable
import UniformTypeIdentifiers

// Tách khỏi LogExport.swift (module CIFeatures): CoreTransferable chỉ có trên nền tảng Apple, nên phần
// này nằm trong target app. Thêm conformance cho kiểu của module khác ngay trong app là bình thường, với
// hai điều kiện:
// - `public`: LogExport là kiểu public, nên thuộc tính đáp ứng yêu cầu của protocol cũng phải public.
// - `@retroactive`: kiểu (CIFeatures) lẫn protocol (CoreTransferable) đều của module khác. Swift 6 cảnh báo
//   trường hợp này; ghi rõ để nói "biết rồi, cố ý" (CIFeatures không thể tự thêm Transferable vì phải chạy
//   được trên Windows).

/// `Transferable`: cách một giá trị được chuyển sang app khác (chia sẻ, kéo thả, sao chép).
///
/// `ShareLink(item: export, ...)` hỏi `transferRepresentation` để biết gửi gì: ở đây là
/// byte của file văn bản UTF-8, kèm tên file gợi ý. Bên nhận (Lưu vào Tệp, Mail, AirDrop)
/// thấy một file "log-job-107.txt".
extension LogExport: @retroactive Transferable {
    public static var transferRepresentation: some TransferRepresentation {
        // DataRepresentation: đưa cả nội dung dạng `Data`. Log trong app đã giới hạn số dòng
        // (`LogBuffer.maxLines`) nên vừa bộ nhớ. File rất lớn thì dùng FileRepresentation (ghi ra
        // file tạm rồi đưa URL), xem docs/bai-17-tim-kiem-va-chia-se.md.
        DataRepresentation(exportedContentType: .utf8PlainText) { export in
            export.data
        }
        // Dạng closure (iOS 17+): mỗi log một tên file riêng, theo số job.
        .suggestedFileName { export in
            export.fileName
        }
    }
}
