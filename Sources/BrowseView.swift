import SwiftUI
import UIKit

struct DetailItem: Identifiable {
    let id = UUID()
    var title: String
    var chipLabel: String
    var freq: String
    var period: Int
    var codeStr: String
    var keyStr: String
    var rawHex: String
    var recordHex: String?
    var deviceIndex: Int?
    var savedId: UUID? = nil
}

struct BrowseView: View {
    @ObservedObject private var ble = BLEManager.shared
    @ObservedObject private var store = CodeStore.shared

    @State private var tab = 0
    @State private var search = ""
    @State private var detail: DetailItem?

    private let tabs = ["设备数据", "手机数据", "遥控器管理"]

    private var filteredPhone: [SavedCode] {
        if search.isEmpty { return store.items }
        let s = search.uppercased()
        return store.items.filter {
            $0.code.uppercased().contains(s) || $0.freq.contains(s)
                || $0.proto.uppercased().contains(s) || ($0.keys ?? "").contains(s)
        }
    }

    private var filteredDevice: [BLEManager.DeviceRecord] {
        if search.isEmpty { return ble.deviceRecords }
        let s = search.uppercased()
        return ble.deviceRecords.filter {
            $0.codeStr.contains(s) || $0.freq.contains(s) || $0.chipLabel.contains(s)
        }
    }

