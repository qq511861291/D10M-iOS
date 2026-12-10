import SwiftUI

struct SettingsView: View {
    @ObservedObject private var ble = BLEManager.shared
    @ObservedObject private var store = CodeStore.shared

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("连接")) {
                    Toggle("自动握手", isOn: $ble.autoHandshake)
                    Text(ble.status).font(.caption).foregroundColor(.secondary)
                }

                Section(header: Text("设备")) {
                    HStack {
                        Text("电量")
                        Spacer()
                        Text(ble.battery.map { "\($0)%" } ?? "--").foregroundColor(.secondary)
                    }
                    HStack {
                        Text("设备号")
                        Spacer()
                        Text(ble.mac.isEmpty ? "--" : ble.mac)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                    Button("读状态") { ble.sendHex("DD010D") }
                    Button("息屏") { ble.sendHex("DD0114") }
                    Button("关机") { ble.sendHex("DD0115") }
                }

                Section(header: Text("码库")) {
                    HStack {
                        Text("手机已存")
                        Spacer()
                        Text("\(store.items.count) 条").foregroundColor(.secondary)
                    }
                    Button("清空手机码库") { store.clear() }
                }

                Section(header: Text("关于")) {
                    Text("D10M 工具 · iOS 移植版").font(.footnote)
                    Text("指令帧均由安卓原版反编译还原：DD05A1 开始接收、DD0102 停止接收、DD0CA3 扫描、DD0CA2 发射、DD0C06 保存该组、DD0105 扫描停、DD01D6 存码列表。")
                        .font(.caption2).foregroundColor(.secondary)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(.stack)
    }
}