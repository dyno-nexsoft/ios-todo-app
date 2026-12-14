import CIModels
import CIShared
import Foundation

/// "Hợp đồng" của máy chủ CI: mọi thứ app cần làm với máy chủ.
///
/// UI và ViewModel chỉ biết protocol này, không biết có HTTP hay không.
/// Nhờ vậy cùng một màn hình chạy được với:
/// - `HTTPCIClient`: máy chủ thật trong LAN
/// - `DemoCIServer`: máy chủ giả lập (chế độ demo, UI test, ảnh chụp trên CI, Xcode Preview)
public protocol CIAPI: Sendable {
    func health() async throws -> ServerHealth
    func status() async throws -> ServerStatus
    func jobs(state: JobState?, before cursor: String?, limit: Int) async throws -> JobPage
    func job(id: String) async throws -> Job
    func log(id: String, offset: Int) async throws -> LogChunk
    func cancel(id: String) async throws -> Job
    func retry(id: String) async throws -> Job
    func promote(id: String) async throws -> Job
    func startBuild(_ parameters: [String: JSONValue]) async throws -> Job
    /// File `openapi.json` của máy chủ, dùng để dựng form build.
    func openAPISpec() async throws -> Data
}

/// Mọi lỗi app có thể gặp khi nói chuyện với máy chủ, kèm câu giải thích cho người dùng.
public enum CIError: LocalizedError, Equatable {
    case invalidServerURL
    case noServerConfigured
    case missingAPIKey
    /// Chứng chỉ HTTPS không được iOS tin cậy (thường là chứng chỉ tự ký). Kèm dấu vân tay SHA-256.
    case untrustedCertificate(fingerprint: String)
    /// Máy chủ trả lỗi dạng `{"error": {"code": ..., "message": ...}}`.
    case server(status: Int, code: String, message: String)
    case transport(String)
    case decoding(String)

    public var errorDescription: String? {
        switch self {
        case .invalidServerURL:
            String(localized: "Địa chỉ máy chủ không hợp lệ.")
        case .noServerConfigured:
            String(localized: "Chưa chọn máy chủ CI.")
        case .missingAPIKey:
            String(localized: "Thao tác này cần API key. Hãy nhập API key trong Cài đặt.")
        case .untrustedCertificate:
            String(localized: "Chứng chỉ bảo mật của máy chủ chưa được tin cậy.")
        case .server(let status, _, let message):
            status == 401 || status == 403
                ? String(localized: "API key không hợp lệ hoặc không đủ quyền: \(message)")
                : message
        case .transport(let message):
            String(localized: "Không kết nối được máy chủ: \(message)")
        case .decoding(let message):
            String(localized: "Máy chủ trả dữ liệu không đọc được: \(message)")
        }
    }

    /// Dựng lỗi từ một câu trả lời HTTP không thành công.
    static func fromResponse(status: Int, body: Data) -> CIError {
        struct Envelope: Decodable {
            struct Inner: Decodable { let code: String; let message: String }
            let error: Inner
        }
        if let envelope = try? JSONDecoder().decode(Envelope.self, from: body) {
            return .server(status: status, code: envelope.error.code, message: envelope.error.message)
        }
        return .server(status: status, code: "http.\(status)",
                       message: HTTPURLResponse.localizedString(forStatusCode: status))
    }
}

/// Câu mô tả lỗi để hiển thị, dùng cho mọi loại Error.
public func describe(_ error: Error) -> String {
    (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
}