    private var segBar: some View {
        HStack(spacing: 0) {
            ForEach(tabs.indices, id: \.self) { i in
                Button { tab = i } label: {
                    Text("\(tabs[i]) \(countOf(i))")
                        .font(.system(size: 14, weight: tab == i ? .semibold : .regular))
                        .foregroundColor(tab == i ? MP.blue : MP.gray)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(tab == i ? MP.card : Color.clear)
                        .cornerRadius(8)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(MP.fieldBg)
        .cornerRadius(10)
    }

    private func countOf(_ i: Int) -> Int {
        if i == 0 { return ble.deviceRecords.count }
        if i == 1 { return store.items.count }
        return RemoteStore.shared.items.count
    }

    private func chipButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14))
                .foregroundColor(MP.blue)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(MP.fieldBg).cornerRadius(8)
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                segBar

                if tab == 0 {
                    deviceTab
                } else if tab == 1 {
                    phoneTab
                } else {
                    RemoteView()
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .background(MP.bg)
            .navigationTitle("浏览数据")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if ble.isConnected && ble.deviceRecords.isEmpty { ble.syncDeviceRecords() }
            }
            .onChange(of: tab) { t in
                if t == 0 && ble.isConnected && ble.deviceRecords.isEmpty { ble.syncDeviceRecords() }
            }
            .onChange(of: ble.isConnected) { c in
                if c && tab == 0 && ble.deviceRecords.isEmpty { ble.syncDeviceRecords() }
            }
            .sheet(item: $detail) { d in
                DetailSheet(item: d)
            }
        }
        .navigationViewStyle(.stack)
    }

    /// 键值小标签：上面灰字「键值」，下面符号 0/1/F/H
    @ViewBuilder
    private func keyBadge(_ raw: String?) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text("键值").font(.system(size: 10)).foregroundColor(MP.gray)
            Text(keyDisplay(raw))
                .font(.system(size: 17, weight: .semibold, design: .monospaced))
                .foregroundColor(MP.green)
        }
    }

    /// 设备记录里存的是索引（0/1/2/3），统一转成符号 0/1/F/H
    private func keyDisplay(_ raw: String?) -> String {
        guard let r = raw, !r.isEmpty else { return "----" }
        if r.contains("F") || r.contains("H") { return r }
        let map = CmdTable.keySymbols
        var out = ""
        for ch in r {
            if let d = Int(String(ch)), d >= 0, d < map.count { out += map[d] }
            else { out += String(ch) }
        }
        return out
    }

    // MARK: - 设备数据
    private var deviceTab: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Text(ble.isConnected ? "已连接设备" : "未连接设备")
                    .font(.system(size: 15)).foregroundColor(MP.gray)
                Spacer()
                chipButton(ble.syncing ? "同步中…" : "同步设备") { ble.syncDeviceRecords() }
                chipButton("批量处理") { ble.syncDeviceRecords() }
            }

            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 13)).foregroundColor(MP.gray)
                    TextField("搜索设备记录", text: $search).font(.system(size: 15))
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(MP.card).cornerRadius(9)
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(MP.line, lineWidth: 0.8))
                chipButton("去重") { store.dedupe() }
            }

            if filteredDevice.isEmpty {
                MPCard {
                    Text(ble.isConnected ? "点「同步设备」把设备里的记录读出来" : "连接设备后可同步数据。")
                        .font(.system(size: 15)).foregroundColor(MP.gray)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 18)
                }
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(filteredDevice) { r in
                            Button {
                                detail = DetailItem(title: "设备组\(r.index)", chipLabel: r.chipLabel,
                                                    freq: r.freq, period: r.period, codeStr: r.codeStr,
                                                    keyStr: r.keyStr, rawHex: r.hex,
                                                    recordHex: r.hex, deviceIndex: r.index)
                            } label: {
                                MPCard {
                                    HStack {
                                        Text("设备数据 #\(r.index)")
                                            .font(.system(size: 16, weight: .semibold)).foregroundColor(MP.title)
                                        Spacer()
                                    }
                                    HStack {
                                        Text(r.codeStr)
                                            .font(.system(size: 19, weight: .bold, design: .monospaced))
                                            .foregroundColor(Color(red: 0.66, green: 0.09, blue: 0.25))
                                        Spacer()
                                        keyBadge(r.keyStr)
                                    }
                                    HStack {
                                        Text("组:\(r.index) · 计数:\(r.count)")
                                            .font(.system(size: 12)).foregroundColor(MP.gray)
                                        Spacer()
                                        Text("\(r.chipLabel) · \(r.freq)M · \(r.period)us")
                                            .font(.system(size: 12)).foregroundColor(MP.blue)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.bottom, 20)
                }
            }
        }
    }

    // MARK: - 手机数据
    private var phoneTab: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 13)).foregroundColor(MP.gray)
                    TextField("搜索码值/频率/芯片", text: $search).font(.system(size: 15))
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(MP.card).cornerRadius(9)
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(MP.line, lineWidth: 0.8))
                chipButton("去重") { store.dedupe() }
            }

            if filteredPhone.isEmpty {
                MPCard {
                    Text("暂无手机信号数据，嗅探页收到的码会自动存这里。")
                        .font(.system(size: 15)).foregroundColor(MP.gray)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 18)
                }
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(filteredPhone) { c in
                            Button {
                                detail = DetailItem(title: c.note.isEmpty ? "手机数据" : c.note,
                                                    chipLabel: c.proto, freq: c.freq, period: c.width,
                                                    codeStr: c.addr ?? c.code, keyStr: c.keys ?? "----",
                                                    rawHex: c.recordHex ?? c.code,
                                                    recordHex: c.recordHex, deviceIndex: nil, savedId: c.id)
                            } label: {
                                MPCard {
                                    if !c.note.isEmpty {
                                        HStack {
                                            Text(c.note)
                                                .font(.system(size: 20, weight: .bold))
                                                .foregroundColor(MP.title)
                                                .lineLimit(2)
                                            Spacer()
                                        }
                                    }
                                    HStack {
                                        Text(c.addr ?? c.code)
                                            .font(.system(size: 19, weight: .bold, design: .monospaced))
                                            .foregroundColor(Color(red: 0.66, green: 0.09, blue: 0.25))
                                        Spacer()
                                        keyBadge(c.keys)
                                    }
                                    HStack(spacing: 6) {
                                        Text("\(c.proto) · \(c.freq)M · \(c.width)us")
                                            .font(.system(size: 12)).foregroundColor(MP.gray)
                                        Spacer()
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.bottom, 20)
                }
            }
        }
    }
}

// MARK: - 详情弹窗
struct DetailSheet: View {
    @ObservedObject private var ble = BLEManager.shared
    @ObservedObject private var store = CodeStore.shared
    @Environment(\.presentationMode) private var pm

    let item: DetailItem
    @State private var keys: [Int] = [1, 1, 1, 1]
    @State private var pendingHex: String = ""
    @State private var showRename = false
    @State private var renameText = ""

