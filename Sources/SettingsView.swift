import SwiftUI

struct SettingsView: View {
    @State private var rawHex = ""
    @ObservedObject private var ble = BLEManager.shared
    @ObservedObject private var store = CodeStore.shared

    @AppStorage("pref.doubleTapFire") private var doubleTapFire = false
    @AppStorage("pref.autoSleep") private var autoSleep = false
    @AppStorage("pref.vibrateRx") private var vibrateRx = true
    @AppStorage("pref.keyHaptic") private var keyHaptic = false
    @AppStorage("pref.darkMode") private var darkMode = false
    @AppStorage("autoHandshake") private var autoHandshake = true

    @State private var showProtocol = false

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 12) {
                    MPCard {
                        HStack {
                            Text(ble.isConnected ? "已连接 \(ble.connectedName)" : "设备未连接")
                                .font(.system(size: 15)).foregroundColor(ble.isConnected ? MP.title : MP.gray)
                            Spacer()
                            Button {
                                ble.sendHex("DD0114")
                            } label: {
                                Text("关闭设备屏幕")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 14).padding(.vertical, 9)
                                    .background(ble.isConnected ? MP.blue : MP.blue.opacity(0.45))
                                    .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    MPSectionLabel(text: "交互偏好")
                    MPCard {
                        MPToggleLine(title: "双击数据快捷发射该码", isOn: $doubleTapFire)
                        Divider().background(MP.line)
                        MPToggleLine(title: "连接后自动熄屏", isOn: $autoSleep)
                        Divider().background(MP.line)
                        MPToggleLine(title: "接收数据时震动提示", isOn: $vibrateRx)
                        Divider().background(MP.line)
                        MPToggleLine(title: "四键按键震动反馈", isOn: $keyHaptic)
                        Divider().background(MP.line)
                        MPToggleLine(title: "夜间深色模式", isOn: $darkMode)
                    }

                    MPSectionLabel(text: "协议配置")
                    MPCard {
                        Text("芯片字节：2262=00、1527=01（与小程序一致，已取消互换）")
                            .font(.system(size: 12)).foregroundColor(MP.gray)
                            .font(.system(size: 15))
                        Divider().background(MP.line)
                        MPRow(label: "已配置指令", value: "\(CmdTable.common.count) / 32 条", valueColor: MP.title)
                        Divider().background(MP.line)
                        MPRow(label: "BLE 通道", value: ble.isConnected ? "FFE1 已就绪" : "未连接",
                              valueColor: ble.isConnected ? MP.green : MP.gray)
                        Divider().background(MP.line)
                        Text(ble.mac.isEmpty ? "设备号 --" : "设备号 \(ble.mac)")
                            .font(.system(size: 12, design: .monospaced)).foregroundColor(MP.gray)
                            .padding(.vertical, 8)
                        Text("写入方式 \(ble.writeModeText)")
                            .font(.system(size: 12, design: .monospaced)).foregroundColor(MP.gray)
                        HStack(spacing: 8) {
                            MPButton(title: "发测试帧", style: .soft) {
                                ble.sendHex("DD0CA3000002005A010008000001")
                            }
                            MPButton(title: "打开协议配置", style: .primary) { showProtocol = true }
                            MPButton(title: "恢复默认协议", style: .danger) {
                                autoHandshake = true
                                ble.clearLogs()
                            }
                        }
                    }

                    MPSectionLabel(text: "原始指令")
                    MPCard {
                        Text("把小程序「待发帧」里的整串 HEX 粘进来直接发，用来对照到底差在哪一位")
                            .font(.system(size: 12)).foregroundColor(MP.gray)
                        HStack(spacing: 8) {
                            TextField("DD0CA30000...", text: $rawHex)
                                .font(.system(size: 14, design: .monospaced))
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .padding(.horizontal, 10).padding(.vertical, 8)
                                .background(MP.fieldBg).cornerRadius(8)
                            MPButton(title: "发送", style: .primary, small: true) {
                                let h = rawHex.replacingOccurrences(of: " ", with: "")
                                if h.count >= 2, h.count % 2 == 0 {
                                    ble.sendHex(h)
                                    ble.append(.sys, "原始指令 \(h)")
                                } else {
                                    ble.append(.sys, "十六进制不合法：\(rawHex)")
                                }
                            }
                        }
                    }

                    MPSectionLabel(text: "数据管理")
                    MPCard {
                        Text("手机 \(store.items.count) 条 · 已同步设备 \(store.items.count) 条")
                            .font(.system(size: 14)).foregroundColor(MP.gray)
                        HStack(spacing: 8) {
                            MPButton(title: "导出到聊天", style: .soft) { copyBackup() }
                            MPButton(title: "从文件导入", style: .soft) { ble.sendHex("DD0109") }
                        }
                        HStack(spacing: 8) {
                            MPButton(title: "复制备份", style: .soft) { copyBackup() }
                            MPButton(title: "粘贴导入", style: .soft) { ble.sendHex("DD010C") }
                        }
                        Text("备份内容是一段 JSON，贴到微信里就能保存到文件。")
                            .font(.system(size: 12)).foregroundColor(MP.gray)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .background(MP.bg)
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showProtocol) { ProtocolSheet() }
        }
        .navigationViewStyle(.stack)
    }

    private func copyBackup() {
        let rows = store.items.map { "\($0.proto)|\($0.freq)|\($0.code)|\($0.keys ?? "")" }
        UIPasteboard.general.string = rows.joined(separator: "\n")
    }
}

struct ProtocolSheet: View {
    @ObservedObject private var ble = BLEManager.shared
    @Environment(\.presentationMode) private var pm

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(CmdTable.common, id: \.hex) { c in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.title).font(.system(size: 15)).foregroundColor(MP.title)
                                Text(c.hex).font(.system(size: 11, design: .monospaced)).foregroundColor(MP.gray)
                            }
                            Spacer()
                            Button("发送") { ble.sendHex(c.hex) }
                                .font(.system(size: 14)).foregroundColor(MP.blue)
                        }
                        .padding(12)
                        .background(MP.card)
                        .cornerRadius(10)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(MP.line, lineWidth: 0.6))
                    }
                }
                .padding(12)
            }
            .background(MP.bg)
            .navigationTitle("协议配置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { pm.wrappedValue.dismiss() }
                }
            }
        }
    }
}
