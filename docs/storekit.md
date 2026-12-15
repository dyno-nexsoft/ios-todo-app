# Mua trong app với StoreKit 2: "Ủng hộ tác giả" (Bài 13)

[← README](../README.md)

**Cài đặt → Ủng hộ tác giả** có ba gói: ly trà đá, ly cà phê, tô phở. Bấm một gói thì App Store hiện hộp thoại xác nhận; trả tiền xong app hiện lời cảm ơn. Ủng hộ không mở thêm chức năng nào.

## Ba loại sản phẩm mua trong app

| Loại | Mua mấy lần | Ví dụ | Khôi phục khi cài lại app |
| --- | --- | --- | :---: |
| **Consumable** (dùng hết) | Bao nhiêu lần cũng được | Tiền ủng hộ, xu trong game | Không |
| **Non-consumable** (mua đứt) | Một lần, dùng mãi | Mở khoá bản Pro | Có |
| **Subscription** (thuê bao) | Tự gia hạn theo kỳ | Gói tháng, gói năm | Có |

Tiền ủng hộ là **consumable**: mua xong là "dùng" ngay (lời cảm ơn), lần sau mua tiếp được. App không cần nhớ ai đã mua gì, nên không cần nút "Khôi phục giao dịch".

## Các mảnh ghép

| Mảnh ghép | File | Làm gì |
| --- | --- | --- |
| Mã gói | `Packages/CIKit/Sources/CIShared/TipProduct.swift` | Ba mã `io.github.dynonexsoft.ciapp.tip.small/medium/large`, thứ tự hiển thị |
| Trạng thái | `Packages/CIKit/Sources/CIFeatures/Tips/TipState.swift` | Đang tải, đang mua gói nào, câu thông báo. Không dính StoreKit nên test được trên Windows |
| Cửa hàng | `Tips/TipStore.swift` | Gọi StoreKit: tải gói, mua, nghe `Transaction.updates` |
| Giao diện | `Features/Settings/TipSection.swift` | Mục trong Cài đặt |
| Cửa hàng giả | `Config/Products.storekit` | Ba gói, tên và mô tả tiếng Việt + tiếng Anh, giá |

Luồng mua:

1. Mở tab Cài đặt: `Product.products(for:)` trả về các gói kèm **tên đã dịch và giá theo vùng** (`displayPrice`, ví dụ "25.000 ₫" hay "$0.99"). App không viết cứng giá nào. Thứ tự trả về không cố định nên app tự xếp lại.
2. Bấm một gói: `@Environment(\.purchase)` hiện hộp thoại xác nhận của App Store. Đây là cách Apple khuyên dùng trong SwiftUI thay cho `product.purchase()`, vì nó tự tìm cửa sổ để hiện hộp thoại.
3. Kết quả (`Product.PurchaseResult`):

   | Kết quả | App làm gì |
   | --- | --- |
   | `.success(.verified(transaction))` | `transaction.finish()`, hiện "Cảm ơn bạn đã ủng hộ!" |
   | `.success(.unverified(...))` | Không cảm ơn, không `finish()`: báo không xác minh được |
   | `.userCancelled` | Không báo gì |
   | `.pending` | Báo đang chờ duyệt. Khi xong, giao dịch đến qua `Transaction.updates` |
   | ném lỗi | Báo chưa mua được |

### Xác minh giao dịch

Mỗi giao dịch StoreKit 2 là một **JWS**: dữ liệu kèm chữ ký số của App Store. StoreKit tự kiểm chữ ký ngay trên máy rồi gói kết quả trong `VerificationResult`: `.verified` (chữ ký hợp lệ) hoặc `.unverified` (có thể bị làm giả, ví dụ trên máy đã jailbreak). Chỉ giao "hàng" cho giao dịch `.verified`.

Với hàng có giá trị (xu, nội dung trả phí), máy chủ của bạn nên kiểm lại giao dịch bằng **App Store Server API**. Tiền ủng hộ không mở khoá gì nên kiểm trên máy là đủ.

### `finish()` và `Transaction.updates`

- `finish()` báo cho App Store "app đã giao hàng". Giao dịch chưa `finish()` sẽ được StoreKit **giao lại** ở lần mở app sau, ví dụ khi app bị tắt ngay sau lúc trả tiền.
- `Transaction.updates` là một `AsyncSequence` không bao giờ kết thúc, phát ra các giao dịch **không đến từ nút mua của app**: Ask to Buy được phụ huynh duyệt, mua trên máy khác, giao dịch chưa `finish()` từ lần trước. Apple dặn bắt đầu nghe **ngay khi app khởi động**, nếu không có thể bỏ lỡ giao dịch. Vì vậy `CIApp.init()` tạo `TipStore` và gọi `listenForTransactions()`, không đợi tới lúc mở tab Cài đặt.
- Giao dịch mua ngay trong app trả về qua `PurchaseResult`, không đi qua `Transaction.updates`.

