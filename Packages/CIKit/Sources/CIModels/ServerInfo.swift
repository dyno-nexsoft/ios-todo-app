import Foundation

/// Câu trả lời của `GET /health`: máy chủ có chạy không, phiên bản, các dịch vụ đi kèm.
public struct ServerHealth: Codable, Sendable, Equatable {
    package var ok: Bool
    public var appVersion: String?
    public var uptimeSeconds: Int?
    public var hostname: String?
    public var services: [Service]?

    public init(
        ok: Bool,
        appVersion: String? = nil,
        uptimeSeconds: Int? = nil,
        hostname: String? = nil,
        services: [Service]? = nil
    ) {
        self.ok = ok
        self.appVersion = appVersion
        self.uptimeSeconds = uptimeSeconds
        self.hostname = hostname
        self.services = services
    }

    enum CodingKeys: String, CodingKey {
        case ok, hostname, services
        case appVersion = "app_version"
        case uptimeSeconds = "uptime_seconds"
    }

    public struct Service: Codable, Sendable, Equatable, Identifiable {
        public let id: String
        public let name: String
        public let state: String

        public init(id: String, name: String, state: String) {
            self.id = id
            self.name = name
            self.state = state
        }

        public var isUp: Bool { state == "up" }
    }
}

/// Câu trả lời của `GET /status`: các job đang chạy và đang chờ.
///
/// Tài liệu API chỉ ghi kiểu "object", không mô tả từng phần tử. Vì vậy decode "dễ dãi":
/// phần tử nào đọc được thành `Job` thì giữ, phần tử lạ thì bỏ qua thay vì làm hỏng cả màn hình.
public struct ServerStatus: Decodable, Sendable, Equatable {
    public var running: [Job]
    public var queued: [Job]

    public init(running: [Job], queued: [Job]) {
        self.running = running
        self.queued = queued
    }

    private enum CodingKeys: String, CodingKey { case running, queued }

    public init(from decoder: Decoder) throws {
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
