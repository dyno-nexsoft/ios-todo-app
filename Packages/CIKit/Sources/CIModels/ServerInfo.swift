import Foundation

/// Câu trả lời của `GET /health`: máy chủ có chạy không, phiên bản, các dịch vụ đi kèm.
struct ServerHealth: Codable, Sendable, Equatable {
    var ok: Bool
    var appVersion: String?
    var uptimeSeconds: Int?
    var hostname: String?
    var services: [Service]?

    enum CodingKeys: String, CodingKey {
        case ok, hostname, services
        case appVersion = "app_version"
        case uptimeSeconds = "uptime_seconds"
    }

    struct Service: Codable, Sendable, Equatable, Identifiable {
        let id: String
        let name: String
        let state: String
        var isUp: Bool { state == "up" }
    }
}

/// Câu trả lời của `GET /status`: các job đang chạy và đang chờ.
///
/// Tài liệu API chỉ ghi kiểu "object", không mô tả từng phần tử. Vì vậy decode "dễ dãi":
/// phần tử nào đọc được thành `Job` thì giữ, phần tử lạ thì bỏ qua thay vì làm hỏng cả màn hình.
struct ServerStatus: Decodable, Sendable, Equatable {
    var running: [Job]
    var queued: [Job]

    init(running: [Job], queued: [Job]) {
        self.running = running
        self.queued = queued
    }

    private enum CodingKeys: String, CodingKey { case running, queued }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        running = try Self.lenientJobs(container.decodeIfPresent([JSONValue].self, forKey: .running))
        queued = try Self.lenientJobs(container.decodeIfPresent([JSONValue].self, forKey: .queued))
    }

    private static func lenientJobs(_ values: [JSONValue]?) -> [Job] {
        let encoder = JSONEncoder()
        let decoder = CIDate.makeDecoder()
        return (values ?? []).compactMap { value in
            guard let data = try? encoder.encode(value) else { return nil }
            return try? decoder.decode(Job.self, from: data)
        }
    }
}
