import Foundation
import Security

/// Lưu chuỗi bí mật (API key) vào Keychain của iOS.
///
/// Vì sao không dùng UserDefaults / @AppStorage?
/// UserDefaults là file .plist KHÔNG mã hoá, nằm trong bản sao lưu và đọc được nếu có quyền truy cập máy.
/// Keychain được mã hoá bằng khoá phần cứng của iPhone, và `ThisDeviceOnly` thì không theo bản sao lưu
/// sang máy khác.
struct KeychainStore: Sendable {
    /// Tên "ngăn kéo" trong Keychain, để app và UI test không đụng dữ liệu của nhau.
    let service: String

    func read(_ account: String) -> String? {
        var query = baseQuery(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func save(_ value: String, for account: String) throws {
        let data = Data(value.utf8)
        // Có rồi thì cập nhật, chưa có thì thêm mới.
        let updateStatus = SecItemUpdate(
            baseQuery(account) as CFDictionary,
            [kSecValueData as String: data] as CFDictionary
        )
        if updateStatus == errSecSuccess { return }
        guard updateStatus == errSecItemNotFound else { throw KeychainError(status: updateStatus) }

        var item = baseQuery(account)
        item[kSecValueData as String] = data
        // Chỉ đọc được sau lần mở khoá đầu tiên kể từ khi bật máy, và chỉ trên máy này.
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = SecItemAdd(item as CFDictionary, nil)
        guard addStatus == errSecSuccess else { throw KeychainError(status: addStatus) }
    }

    func delete(_ account: String) {
        SecItemDelete(baseQuery(account) as CFDictionary)
    }

    private func baseQuery(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}

struct KeychainError: Error, Equatable {
    let status: OSStatus
}
