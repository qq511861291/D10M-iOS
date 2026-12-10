import Foundation
import SwiftUI

/// 一条码记录（本地码库）
struct SavedCode: Identifiable, Codable {
    var id = UUID()
    var date = Date()
    var group: Int
    var freq: String
    var proto: String
    var width: Int
    var code: String
    var note: String = ""
}

final class CodeStore: ObservableObject {
    static let shared = CodeStore()

    @Published var items: [SavedCode] = []

    private let key = "d10m.savedCodes"

    private init() { load() }

    func load() {
        guard let d = UserDefaults.standard.data(forKey: key),
              let v = try? JSONDecoder().decode([SavedCode].self, from: d) else { return }
        items = v
    }

    func save() {
        if let d = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(d, forKey: key)
        }
    }

    @discardableResult
    func add(_ c: SavedCode) -> Bool {
        if items.contains(where: { $0.code == c.code && $0.freq == c.freq && $0.proto == c.proto }) {
            return false
        }
        items.insert(c, at: 0)
        if items.count > 500 { items.removeLast(items.count - 500) }
        save()
        return true
    }

    func remove(_ c: SavedCode) {
        items.removeAll { $0.id == c.id }
        save()
    }

    func clear() {
        items.removeAll()
        save()
    }
}