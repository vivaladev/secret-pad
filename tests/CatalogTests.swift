import Foundation

@main
struct CatalogTests {
    static func main() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = TagStore(file: dir.appending(path: "tags.json"))
        let empty = try store.load()
        precondition(empty.isEmpty)
        let labels = Catalog.parse(" prod, , База данных, PROD, база Данных, ")
        precondition(labels == ["prod", "База данных"])
        try store.update(["Beta": labels])
        try store.update(["alpha": ["dev"]])
        let tags = try store.load()
        precondition(tags == ["Beta": labels, "alpha": ["dev"]])
        let names = ["Beta", "Z", "alpha"]
        func find(_ search: String, ascending: Bool = true) -> [String] {
            Catalog.matching(names, tags: tags, search: search, ascending: ascending)
        }
        precondition(find("") == ["alpha", "Beta", "Z"])
        precondition(find(" ", ascending: false) == ["Z", "Beta", "alpha"])
        precondition(find(" ДАНН ") == ["Beta"])
        precondition(find("PR") == ["Beta"])
        precondition(find("Z").isEmpty)
        try store.update(["Beta": []])
        let remaining = try store.load()
        precondition(remaining == ["alpha": ["dev"]])
        let invalid = Data("invalid".utf8)
        try invalid.write(to: store.file)
        do {
            try store.update(["Beta": labels])
            fatalError("Corrupt file overwritten")
        } catch is DecodingError {}
        let original = try Data(contentsOf: store.file)
        precondition(original == invalid)
        print("Catalog tests passed")
    }
}
