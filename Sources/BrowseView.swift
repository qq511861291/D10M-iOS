import SwiftUI
import UIKit

struct BrowseView: View {
    @ObservedObject private var ble = BLEManager.shared
    @ObservedObject private var store = CodeStore.shared

    @State private var tab = 0
    @State private var search = ""

    private var filtered: [SavedCode] {
        if search.isEmpty { return store.items }
        return store.items.filter {
            $0.code.contains(search.uppercased()) || $0.freq.contains(search) || $0.proto.contains(search)
        }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                Picker("", selection: $tab) {
                    Text("设备数据 0").tag(0)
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
                TextField("搜索码值/频率/协议", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13))
                Button("清空") { store.clear() }
                    .font(.caption)
            }
            .padding(.horizontal)

            if filtered.isEmpty {
                Spacer()
                Text("暂无手机数据，接收到的码会自动存到这里。")
                    .font(.footnote).foregroundColor(.secondary)
                Spacer()
            } else {
                List {
                    ForEach(filtered) { c in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(c.code)
                                .font(.system(size: 14, weight: .medium, design: .monospaced))
                            Text("\(c.freq)M · \(c.proto) · \(c.width)us · 第\(c.group)组")
                                .font(.caption2).foregroundColor(.secondary)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { UIPasteboard.general.string = c.code }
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
                Text("已连接设备").font(.caption).foregroundColor(.secondary)
                Spacer()
                Button("同步设备") { ble.sendHex("DD01D6") }
                    .font(.caption)
                    .disabled(!ble.isConnected)
            }
            .padding(.horizontal)

            HStack {
                TextField("搜索设备记录", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13))
                Button("去重") { }
                    .font(.caption)
            }
            .padding(.horizontal)

            Text("点「同步设备」拉取设备内已存的码（DD01D6）。")
                .font(.footnote).foregroundColor(.secondary)
                .padding(.horizontal)

            Divider()
            LogListView()
        }
    }

    private var remoteManage: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("遥控器管理").font(.subheadline)
            Text("读出设备内码 → 改名/分组/删除。当前版本只支持读取（DD01D6），删除与改名等读出回包格式确认后再补。")
                .font(.footnote).foregroundColor(.secondary)
            Button("读取设备码列表") { ble.sendHex("DD01D6") }
                .buttonStyle(.bordered)
                .disabled(!ble.isConnected)
            Divider()
            LogListView()
        }
        .padding(.horizontal)
    }
}