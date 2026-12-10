import SwiftUI

struct RemoteView: View {
    @ObservedObject private var remotes = RemoteStore.shared
    @ObservedObject private var store = CodeStore.shared
    @ObservedObject private var ble = BLEManager.shared

    @State private var group: String? = nil
    @State private var showNew = false
    @State private var newGroupName = ""
    @State private var showGroupAlert = false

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
                                MPCard {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(r.name).font(.system(size: 16, weight: .semibold)).foregroundColor(MP.title)
                                            Text("\(r.group) · \(r.codes.count) 条信号")
                                                .font(.system(size: 12)).foregroundColor(MP.gray)
                                        }
                                        Spacer()
                                        Button("删除") { remotes.remove(r) }
                                            .font(.system(size: 13)).foregroundColor(MP.red)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showNew) { NewRemoteView() }
        .alert("新建分组", isPresented: $showGroupAlert) {
            TextField("分组名称", text: $newGroupName)
            Button("取消", role: .cancel) { newGroupName = "" }
            Button("创建") {
                remotes.addGroup(newGroupName)
                newGroupName = ""
            }
        }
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
                                .background(MP.card).cornerRadius(8)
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
                                .background(MP.card).cornerRadius(8)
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

                    if rows.isEmpty {
                        MPCard {
                            Text(src == 0 ? "暂无手机信号数据。" : "暂无设备信号数据。")
                                .font(.system(size: 15)).foregroundColor(MP.gray)
                                .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, 16)
                        }
                    } else {
                        VStack(spacing: 8) {
                            ForEach(rows) { row in
                                Button { toggle(row.code) } label: {
                                    MPCard {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(row.code)
                                                    .font(.system(size: 16, weight: .semibold, design: .monospaced))
                                                    .foregroundColor(MP.navy)
                                                Text(row.sub).font(.system(size: 12)).foregroundColor(MP.gray)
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
                        remotes.add(Remote(name: name.trimmingCharacters(in: .whitespaces),
                                           group: group, codes: Array(picked)))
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
    }

    struct SignalRow: Identifiable {
        var id: String { code }
        let code: String
        let sub: String
    }

    private var rows: [SignalRow] {
        var out: [SignalRow] = []
        if src == 0 {
            for c in store.items {
                let code = c.addr ?? c.code
                if !search.isEmpty && !code.contains(search.uppercased()) { continue }
                out.append(SignalRow(code: code, sub: "\(c.proto) · \(c.freq)M · \(c.width)us"))
            }
        } else {
            for r in ble.deviceRecords {
                if !search.isEmpty && !r.codeStr.contains(search.uppercased()) { continue }
                out.append(SignalRow(code: r.codeStr, sub: "设备组\(r.index) · \(r.chipLabel) · \(r.freq)M"))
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