    private var chipCode: Int {
        switch item.chipLabel {
        case "2262": return 0
        case "1527": return 1
        default: return 2
        }
    }

    private var keyStr: String { keys.map { CmdTable.keySymbols[$0] }.joined() }

    var body: some View {
        ZStack {
            MP.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top) {
                        Text(item.title).font(.system(size: 22, weight: .bold)).foregroundColor(MP.title)
                        Spacer()
                        Button { pm.wrappedValue.dismiss() } label: {
                            Image(systemName: "xmark").font(.system(size: 16, weight: .medium))
                                .foregroundColor(MP.gray)
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 8) {
                        Text("\(item.chipLabel) · \(item.freq)M · \(item.period)us")
                            .font(.system(size: 15)).foregroundColor(MP.gray)
                        MPPill(text: ble.isConnected ? "设备已连接" : "设备未连接",
                               color: ble.isConnected ? MP.green : MP.gray)
                    }

                    HStack {
                        Text(item.codeStr)
                            .font(.system(size: 26, weight: .bold, design: .monospaced))
                            .foregroundColor(Color(red: 0.66, green: 0.09, blue: 0.25))
                        Spacer()
                        Text(keyStr)
                            .font(.system(size: 22, weight: .bold, design: .monospaced))
                            .foregroundColor(MP.green)
                    }

                    if let sid = item.savedId {
                        HStack(spacing: 8) {
                            MPButton(title: "改名字", style: .soft, small: true) {
                                renameText = item.title
                                showRename = true
                            }
                            Text(item.title)
                                .font(.system(size: 17, weight: .medium)).foregroundColor(MP.title)
                                .lineLimit(1)
                        }
                    }

                    HStack(spacing: 8) {
                        MPButton(title: "存入手机", style: .soft, small: true) {
                            _ = store.add(SavedCode(group: item.deviceIndex ?? 0, freq: item.freq,
                                                    proto: item.chipLabel, width: item.period,
                                                    code: item.codeStr, recordHex: item.recordHex,
                                                    keys: keyStr, addr: item.codeStr))
                        }
                        MPButton(title: "删除数据", style: .danger, small: true) {
                            if let i = item.deviceIndex { ble.deleteDeviceRecord(at: i) }
                            pm.wrappedValue.dismiss()
                        }
                        MPButton(title: "转为1527", style: .soft, small: true) {
                            let hex = converted1527()
                            if let b = hexBytes(hex) {
                                let codeStr = CmdTable.recvCode(chip: 1, Int(b[3]), Int(b[4]), Int(b[5]))
                                _ = store.add(SavedCode(group: 0, freq: item.freq, proto: "1527",
                                                        width: item.period, code: codeStr,
                                                        note: "由 \(item.codeStr) 转为1527",
                                                        recordHex: hex, keys: keyStr, addr: codeStr))
                                ble.append(.sys, "转为1527 已存入手机：\(codeStr)")
                            }
                        }
                        MPButton(title: "发射该码", style: .primary, small: true) {
                            var hex = pendingHex.isEmpty ? (item.recordHex ?? "") : pendingHex
                            if hex.count < 22,
                               let b = CmdTable.record11(freq: item.freq, chipCode: chipCode,
                                                         period: item.period, codeStr: item.codeStr, keys: keys) {
                                hex = b.map { String(format: "%02X", $0) }.joined()
                            }
                            ble.transmit(recordHex: hex)
                            for i in 1..<3 {
                                DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.4) {
                                    ble.transmit(recordHex: hex)
                                }
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        MPButton(title: "改用扫描帧发射", style: .soft, small: true) {
                            if let b = hexBytes(pendingHex.isEmpty ? item.recordHex : pendingHex) {
                                ble.transmitAsScan(b)
                            } else if let b = CmdTable.record11(freq: item.freq, chipCode: chipCode,
                                                               period: item.period, codeStr: item.codeStr,
                                                               keys: keys) {
                                ble.transmitAsScan(b)
                            } else {
                                ble.append(.sys, "这条数据缺参数，拼不出记录")
                            }
                        }
                        MPButton(title: "复制待发帧", style: .soft, small: true) {
                            UIPasteboard.general.string = "DD0CA4" + (pendingHex.isEmpty ? (item.recordHex ?? "") : pendingHex)
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("四键（点按翻转 0/1，2262 长按切 F）")
                            .font(.system(size: 14)).foregroundColor(MP.gray)
                        HStack(spacing: 8) {
                            ForEach(0..<4, id: \.self) { i in
                                Button {
                                    keys[i] = keys[i] == 0 ? 1 : 0
                                    rebuild()
                                } label: {
                                    VStack(spacing: 2) {
                                        Text(CmdTable.keySymbols[keys[i]])
                                            .font(.system(size: 20, weight: .bold))
                                        Text("K\(i + 1)").font(.system(size: 12))
                                    }
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                                    .background(keys[i] == 0 ? MP.gray : MP.blue)
                                    .cornerRadius(9)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Text("待发帧: \(pendingHex.isEmpty ? "DD0CA4" + (item.recordHex ?? "") : "DD0CA4" + pendingHex)")
                            .font(.system(size: 11, design: .monospaced)).foregroundColor(MP.gray)
                    }
                    .padding(12)
                    .background(MP.card).cornerRadius(10)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(MP.line, lineWidth: 0.6))
                }
                .padding(18)
            }
        }
        .onAppear {
            keys = item.keyStr.compactMap { ch -> Int? in
                switch ch {
                case "0": return 0
                case "1": return 1
                case "F": return 2
                case "H": return 3
                default: return nil
                }
            }
            if keys.count < 4 { keys = [1, 1, 1, 1] }
            pendingHex = item.recordHex ?? ""
        }
        .alert("给这条数据改名", isPresented: $showRename) {
            TextField("名称", text: $renameText)
            Button("取消", role: .cancel) {}
            Button("保存") {
                if let sid = item.savedId {
                    store.rename(id: sid, to: renameText.isEmpty ? "手机数据" : renameText)
                    ble.append(.sys, "已改名：\(renameText.isEmpty ? "手机数据" : renameText)")
                }
            }
        } message: {
            Text("名字会显示在列表和详情标题上")
        }
    }

    /// 按当前四键重建 11 字节记录（第 6 字节低 4 位是按键）
    private func rebuild() {
        guard var bytes = hexBytes(item.recordHex) else { return }
        let bits = (keys[0] == 1 ? 8 : 0) | (keys[1] == 1 ? 4 : 0) | (keys[2] == 1 ? 2 : 0) | (keys[3] == 1 ? 1 : 0)
        if bytes.count >= 6 {
            bytes[5] = (bytes[5] & 0xF0) | UInt8(bits & 0xF)
        }
        pendingHex = bytes.map { String(format: "%02X", $0) }.joined()
    }

    /// 把当前码转成 1527 的 11 字节记录
    private func converted1527() -> String {
        let count = max(1, item.recordHex.flatMap { hexBytes($0) }.map {
            CmdTable.recvCount(chip: chipCode, Int($0[3]), Int($0[4]), Int($0[5]))
        } ?? 1)
        let v = (count - 1) << 4 | (keys[0] == 1 ? 8 : 0) | (keys[1] == 1 ? 4 : 0) | (keys[2] == 1 ? 2 : 0) | (keys[3] == 1 ? 1 : 0)
        var bytes: [UInt8] = [9, UInt8(min(255, max(10, item.period))), 1,
                              UInt8((v >> 12) & 0xFF), UInt8((v >> 4) & 0xFF), UInt8(((v & 0xF) << 4) | 0x0F),
                              0xFF, 0xFF, 0xFF, 0xFF, 0xFF]
        bytes = bytes.map { $0 }
        return bytes.map { String(format: "%02X", $0) }.joined()
    }

    private func hexBytes(_ hex: String?) -> [UInt8]? {
        guard let hex = hex, hex.count >= 22 else { return nil }
        var out: [UInt8] = []
        var i = hex.startIndex
        while i < hex.endIndex {
            let j = hex.index(i, offsetBy: 2, limitedBy: hex.endIndex) ?? hex.endIndex
            if let b = UInt8(hex[i..<j], radix: 16) { out.append(b) }
            i = j
        }
        return out.count >= 11 ? Array(out.prefix(11)) : nil
    }
}
