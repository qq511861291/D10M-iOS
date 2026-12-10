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
    /// 设备 11 字节记录的原始十六进制（存在则可「发射已选」）
    var recordHex: String? = nil
    /// K1–K4 键值文本（0/1/F/H）
    var keys: String? = nil
    /// 与「实时地址码」同格式的显示码
    var addr: String? = nil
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


    /// 存一条：已存在同名码则更新时间并顶到最前，返回 true=新增 false=更新
    @discardableResult
    func upsert(_ c: SavedCode) -> Bool {
        if let i = items.firstIndex(where: { $0.code == c.code && $0.freq == c.freq && $0.proto == c.proto }) {
            var u = items[i]
            u.date = Date()
            u.keys = c.keys ?? u.keys
            u.addr = c.addr ?? u.addr
            u.recordHex = c.recordHex ?? u.recordHex
            u.width = c.width
            items.remove(at: i)
            items.insert(u, at: 0)
            save()
            return false
        }
        items.insert(c, at: 0)
        if items.count > 500 { items.removeLast(items.count - 500) }
        save()
        return true
    }

    /// 去重：同 频率+芯片+码值+键值 只留最新一条
    func dedupe() {
        var seen = Set<String>()
        var out: [SavedCode] = []
        for c in items {
            let k = "\(c.freq)|\(c.proto)|\(c.code)|\(c.keys ?? "")"
            if seen.contains(k) { continue }
            seen.insert(k)
            out.append(c)
        }
        items = out
        save()
    }

    @discardableResult
    func rename(id: UUID, to name: String) -> Bool {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return false }
        items[i].note = name.trimmingCharacters(in: .whitespacesAndNewlines)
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
/// 遥控器上的一个按键（自带 11 字节记录，随时可发）
struct RemoteKey: Identifiable, Codable, Equatable {
    var id = UUID()
    var label: String = ""
    var code: String = ""
    var hex: String = ""
    var chip: String = ""
    var freq: String = ""
    var period: Int = 90
}

/// 遥控器（一组信号数据的集合）
struct Remote: Identifiable, Codable {
    var id = UUID()
    var name: String = ""
    var group: String = "未分组"
    var codes: [String] = []
    /// 新版：带完整记录，可直接发射；老数据没有这个字段，走 codes 回查
    var keyItems: [RemoteKey]? = nil
    var createdAt = Date()
}

final class RemoteStore: ObservableObject {
    static let shared = RemoteStore()
    @Published var items: [Remote] = []
    @Published var groups: [String] = []

    private let key = "d10m.remotes"
    private let gkey = "d10m.remotegroups"

    private init() { load() }

    func load() {
        if let d = UserDefaults.standard.data(forKey: key),
           let v = try? JSONDecoder().decode([Remote].self, from: d) { items = v }
        groups = UserDefaults.standard.stringArray(forKey: gkey) ?? []
    }

    func save() {
        if let d = try? JSONEncoder().encode(items) { UserDefaults.standard.set(d, forKey: key) }
        UserDefaults.standard.set(groups, forKey: gkey)
    }

    func add(_ r: Remote) {
        items.insert(r, at: 0)
        save()
    }

    func remove(_ r: Remote) {
        items.removeAll { $0.id == r.id }
        save()
    }

    @discardableResult
    func rename(id: UUID, to name: String) -> Bool {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return false }
        let t = name.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return false }
        items[i].name = t
        save()
        return true
    }

    func addGroup(_ g: String) {
        let t = g.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, !groups.contains(t) else { return }
        groups.append(t)
        save()
    }

    func count(in group: String?) -> Int {
        guard let g = group else { return items.count }
        return items.filter { $0.group == g }.count
    }

    func list(group: String?) -> [Remote] {
        guard let g = group else { return items }
        return items.filter { $0.group == g }
    }
}
