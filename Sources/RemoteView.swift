import SwiftUI

// MARK: - 通用小工具

enum CodeKit {
    static func chipCode(_ proto: String) -> Int {
        switch proto {
        case "2262": return 0
        case "1527": return 1
        default: return 2
        }
    }

    static func parseKeys(_ text: String?) -> [Int] {
        let t = text ?? "1000"
        var out: [Int] = []
        for ch in t.prefix(4) {
            switch ch {
            case "1": out.append(1)
            case "F": out.append(2)
            case "H": out.append(3)
            default: out.append(0)
            }
        }
        while out.count < 4 { out.append(0) }
        return out
    }

    static func hex(_ b: [UInt8]) -> String {
        b.map { String(format: "%02X", $0) }.joined()
    }

    /// 从手机码库里的一条，拼出 11 字节记录
    static func recordHex(from c: SavedCode) -> String {
        if let h = c.recordHex, h.count >= 22 { return String(h.prefix(22)) }
        if let b = CmdTable.record11(freq: c.freq, chipCode: chipCode(c.proto),
                                     period: c.width, codeStr: c.code,
                                     keys: parseKeys(c.keys)) {
            return hex(b)
        }
        return ""
    }
}

// MARK: - 遥控器列表

struct RemoteView: View {
    @ObservedObject private var remotes = RemoteStore.shared
    @ObservedObject private var store = CodeStore.shared
    @ObservedObject private var ble = BLEManager.shared

    @State private var group: String? = nil
    @State private var showNew = false
    @State private var newGroupName = ""
    @State private var showGroupAlert = false
    @State private var opened: Remote? = nil

