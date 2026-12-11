import SwiftUI

struct SettingsView: View {
    @State private var rawHex = ""
    @ObservedObject private var ble = BLEManager.shared
    @ObservedObject private var store = CodeStore.shared
    @ObservedObject private var remotes = RemoteStore.shared

    @AppStorage("pref.doubleTapFire") private var doubleTapFire = false
    @AppStorage("pref.autoSleep") private var autoSleep = false
    @AppStorage("pref.vibrateRx") private var vibrateRx = true
    @AppStorage("pref.keyHaptic") private var keyHaptic = false
    @AppStorage("pref.darkMode") private var darkMode = false
    @AppStorage("autoHandshake") private var autoHandshake = true
    @AppStorage("pref.showLog") private var showLog = false
    @AppStorage("pref.showQuickCmd") private var showQuickCmd = false

    @State private var showProtocol = false

    // 数据管理
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var showPasteImport = false
    @State private var confirmClear = false
    @State private var exportDoc = BackupDocument(text: "")
    @State private var toast = ""
    @State private var devCount: Int? = nil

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
                        Divider().background(MP.line)
                        MPToggleLine(title: "显示通信日志", isOn: $showLog)
                        Divider().background(MP.line)
                        MPToggleLine(title: "显示常用指令", isOn: $showQuickCmd)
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

