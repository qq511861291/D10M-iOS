import SwiftUI
import UIKit

struct BrowseView: View {
    @ObservedObject private var ble = BLEManager.shared
    @ObservedObject private var store = CodeStore.shared

    @State private var tab = 0
    @State private var search = ""

    private var filtered: [SavedCode] {
        if search.isEmpty { return store.items }
        let s = search.uppercased()
        return store.items.filter {
            $0.code.contains(s) || $0.freq.contains(s) || $0.proto.uppercased().contains(s)
                || ($0.keys ?? "").contains(s)
        }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                Picker("", selection: $tab) {
                    Text("设备数据").tag(0)
                    Text("手机数据 \(store.items.count)").tag(1)
                    Text("遥控器管理").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)

                if tab == 1 {
                    phoneData
                } else if tab == 0 {
                    deviceData
                } else {
                    remoteManage
                }
            }
            .navigationTitle("浏览数据")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(.stack)
    }

    private var phoneData: some View {
        VStack(spacing: 8) {
            HStack {
                TextField("搜索码值/频率/芯片/键值", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13))
                Button("清空") { store.clear() }
                    .font(.caption)
                    .foregroundColor(.red)
            }
            .padding(.horizontal)

            if filtered.isEmpty {
                Spacer()
                Text("暂无码库记录。嗅探页接收到的码会自动存到这里。")
                    .font(.footnote).foregroundColor(.secondary)
                Spacer()
            } else {
                List {
                    ForEach(filtered) { c in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(c.addr ?? c.code)
                                .font(.system(size: 16, weight: .medium, design: .monospaced))
                            Text("\(c.freq)M · \(c.proto) · \(c.width)us · K\(c.keys ?? "----")")
                                .font(.caption2).foregroundColor(.secondary)
                            HStack(spacing: 8) {
                                Button("发射") {
                                    guard let hex = c.recordHex else { return }
                                    ble.sendHex("DD0CA4" + hex)
                                }
                                .font(.caption)
                                .buttonStyle(.bordered)
                                .disabled(c.recordHex == nil || !ble.isConnected)
                                Button("复制") { UIPasteboard.general.string = c.code }
                                    .font(.caption)
                                    .buttonStyle(.bordered)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .onDelete { idx in
                        for i in idx { store.remove(filtered[i]) }
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private var deviceData: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("设备内记录").font(.caption).foregroundColor(.secondary)
                Spacer()
                Button("读总数 DD010C") { ble.sendHex("DD010C") }
                    .font(.caption)
                    .disabled(!ble.isConnected)
                Button("读全部 DD0109") { ble.sendHex("DD0109") }
                    .font(.caption)
                    .disabled(!ble.isConnected)
            }
            .padding(.horizontal)

            Text("设备回的记录是「DD + 11 字节」，频率/周期/芯片/码值/键值会解析后自动进码库。删除用 DD020B+组号。")
                .font(.footnote).foregroundColor(.secondary)
                .padding(.horizontal)

            if !ble.lastRecord.isEmpty {
                Text(ble.lastRecord)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.green)
                    .padding(.horizontal)
            }

            Divider()
            LogListView()
        }
    }

    private var remoteManage: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("遥控器管理").font(.subheadline)
            Text("从设备读出记录后，可在「手机数据」里发射或删除；重命名/分组仅本机生效。")
                .font(.footnote).foregroundColor(.secondary)
            HStack(spacing: 8) {
                Button("读取设备码列表") { ble.sendHex("DD0109") }
                    .buttonStyle(.bordered)
                    .disabled(!ble.isConnected)
                Button("发射第 1 组") { ble.sendHex("DD0CA4" + defaultRecord) }
                    .buttonStyle(.bordered)
                    .disabled(!ble.isConnected)
            }
            Divider()
            LogListView()
        }
        .padding(.horizontal)
    }

    /// 参考版默认 11 字节记录：433M / 90us / 1527 / 095A00FFFF0C
    private var defaultRecord: String { "095A00FFFF0CFFFFFFFFFF" }
}