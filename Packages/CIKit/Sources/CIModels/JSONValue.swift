import Foundation

/// Một giá trị JSON bất kỳ: chuỗi, số, bool, null, mảng hoặc object.
///
/// Dùng khi không biết trước cấu trúc, ví dụ `action_params` của job (mỗi action có tham số khác nhau)
/// hoặc khi đọc file `openapi.json` để dựng form build.
public enum JSONValue: Codable, Hashable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([JSONValue])
    case object([String: JSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        // Thứ tự thử quan trọng: Bool phải thử trước Double, vì JSON `true` có thể bị hiểu nhầm là số.
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = try .object(container.decode([String: JSONValue].self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value):
            // Số nguyên thì gửi dạng nguyên (42, không phải 42.0)
            if value.rounded() == value, abs(value) < 1e15 {
                try container.encode(Int(value))
            } else {
                try container.encode(value)
            }
        case .bool(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }

    // MARK: Truy cập tiện lợi

    public subscript(key: String) -> JSONValue? {
        if case .object(let dict) = self { return dict[key] }
        return nil
    }

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    var arrayValue: [JSONValue]? {
        if case .array(let value) = self { return value }
        return nil
    }

    var objectValue: [String: JSONValue]? {
        if case .object(let value) = self { return value }
        return nil
    }

    /// Chuỗi ngắn gọn để hiển thị cho người đọc.
    public var displayText: String {
        switch self {
        case .string(let value): value
        case .number(let value):
            value.rounded() == value ? String(Int(value)) : String(value)
        case .bool(let value): value ? "true" : "false"
        case .array(let values): values.map(\.displayText).joined(separator: ", ")
        case .object(let dict):
            dict.keys.sorted().map { "\($0): \(dict[$0]!.displayText)" }.joined(separator: ", ")
        case .null: "—"
        }
    }
}