                    MPSectionLabel(text: "授权")
                    MPCard {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("本机机器码")
                                    .font(.system(size: 12)).foregroundColor(MP.gray)
                                Text(Activation.machineCode())
                                    .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                    .foregroundColor(MP.navy)
                            }
                            Spacer()
                            Button {
                                UIPasteboard.general.string = Activation.machineCode()
                                showToast("机器码已复制")
                            } label: {
                                Text("复制")
                                    .font(.system(size: 13, weight: .medium)).foregroundColor(MP.blue)
                                    .padding(.horizontal, 11).padding(.vertical, 6)
                                    .background(MP.fieldBg).cornerRadius(7)
                            }
                            .buttonStyle(.plain)
                        }
                        Divider().background(MP.line)
                        MPRow(label: "激活状态",
                              value: Activation.isActivated() ? "已激活" : "未激活",
                              valueColor: Activation.isActivated() ? MP.green : MP.red)
                        Text("一机一码，换手机或抹机后机器码会变，需要重新取码。")
                            .font(.system(size: 12)).foregroundColor(MP.gray)
                            .fixedSize(horizontal: false, vertical: true)
                        MPButton(title: "重置激活", style: .danger, small: true) {
                            Activation.deactivate()
                            showToast("已重置，下次启动会重新要激活码")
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
                        HStack(spacing: 0) {
                            statCell("\(store.items.count)", "手机码库")
                            Rectangle().fill(MP.line).frame(width: 0.8, height: 28)
                            statCell("\(remotes.items.count)", "遥控器")
                            Rectangle().fill(MP.line).frame(width: 0.8, height: 28)
                            statCell("\(remotes.groups.count)", "分组")
                            Rectangle().fill(MP.line).frame(width: 0.8, height: 28)
                            statCell(devCount.map { "\($0)" } ?? "--", "设备条数")
                        }
                        Divider().background(MP.line)

                        Text("备份").font(.system(size: 13, weight: .semibold)).foregroundColor(MP.title)
                        HStack(spacing: 8) {
                            MPButton(title: "复制备份", style: .soft) {
                                let json = BackupIO.makeJSON()
                                UIPasteboard.general.string = json
                                showToast("已复制 \(json.count) 字符的备份 JSON")
                            }
                            MPButton(title: "存成文件", style: .soft) {
                                exportDoc = BackupDocument(text: BackupIO.makeJSON())
                                showExporter = true
                            }
                        }

                        Text("恢复").font(.system(size: 13, weight: .semibold)).foregroundColor(MP.title)
                        HStack(spacing: 8) {
                            MPButton(title: "从文件导入", style: .soft) { showImporter = true }
                            MPButton(title: "粘贴导入", style: .soft) { showPasteImport = true }
                        }
                        Text("导入按「码值+频率+芯片」去重，已有的不会被覆盖，只补新的。")
                            .font(.system(size: 12)).foregroundColor(MP.gray)
                            .fixedSize(horizontal: false, vertical: true)

                        Divider().background(MP.line)

                        Text("整理").font(.system(size: 13, weight: .semibold)).foregroundColor(MP.title)
                        HStack(spacing: 8) {
                            MPButton(title: "去重整理", style: .soft) {
                                let before = store.items.count
                                store.dedupe()
                                showToast("去重完成：\(before) → \(store.items.count) 条")
                            }
                            MPButton(title: "清空手机码库", style: .danger) { confirmClear = true }
                        }

                        Divider().background(MP.line)

                        Text("设备端").font(.system(size: 13, weight: .semibold)).foregroundColor(MP.title)
                        HStack(spacing: 8) {
                            MPButton(title: "读设备条数", style: .soft) {
                                ble.sendHex("DD010C")
                                showToast("已发 DD010C，等设备回条数")
                            }
                            MPButton(title: "读全部记录", style: .soft) {
                                ble.sendHex("DD010C")
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                                    ble.sendHex("DD0109")
                                }
                                showToast("已发 010C → 0109，去「浏览数据」看结果")
                            }
                        }
                        Text("设备里的记录只能读，清理要在设备上做；手机码库和设备记录是分开的两份。")
                            .font(.system(size: 12)).foregroundColor(MP.gray)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .background(MP.bg)
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showProtocol) { ProtocolSheet() }
            .sheet(isPresented: $showPasteImport) { PasteImportSheet() }
            .fileExporter(isPresented: $showExporter,
                          document: exportDoc,
                          contentType: .json,
                          defaultFilename: BackupIO.defaultFileName()) { r in
                switch r {
                case .success: showToast("已保存到「文件」")
                case .failure(let e): showToast("保存失败：\(e.localizedDescription)")
                }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { r in
                switch r {
                case .success(let url):
                    let ok = url.startAccessingSecurityScopedResource()
                    defer { if ok { url.stopAccessingSecurityScopedResource() } }
                    guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                        showToast("读不了这个文件"); return
                    }
                    if let t = BackupIO.importJSON(text) {
                        showToast("导入完成：码库 +\(t.0)，遥控器 +\(t.1)，分组 +\(t.2)")
                    } else {
                        showToast("解析失败：不是本应用的备份 JSON")
                    }
                case .failure(let e):
                    showToast("选择失败：\(e.localizedDescription)")
                }
            }
            .alert(isPresented: $confirmClear) {
                Alert(title: Text("清空手机码库？"),
                      message: Text("会删掉全部 \(store.items.count) 条本地码，设备里的记录不受影响。建议先「存成文件」备份。"),
                      primaryButton: .destructive(Text("清空")) {
                          store.clear(); showToast("已清空本地码库")
                      },
                      secondaryButton: .cancel(Text("取消")))
            }
            .onAppear {
                if ble.devCount >= 0 { devCount = ble.devCount }
            }
            .onChange(of: ble.devCount) { v in
                if v >= 0 { devCount = v }
            }
            .overlay(alignment: .bottom) {
                if !toast.isEmpty {
                    Text(toast)
                        .font(.system(size: 13))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Color.black.opacity(0.78))
                        .cornerRadius(10)
                        .padding(.bottom, 22)
                        .transition(.opacity)
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func statCell(_ v: String, _ t: String) -> some View {
        VStack(spacing: 3) {
            Text(v).font(.system(size: 20, weight: .bold, design: .rounded)).foregroundColor(MP.title)
            Text(t).font(.system(size: 11)).foregroundColor(MP.gray)
        }
        .frame(maxWidth: .infinity)
    }

    private func showToast(_ s: String) {
        toast = s
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            if toast == s { toast = "" }
        }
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