    private var list: [Remote] { remotes.list(group: group) }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("遥控器").font(.system(size: 19, weight: .bold)).foregroundColor(MP.title)
                Spacer()
                Button { showNew = true } label: {
                    Text("+ 新建遥控器")
                        .font(.system(size: 14, weight: .medium)).foregroundColor(.white)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(MP.blue).cornerRadius(8)
                }
                .buttonStyle(.plain)
            }

            HStack(alignment: .top, spacing: 10) {
                VStack(spacing: 0) {
                    groupRow("全部遥控器", remotes.items.count, nil)
                    Rectangle().fill(MP.line).frame(height: 0.6)
                    groupRow("未分组", remotes.count(in: "未分组"), "未分组")
                    ForEach(remotes.groups, id: \.self) { g in
                        Rectangle().fill(MP.line).frame(height: 0.6)
                        groupRow(g, remotes.count(in: g), g)
                    }
                    Rectangle().fill(MP.line).frame(height: 0.6)
                    Button { showGroupAlert = true } label: {
                        Text("+ 新建分组")
                            .font(.system(size: 14)).foregroundColor(MP.blue)
                            .frame(maxWidth: .infinity).padding(.vertical, 11)
                    }
                    .buttonStyle(.plain)
                }
                .frame(width: 120)
                .background(MP.fieldBg)
                .cornerRadius(10)

                if list.isEmpty {
                    MPCard {
                        Text("暂无遥控器，点击「新建遥控器」添加。")
                            .font(.system(size: 15)).foregroundColor(MP.gray)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 16)
                    }
                } else {
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(list) { r in
                                Button { opened = r } label: {
                                    MPCard {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(r.name).font(.system(size: 16, weight: .semibold)).foregroundColor(MP.title)
                                                Text("\(r.group) · \(keyCount(r)) 个按键")
                                                    .font(.system(size: 12)).foregroundColor(MP.gray)
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundColor(MP.gray)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showNew) { NewRemoteView() }
        .sheet(item: $opened) { r in
            RemoteDetailSheet(remote: r)
        }
        .alert("新建分组", isPresented: $showGroupAlert) {
            TextField("分组名称", text: $newGroupName)
            Button("取消", role: .cancel) { newGroupName = "" }
            Button("创建") {
                remotes.addGroup(newGroupName)
                newGroupName = ""
            }
        }
    }

    private func keyCount(_ r: Remote) -> Int {
        r.keyItems?.count ?? r.codes.count
    }

    private func groupRow(_ title: String, _ count: Int, _ g: String?) -> some View {
        Button { group = g } label: {
            HStack {
                Text(title).font(.system(size: 14, weight: group == g ? .semibold : .regular))
                    .foregroundColor(group == g ? MP.blue : MP.title)
                Spacer()
                Text("\(count)").font(.system(size: 13)).foregroundColor(MP.gray)
            }
            .padding(.horizontal, 10).padding(.vertical, 10)
            .background(group == g ? MP.card : Color.clear)
            .cornerRadius(8)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 遥控器详情（点按键就发射）

struct RemoteDetailSheet: View {
    let remote: Remote

    @ObservedObject private var ble = BLEManager.shared
    @ObservedObject private var store = CodeStore.shared
    @ObservedObject private var remotes = RemoteStore.shared
    @Environment(\.presentationMode) private var pm

    @State private var showRename = false
    @State private var nameText = ""
    @State private var flash: String? = nil

    private var keys: [RemoteKey] {
        if let k = remote.keyItems, !k.isEmpty { return k }
        // 老数据：只存了码字符串，发的时候用码库/设备记录回查
        return remote.codes.enumerated().map { i, code in
            RemoteKey(label: "按键 \(i + 1)", code: code)
        }
    }

    private let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(remote.name)
                        .font(.system(size: 22, weight: .bold)).foregroundColor(MP.title)
                    HStack(spacing: 6) {
                        Text("\(keys.count) 个按键")
                            .font(.system(size: 13)).foregroundColor(MP.gray)
                        Text(ble.isConnected ? "设备已连接" : "设备未连接")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(ble.isConnected ? MP.green : MP.gray)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background((ble.isConnected ? MP.green : MP.gray).opacity(0.13))
                            .cornerRadius(6)
                    }
                }
                Spacer()
                Button {
                    nameText = remote.name
                    showRename = true
                } label: {
                    Text("编辑").font(.system(size: 14, weight: .medium)).foregroundColor(MP.blue)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(MP.fieldBg).cornerRadius(8)
                }
                .buttonStyle(.plain)
                Button { pm.wrappedValue.dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold)).foregroundColor(MP.gray)
                        .padding(8)
                }
                .buttonStyle(.plain)
            }

            ScrollView {
                LazyVGrid(columns: cols, spacing: 10) {
                    ForEach(keys) { k in
                        Button { fire(k) } label: {
                            VStack(spacing: 3) {
                                Text(k.label)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(MP.navy)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                                if !k.code.isEmpty {
                                    Text(k.code)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(MP.gray)
                                        .lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 8).padding(.vertical, 14)
                            .background(flash == k.label ? MP.blue.opacity(0.22) : MP.fieldBg)
                            .cornerRadius(10)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if let f = flash {
                Text(f).font(.system(size: 12)).foregroundColor(MP.gray)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }

            Text("点一下按键就发一帧（DD0CA4 + 11 字节，单发不重发）。")
                .font(.system(size: 11)).foregroundColor(MP.gray)
                .fixedSize(horizontal: false, vertical: true)

            MPButton(title: "删除这个遥控器", style: .danger, small: true) {
                remotes.remove(remote)
                pm.wrappedValue.dismiss()
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(MP.bg.ignoresSafeArea())
        .alert("重命名", isPresented: $showRename) {
            TextField("遥控器名称", text: $nameText)
            Button("取消", role: .cancel) {}
            Button("保存") { remotes.rename(id: remote.id, to: nameText) }
        }
    }

    private func fire(_ k: RemoteKey) {
        guard ble.isConnected else {
            flash = "设备未连接，先回设备主页连上"
            return
        }
        var hex = k.hex
        if hex.count < 22 { hex = resolveLegacy(k) }
        guard hex.count >= 22 else {
            flash = "这条缺 11 字节记录，去「浏览数据」重发一次该码再建遥控器"
            return
        }
        ble.transmit(recordHex: hex)
        let msg = "已发 \(k.label)  DD0CA4\(hex.prefix(22))"
        flash = msg
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            if flash == msg { flash = nil }
        }
    }

    /// 老遥控器只存了码字符串，用码库/设备记录回查
    private func resolveLegacy(_ k: RemoteKey) -> String {
        if let r = ble.deviceRecords.first(where: { $0.codeStr == k.code }), r.bytes.count >= 11 {
            return r.hex
        }
        if let c = store.items.first(where: { ($0.addr ?? $0.code) == k.code }) {
            return CodeKit.recordHex(from: c)
        }
        return ""
    }
}

// MARK: - 新建遥控器

struct NewRemoteView: View {
    @ObservedObject private var store = CodeStore.shared
    @ObservedObject private var ble = BLEManager.shared
    @ObservedObject private var remotes = RemoteStore.shared
    @Environment(\.presentationMode) private var pm

    @State private var name = ""
    @State private var group = "未分组"
    @State private var src = 0
    @State private var search = ""
    @State private var picked: Set<String> = []

    private var canCreate: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && !picked.isEmpty && picked.count <= 8
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 12) {
                    MPCard {
                        HStack {
                            Text("名称").font(.system(size: 16)).foregroundColor(MP.title).frame(width: 50, alignment: .leading)
                            TextField("输入遥控器名称", text: $name)
                                .font(.system(size: 16))
                                .padding(.horizontal, 12).padding(.vertical, 10)
                                .background(MP.fieldBg).cornerRadius(8)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(MP.fieldBorder, lineWidth: 0.8))
                        }
                        Divider().background(MP.line)
                        HStack {
                            Text("分组").font(.system(size: 16)).foregroundColor(MP.title).frame(width: 50, alignment: .leading)
                            Menu {
                                Button("未分组") { group = "未分组" }
                                ForEach(remotes.groups, id: \.self) { g in
                                    Button(g) { group = g }
                                }
                            } label: {
                                HStack {
                                    Text(group).font(.system(size: 16)).foregroundColor(MP.title)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.system(size: 12)).foregroundColor(MP.gray)
                                }
                                .padding(.horizontal, 12).padding(.vertical, 10)
                                .background(MP.fieldBg).cornerRadius(8)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(MP.fieldBorder, lineWidth: 0.8))
                            }
                        }
                    }

                    HStack {
                        Text("选择信号数据").font(.system(size: 18, weight: .bold)).foregroundColor(MP.title)
                        Spacer()
                        Text("选 1–8 条").font(.system(size: 13)).foregroundColor(MP.gray)
                    }

                    HStack(spacing: 0) {
                        segButton("手机数据", 0)
                        segButton("设备数据", 1)
                    }
                    .padding(4).background(MP.fieldBg).cornerRadius(10)

                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").font(.system(size: 13)).foregroundColor(MP.gray)
                        TextField("搜索信号数据", text: $search).font(.system(size: 15))
                    }
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(MP.card).cornerRadius(9)
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(MP.line, lineWidth: 0.8))

                    if candidates.isEmpty {
                        MPCard {
                            Text(src == 0 ? "暂无手机信号数据。" : "暂无设备信号数据，先去设备主页「读全部记录」。")
                                .font(.system(size: 15)).foregroundColor(MP.gray)
                                .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, 16)
                        }
                    } else {
                        VStack(spacing: 8) {
                            ForEach(candidates) { row in
                                Button { toggle(row.code) } label: {
                                    MPCard {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(row.label)
                                                    .font(.system(size: 15, weight: .semibold))
                                                    .foregroundColor(MP.title)
                                                Text(row.code)
                                                    .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                                    .foregroundColor(MP.navy)
                                                Text("\(row.chip) · \(row.freq)M · \(row.period)us")
                                                    .font(.system(size: 12)).foregroundColor(MP.gray)
                                            }
                                            Spacer()
                                            Image(systemName: picked.contains(row.code) ? "checkmark.circle.fill" : "circle")
                                                .foregroundColor(picked.contains(row.code) ? MP.blue : MP.gray)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Text("已选 \(picked.count) 条").font(.system(size: 14)).foregroundColor(MP.gray)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    MPButton(title: "创建遥控器", style: canCreate ? .primary : .soft) {
                        guard canCreate else { return }
                        let chosen = candidates.filter { picked.contains($0.code) }
                        if chosen.isEmpty {
                            ble.append(.sys, "选中的信号拼不出 11 字节记录，换个来源试试")
                            return
                        }
                        remotes.add(Remote(name: name.trimmingCharacters(in: .whitespaces),
                                           group: group,
                                           codes: chosen.map { $0.code },
                                           keyItems: chosen))
                        pm.wrappedValue.dismiss()
                    }
                    .opacity(canCreate ? 1 : 0.55)
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
            }
            .background(MP.bg)
            .navigationTitle("新建遥控器")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { pm.wrappedValue.dismiss() } label: {
                        Image(systemName: "chevron.left")
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private var candidates: [RemoteKey] {
        var out: [RemoteKey] = []
        if src == 0 {
            var i = 0
            for c in store.items {
                i += 1
                let code = c.addr ?? c.code
                if !search.isEmpty && !code.contains(search.uppercased()) { continue }
                out.append(RemoteKey(label: "手机数据 #\(i)",
                                     code: code,
                                     hex: CodeKit.recordHex(from: c),
                                     chip: c.proto,
                                     freq: c.freq,
                                     period: c.width))
            }
        } else {
            for r in ble.deviceRecords {
                if !search.isEmpty && !r.codeStr.contains(search.uppercased()) { continue }
                out.append(RemoteKey(label: "设备数据 #\(r.index)",
                                     code: r.codeStr,
                                     hex: r.hex,
                                     chip: r.chipLabel,
                                     freq: r.freq,
                                     period: r.period))
            }
        }
        return out
    }

    private func segButton(_ title: String, _ i: Int) -> some View {
        Button { src = i; picked.removeAll() } label: {
            Text(title)
                .font(.system(size: 15, weight: src == i ? .semibold : .regular))
                .foregroundColor(src == i ? MP.blue : MP.gray)
                .frame(maxWidth: .infinity).padding(.vertical, 9)
                .background(src == i ? MP.card : Color.clear).cornerRadius(8)
        }
        .buttonStyle(.plain)
    }

    private func toggle(_ code: String) {
        if picked.contains(code) { picked.remove(code) }
        else if picked.count < 8 { picked.insert(code) }
    }
}