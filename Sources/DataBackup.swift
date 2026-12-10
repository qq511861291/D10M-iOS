import SwiftUI
import UniformTypeIdentifiers

// MARK: - 备份文件结构

struct BackupFile: Codable {
    var app = "D10M"
    var version = 1
    var exportedAt = Date()
    var codes: [SavedCode] = []
    var remotes: [Remote] = []
    var groups: [String] = []
}

enum BackupIO {
    static func makeJSON() -> String {
        let b = BackupFile(codes: CodeStore.shared.items,
                           remotes: RemoteStore.shared.items,
                           groups: RemoteStore.shared.groups)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        guard let d = try? enc.encode(b), let s = String(data: d, encoding: .utf8) else { return "" }
        return s
    }

    static func defaultFileName() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmm"
        return "D10M备份-\(f.string(from: Date())).json"
    }

    /// 返回 (新增码库条数, 新增遥控器个数, 新增分组个数)；解析失败返回 nil
    static func importJSON(_ text: String) -> (Int, Int, Int)? {
        var raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // 容错：聊天里粘过来可能带代码块围栏
        if raw.hasPrefix("```") {
            raw = raw.replacingOccurrences(of: "```json", with: "")
                     .replacingOccurrences(of: "```", with: "")
                     .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let d = raw.data(using: .utf8) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        guard let b = try? dec.decode(BackupFile.self, from: d) else { return nil }

        var c = 0, r = 0, g = 0
        for item in b.codes where CodeStore.shared.add(item) { c += 1 }
        for item in b.remotes {
            let dup = RemoteStore.shared.items.contains {
                $0.name == item.name && $0.group == item.group && $0.codes == item.codes
            }
            if !dup { RemoteStore.shared.add(item); r += 1 }
        }
        for name in b.groups where !RemoteStore.shared.groups.contains(name) {
            RemoteStore.shared.addGroup(name); g += 1
        }
        return (c, r, g)
    }
}

// MARK: - 文件导出/导入

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var text: String

    init(text: String) { self.text = text }

    init(configuration: ReadConfiguration) throws {
        guard let d = configuration.file.regularFileContents,
              let s = String(data: d, encoding: .utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        text = s
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

// MARK: - 粘贴导入面板

struct PasteImportSheet: View {
    @Environment(\.presentationMode) private var pm
    @State private var text = ""
    @State private var result = ""

    var body: some View {
        NavigationView {
            VStack(spacing: 10) {
                Text("把备份 JSON 粘到下面（从微信/备忘录/聊天里复制的都行，带 ``` 围栏也能识别）")
                    .font(.system(size: 12)).foregroundColor(MP.gray)
                    .frame(maxWidth: .infinity, alignment: .leading)

                TextEditor(text: $text)
                    .font(.system(size: 12, design: .monospaced))
                    .padding(8)
                    .background(MP.fieldBg)
                    .cornerRadius(10)
                    .frame(minHeight: 220)

                if !result.isEmpty {
                    Text(result)
                        .font(.system(size: 13))
                        .foregroundColor(MP.title)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                HStack(spacing: 8) {
                    MPButton(title: "从剪贴板填入", style: .soft, small: true) {
                        text = UIPasteboard.general.string ?? ""
                    }
                    MPButton(title: "开始导入", style: .primary, small: true) {
                        if let t = BackupIO.importJSON(text) {
                            result = "导入完成：码库 +\(t.0) 条，遥控器 +\(t.1) 个，分组 +\(t.2) 个"
                        } else {
                            result = "解析失败：不是本应用的备份 JSON"
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(MP.bg)
            .navigationTitle("粘贴导入")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { pm.wrappedValue.dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}