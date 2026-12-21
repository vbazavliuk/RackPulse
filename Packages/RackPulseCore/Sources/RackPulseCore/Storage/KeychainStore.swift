import Foundation
import Security

public protocol SecretStoring: Sendable {
    func save(_ secret: ServerSecret, for serverID: UUID) throws
    func load(for serverID: UUID) throws -> ServerSecret?
    func delete(for serverID: UUID) throws
}

public enum KeychainStoreError: Error, LocalizedError, Sendable {
    case unhandledError(OSStatus)
    case encodingFailed

    public var errorDescription: String? {
        switch self {
        case .unhandledError(let status):
            return "Keychain operation failed with status \(status)"
        case .encodingFailed:
            return "Failed to encode or decode secret"
        }
    }
}

public struct KeychainStore: SecretStoring, Sendable {
    public let service: String
    public let accessGroup: String?

    public init(service: String = "dev.rackpulse.secrets", accessGroup: String? = nil) {
        self.service = service
        self.accessGroup = accessGroup
    }

    public func save(_ secret: ServerSecret, for serverID: UUID) throws {
        #if os(macOS)
        if accessGroup == nil {
            try saveLocalFallback(secret, for: serverID)
            return
        }
        #endif
        let data = try JSONEncoder().encode(secret)
        var query = baseQuery(for: serverID)

        let deleteStatus = SecItemDelete(query as CFDictionary)
        if deleteStatus != errSecSuccess && deleteStatus != errSecItemNotFound {
            throw KeychainStoreError.unhandledError(deleteStatus)
        }

        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock

        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainStoreError.unhandledError(status)
        }
    }

    public func load(for serverID: UUID) throws -> ServerSecret? {
        #if os(macOS)
        if accessGroup == nil {
            return loadLocalFallback(for: serverID)
        }
        #endif
        var query = baseQuery(for: serverID)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let data = item as? Data else {
            throw KeychainStoreError.unhandledError(status)
        }
        return try JSONDecoder().decode(ServerSecret.self, from: data)
    }

    public func delete(for serverID: UUID) throws {
        #if os(macOS)
        if accessGroup == nil {
            deleteLocalFallback(for: serverID)
            return
        }
        #endif
        let status = SecItemDelete(baseQuery(for: serverID) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainStoreError.unhandledError(status)
        }
    }

    #if os(macOS)
    private var localSecretsURL: URL {
        AppGroupStore().baseDirectory.appendingPathComponent("secrets.json")
    }

    private func saveLocalFallback(_ secret: ServerSecret, for serverID: UUID) throws {
        let dir = AppGroupStore().baseDirectory
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var map = (try? Data(contentsOf: localSecretsURL))
            .flatMap { try? JSONDecoder().decode([String: ServerSecret].self, from: $0) } ?? [:]
        map[serverID.uuidString] = secret
        let data = try JSONEncoder().encode(map)
        try data.write(to: localSecretsURL, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: localSecretsURL.path)
    }

    private func loadLocalFallback(for serverID: UUID) -> ServerSecret? {
        guard let data = try? Data(contentsOf: localSecretsURL),
              let map = try? JSONDecoder().decode([String: ServerSecret].self, from: data) else {
            return nil
        }
        return map[serverID.uuidString]
    }

    private func deleteLocalFallback(for serverID: UUID) {
        guard let data = try? Data(contentsOf: localSecretsURL),
              var map = try? JSONDecoder().decode([String: ServerSecret].self, from: data) else {
            return
        }
        map.removeValue(forKey: serverID.uuidString)
        if let updated = try? JSONEncoder().encode(map) {
            try? updated.write(to: localSecretsURL, options: [.atomic])
        }
    }
    #endif

    private func baseQuery(for serverID: UUID) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: serverID.uuidString
        ]
        if let accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }
}

public final class InMemorySecretStore: SecretStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [UUID: ServerSecret] = [:]

    public init() {}

    public func save(_ secret: ServerSecret, for serverID: UUID) throws {
        lock.lock()
        defer { lock.unlock() }
        storage[serverID] = secret
    }

    public func load(for serverID: UUID) throws -> ServerSecret? {
        lock.lock()
        defer { lock.unlock() }
        return storage[serverID]
    }

    public func delete(for serverID: UUID) throws {
        lock.lock()
        defer { lock.unlock() }
        storage.removeValue(forKey: serverID)
    }
}
