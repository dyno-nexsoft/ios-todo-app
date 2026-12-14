// Chỉ có tác dụng trên Windows/Linux (`swift test`): trên iOS, `canImport(FoundationNetworking)` sai.
//
// Trên Windows/Linux, URLSession, URLRequest, HTTPURLResponse… nằm trong module riêng
// `FoundationNetworking`, còn trên iOS thì có sẵn trong Foundation. `@_exported` làm module này
// hiện ra ở MỌI file của CINetworking và ở mọi nơi `import CINetworking` (CIFeatures, test), nên
// không phải thêm `#if canImport(FoundationNetworking)` vào từng file.
#if canImport(FoundationNetworking)
@_exported import FoundationNetworking
#endif
