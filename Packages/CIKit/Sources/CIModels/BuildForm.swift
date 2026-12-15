import CIShared
import Foundation

/// Một ô nhập trong form build, dựng từ tài liệu OpenAPI của máy chủ.
///
/// Form KHÔNG viết cứng trong app: máy chủ thêm tham số mới vào `openapi.json` thì
/// app tự có thêm ô nhập, không cần phát hành bản mới.
public struct FormField: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case text
        case integer
        case boolean
        /// Chọn một trong các giá trị cho sẵn (`enum` trong OpenAPI).
        case choice([String])
        /// Danh sách chuỗi, người dùng nhập cách nhau bằng dấu phẩy.
        case list
    }

    /// Tên tham số gửi lên máy chủ, ví dụ "platform".
    public let id: String
    public let kind: Kind
    public let summary: String?
    public let isRequired: Bool
    /// Giá trị điền sẵn: `default` hoặc `example` trong tài liệu.
    public let initialValue: JSONValue?

    public init(id: String, kind: Kind, summary: String?, isRequired: Bool, initialValue: JSONValue?) {
        self.id = id
        self.kind = kind
        self.summary = summary
        self.isRequired = isRequired
        self.initialValue = initialValue
    }

    /// Thứ tự hiển thị trong nhóm "Tuỳ chọn": chọn → chữ → số → danh sách → bật/tắt.
    var sortRank: Int {
        switch kind {
        case .choice: 0
        case .text: 1
        case .integer: 2
        case .list: 3
        case .boolean: 4
        }
    }
}

/// Giá trị người dùng đang nhập trong form. Mọi ô lưu dạng chuỗi, trừ bật/tắt.
public struct BuildFormValues: Equatable, Sendable {
    public var text: [String: String] = [:]
    public var flags: [String: Bool] = [:]

    /// Giá trị ban đầu lấy từ `initialValue` của từng ô.
    public init(fields: [FormField] = []) {
        for field in fields {
            switch field.kind {
            case .boolean:
                flags[field.id] = field.initialValue?.boolValue ?? false
            case .list:
                text[field.id] = field.initialValue?.arrayValue?.map(\.displayText).joined(separator: ", ") ?? ""
            default:
                text[field.id] = field.initialValue.map(\.displayText) ?? ""
            }
        }
    }
}

enum BuildFormError: LocalizedError, Equatable {
    case missingSpec
    case required(String)
    case notANumber(String)

    var errorDescription: String? {
        switch self {
        case .missingSpec: String(localized: "Máy chủ không mô tả form build.")
        case .required(let name): String(localized: "Cần nhập “\(name)”.")
        case .notANumber(let name): String(localized: "“\(name)” phải là số nguyên.")
        }
    }
}

package enum BuildForm {
    /// Đọc các ô nhập của `POST {path}` từ file `openapi.json`.
    package static func fields(fromOpenAPI data: Data, path: String = "/jobs/build") throws -> [FormField] {
        let spec = try JSONDecoder().decode(JSONValue.self, from: data)
        let body = spec["paths"]?[path]?["post"]?["requestBody"]?["content"]?["application/json"]
        guard let body, var schema = body["schema"] else { throw BuildFormError.missingSpec }

        // Schema có thể chỉ là tham chiếu: {"$ref": "#/components/schemas/Build"}
        if let ref = schema["$ref"]?.stringValue {
            let name = ref.split(separator: "/").last.map(String.init) ?? ""
            guard let resolved = spec["components"]?["schemas"]?[name] else { throw BuildFormError.missingSpec }
            schema = resolved
        }
        guard let properties = schema["properties"]?.objectValue else { throw BuildFormError.missingSpec }

        let required = Set(schema["required"]?.arrayValue?.compactMap(\.stringValue) ?? [])
        let example = body["example"] ?? schema["example"]

        let fields = properties.map { name, property in
            FormField(
                id: name,
                kind: kind(of: property),
                summary: property["description"]?.stringValue,
                isRequired: required.contains(name),
                initialValue: property["default"] ?? example?[name]
            )
        }
        // Dictionary trong Swift KHÔNG giữ thứ tự khoá như trong file JSON, nên tự sắp xếp:
        // bắt buộc trước, rồi theo loại ô, rồi theo tên.
        return fields.sorted { lhs, rhs in
            if lhs.isRequired != rhs.isRequired { return lhs.isRequired }
            if lhs.sortRank != rhs.sortRank { return lhs.sortRank < rhs.sortRank }
            return lhs.id < rhs.id
        }
    }

    private static func kind(of property: JSONValue) -> FormField.Kind {
        if let options = property["enum"]?.arrayValue?.compactMap(\.stringValue), !options.isEmpty {
            return .choice(options)
        }
        switch property["type"]?.stringValue {
        case "integer": return .integer
        case "boolean": return .boolean
        case "array": return .list
        default: return .text
        }
    }

    /// Chuyển giá trị trong form thành JSON gửi lên máy chủ. Ô để trống thì không gửi,
    /// để máy chủ tự dùng giá trị mặc định.
    package static func parameters(fields: [FormField], values: BuildFormValues) throws -> [String: JSONValue] {
        var result: [String: JSONValue] = [:]
        for field in fields {
            switch field.kind {
            case .boolean:
                let value = values.flags[field.id] ?? false
                // Chỉ gửi khi khác mặc định: request gọn, đúng ý người dùng.
                if value != (field.initialValue?.boolValue ?? false) {
                    result[field.id] = .bool(value)
                }
            case .integer:
                let text = values.text[field.id, default: ""].trimmingCharacters(in: .whitespaces)
                if text.isEmpty { break }
                guard let number = Int(text) else { throw BuildFormError.notANumber(field.id) }
                result[field.id] = .number(Double(number))
            case .list:
                let items = values.text[field.id, default: ""]
                    .split(whereSeparator: { $0 == "," || $0.isNewline })
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                if !items.isEmpty { result[field.id] = .array(items.map(JSONValue.string)) }
            case .text, .choice:
                let text = values.text[field.id, default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { result[field.id] = .string(text) }
            }
            if field.isRequired, result[field.id] == nil {
                throw BuildFormError.required(field.id)
            }
        }
        return result
    }
}
