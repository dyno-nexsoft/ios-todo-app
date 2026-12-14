import Foundation

// Chỉ có tác dụng trên Windows/Linux (`swift test`): trên nền tảng Apple, `#if` dưới đây bỏ cả file.
//
// `String(localized:)` tra bản dịch trong String Catalog của app, nhưng Foundation trên
// Windows/Linux không có hàm này (cũng không có String Catalog). Bản thay thế trả nguyên câu
// tiếng Việt viết trong code (ngôn ngữ gốc của app), nên test so được đúng câu đó.
//
// `package`: mọi module trong CIKit (CIModels, CINetworking, CIFeatures) dùng được, còn app (ở ngoài
// package) thì không thấy. App chạy trên iOS, đã có `String(localized:)` thật của Foundation.
#if !canImport(Darwin)
package extension String {
    init(localized value: String) {
        self = value
    }
}
#endif
