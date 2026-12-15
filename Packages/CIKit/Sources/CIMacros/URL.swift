import Foundation

/// URL viết sẵn trong code, được kiểm tra **lúc biên dịch** (Bài 31, xem docs/bai-31-swift-macro.md).
///
///     let source = #URL("https://github.com/dyno-nexsoft/ios-todo-app")   // kiểu URL, không phải URL?
///
/// thay cho `URL(string: "…")!`: gõ sai địa chỉ (thiếu `https://`, có khoảng trắng…) thì Xcode báo lỗi
/// đỏ ngay tại dòng đó, thay vì app crash ở dấu `!` lúc chạy. Chỉ nhận chuỗi viết sẵn; địa chỉ có lúc
/// app chạy (người dùng gõ, máy chủ trả về) vẫn dùng `URL(string:)` và xử lý `nil`.
///
/// Đây chỉ là **khai báo**: tên, tham số, kiểu trả về. Phần làm việc (`URLMacro`) nằm ở target macro
/// `CIMacrosPlugin`, chạy trên máy build chứ không nằm trong app. `#externalMacro` nối hai phần lại.
@freestanding(expression)
public macro URL(_ string: String) -> URL = #externalMacro(module: "CIMacrosPlugin", type: "URLMacro")
