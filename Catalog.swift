import Foundation
import Security

struct Catalog {
    typealias Tags = [String: [String]]

    static func savedNames() throws -> [String] {
        // Only request attributes, never the Keychain item data.
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "cursor-secret",
            kSecMatchLimit: kSecMatchLimitAll,
            kSecReturnAttributes: true
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess, let items = result as? [[CFString: Any]] else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        return Array(Set(items.compactMap { $0[kSecAttrAccount] as? String }))
    }

    static func parse(_ text: String) -> [String] {
        var seen = Set<String>()
        return text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    static func matching(_ names: [String], tags: Tags, search: String, ascending: Bool) -> [String] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return names.filter { name in
            query.isEmpty || (tags[name] ?? []).contains { $0.lowercased().contains(query) }
        }.sorted { a, b in
            let first = (a.lowercased(), a)
            let second = (b.lowercased(), b)
            return ascending ? first < second : first > second
        }
    }
}

struct TagStore {
    let file: URL

    static let local = TagStore(file: URL.applicationSupportDirectory
        .appending(path: "SecretPad/tags.json"))

    func load() throws -> Catalog.Tags {
        do {
            return try JSONDecoder().decode(Catalog.Tags.self, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            return [:]
        }
    }

    func update(_ changes: Catalog.Tags) throws {
        guard !changes.isEmpty else { return }
        var tags = try load()
        for (name, labels) in changes {
            tags[name] = labels.isEmpty ? nil : labels
        }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(tags).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}