### Swift 6

- `TipStore` là `@MainActor @Observable`: giao diện đọc `products`, `state` trên main thread.
- Vòng lặp `for await` trên `Transaction.updates` chạy trong `Task.detached` (ngoài main thread) và chỉ quay về main actor khi cập nhật trạng thái. `[weak self]` để vòng lặp không giữ store sống mãi.
- `Product` và `Transaction` là kiểu `Sendable`, nên đưa qua lại giữa các actor được.
- `finishPurchase(_:)` là `nonisolated static`: không đụng trạng thái của store, unit test gọi thẳng được.

## File `.storekit`: cửa hàng giả, không cần tài khoản trả phí

`Config/Products.storekit` là file JSON khai báo sản phẩm (mã, loại, giá, tên và mô tả theo ngôn ngữ). Trên Mac mở bằng Xcode sẽ có trình sửa riêng. Cài đặt của file chọn vùng **Việt Nam** (giá tính bằng đồng) và tên tiếng Việt.

| Dùng ở đâu | Cách gắn |
| --- | --- |
| Bấm Run trên Simulator | `storeKitConfiguration` trong scheme (`project.yml` → `schemes.CIApp.run`) |
| Unit test | `SKTestSession(contentsOf:)` đọc file được chép vào bundle test |
| UI test | Như unit test, tạo phiên **trước** khi mở app |

Với file này, Simulator mua được mà không cần App Store Connect, tài khoản Apple Developer trả phí hay mạng. Tiền là giả, hộp thoại xác nhận có ghi rõ môi trường thử nghiệm.

## Test

- **Unit test, chạy cả trên Windows** (`Packages/CIKit/Tests/CIFeaturesTests/TipTests.swift`): xếp gói, ánh xạ kết quả mua ra câu thông báo, không cho mua hai gói cùng lúc, chỉ cảm ơn giao dịch hợp lệ từ `Transaction.updates`.
- **Unit test với StoreKitTest, chỉ trên CI** (`CIAppTests/TipStoreKitTests.swift`): tải đủ 3 gói consumable đúng thứ tự và giá; `SKTestSession.buyProduct` rồi kiểm giao dịch đã `finish()`; kết quả huỷ và chờ duyệt. Xcode 26.6 có báo cáo `buyProduct` ném `notEntitled` dù cấu hình đúng: chỉ đúng lỗi đó được đánh dấu "lỗi đã biết" (`withKnownIssue`), lỗi khác vẫn làm test đỏ.
- **UI test** (`CIAppUITests/TipSectionTests.swift`): mở Cài đặt, cuộn tới mục Ủng hộ, kiểm tra 3 gói có giá, chụp ảnh 22. Test **không bấm mua**: hộp thoại xác nhận thuộc hệ thống, và trên Simulator iOS 26 có báo cáo `disableDialogs` không tắt được nó, test sẽ treo.

## Bản cài bằng Sideloadly

Bản `.ipa` cài bằng Sideloadly với Apple ID miễn phí **không mua thật được**: app không có trên App Store Connect, nên StoreKit không trả về gói nào và mục này hiện **"Chưa tải được sản phẩm."**. Các chức năng khác không bị ảnh hưởng.

## Cần gì để bán thật

1. Tài khoản **Apple Developer Program** (99 USD/năm) và ký **Paid Applications Agreement**, điền thông tin thuế và ngân hàng trong App Store Connect.
2. Tạo app trên App Store Connect với Bundle ID `io.github.dynonexsoft.ciapp`, rồi tạo 3 sản phẩm **Consumable** đúng mã trong `TipProduct.swift`: chọn bậc giá, tên và mô tả cho từng ngôn ngữ, ảnh chụp màn hình để Apple duyệt.
3. Thử bằng **tài khoản Sandbox** (App Store Connect → Users and Access → Sandbox) trên iPhone thật, hoặc qua **TestFlight**.
4. Gửi sản phẩm duyệt cùng một phiên bản app.

Apple giữ 15–30% mỗi giao dịch. Code của app không phải đổi gì: cùng mã sản phẩm, StoreKit tự lấy giá thật theo vùng của người mua.
