import Foundation
import Combine
import Security

/// A saved website login.
struct SavedCredential: Identifiable, Equatable {
    var id: String { "\(domain)|\(username)" }
    let domain: String
    let username: String
    let password: String
}

/// Stores website logins in the iOS Keychain and offers autofill lookups by
/// domain — the core of the app's Chrome-style password manager.
final class PasswordStore: ObservableObject {
    static let shared = PasswordStore()

    private let service = "com.dream.downloader.passwords"

    @Published private(set) var credentials: [SavedCredential] = []

    init() { reload() }

    /// Saves or updates a credential for a domain.
    func save(domain: String, username: String, password: String) {
        let account = "\(domain)|\(username)"
        let data = Data(password.utf8)

        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributes: [String: Any] = [kSecValueData as String: data]

        let status = SecItemCopyMatching(query as CFDictionary, nil)
        if status == errSecSuccess {
            SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        } else {
            query[kSecValueData as String] = data
            query[kSecAttrSynchronizable as String] = kCFBooleanFalse
            SecItemAdd(query as CFDictionary, nil)
        }
        reload()
    }

    func delete(_ credential: SavedCredential) {
        let account = "\(credential.domain)|\(credential.username)"
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        reload()
    }

    /// Returns the first credential whose stored domain matches (or is a suffix
    /// of) the given host — used to autofill a page.
    func credential(forHost host: String) -> SavedCredential? {
        credentials.first { host == $0.domain || host.hasSuffix($0.domain) || $0.domain.hasSuffix(host) }
    }

    /// Whether we already have this exact login (to avoid re-prompting).
    func exists(domain: String, username: String, password: String) -> Bool {
        credentials.contains { $0.domain == domain && $0.username == username && $0.password == password }
    }

    private func reload() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnAttributes as String: true,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let items = result as? [[String: Any]] else {
            DispatchQueue.main.async { self.credentials = [] }
            return
        }
        let creds: [SavedCredential] = items.compactMap { item in
            guard let account = item[kSecAttrAccount as String] as? String,
                  let data = item[kSecValueData as String] as? Data,
                  let password = String(data: data, encoding: .utf8) else { return nil }
            let parts = account.split(separator: "|", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return nil }
            return SavedCredential(domain: parts[0], username: parts[1], password: password)
        }
        DispatchQueue.main.async { self.credentials = creds.sorted { $0.domain < $1.domain } }
    }
}
