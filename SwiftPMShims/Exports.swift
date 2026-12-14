// Chỉ dùng cho Package.swift (`swift test` trên Windows/Linux), KHÔNG nằm trong target Xcode.
//
// Trên Windows/Linux, URLSession, URLRequest, HTTPURLResponse… nằm trong module riêng
// `FoundationNetworking`, còn trên iOS thì có sẵn trong Foundation. `@_exported` làm module này
// hiện ra ở MỌI file của target (và cả trong test qua `@testable import CIApp`), nên không phải
// thêm `#if canImport(FoundationNetworking)` vào từng file của app.
#if canImport(FoundationNetworking)
@_exported import FoundationNetworking
#endif
