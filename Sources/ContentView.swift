import SwiftUI
import UIKit

struct ContentView: View {
    @AppStorage("pref.darkMode") private var darkMode = false
    @State private var tab = 0
    @State private var activated = Activation.isActivated()
    private let titles = ["设备主页", "扫描发射", "嗅探信号", "浏览数据", "设置"]

    var body: some View {
        Group {
            if activated {
                mainUI
            } else {
                ActivationView { activated = true }
            }
        }
        .preferredColorScheme(darkMode ? .dark : .light)
    }

    private var mainUI: some View {
        VStack(spacing: 0) {
            ZStack {
                switch tab {
                case 0: DeviceHomeView()
                case 1: ScanView()
                case 2: SniffView()
                case 3: BrowseView()
                default: SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle().fill(MP.line).frame(height: 0.6)
            HStack(spacing: 0) {
                ForEach(titles.indices, id: \.self) { i in
                    Button { tab = i } label: {
                        Text(titles[i])
                            .font(.system(size: 15, weight: tab == i ? .semibold : .regular))
                            .foregroundColor(tab == i ? MP.blue : MP.gray)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 11)
                            .padding(.bottom, 6)
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(MP.card)
        }
        .background(MP.card.ignoresSafeArea(edges: .bottom))
    }
}

struct DeviceHomeView: View {
    @ObservedObject private var ble = BLEManager.shared
    @AppStorage("pref.showQuickCmd") private var showQuickCmd = false
    @AppStorage("pref.showLog") private var showLog = false
    @State private var manualHex = ""
    @AppStorage("fm1") private var fm1 = 2
    @AppStorage("fm2") private var fm2 = 0
    @AppStorage("fm3") private var fm3 = 2
    @AppStorage("fm4") private var fm4 = 0
    @State private var showLibrary = false

    private var recvModules: [Int] { [fm1, fm2, fm3, fm4] }

    /// 设备列表排序：D10M / MD10 这类本机设备排最前，其余按信号强弱
    private var sortedDevices: [FoundDevice] {
        ble.devices.sorted { a, b in
            let ka = isTarget(a.name), kb = isTarget(b.name)
            if ka != kb { return ka }
            return a.rssi > b.rssi
        }
    }

    private func isTarget(_ name: String) -> Bool {
        let n = name.uppercased().replacingOccurrences(of: " ", with: "")
        return n.contains("D10M") || n.contains("MD10") || n.contains("D10")
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                if ble.isConnected { connectedPanel } else { devicePanel }
            }
            .navigationTitle(ble.isConnected ? ble.connectedName : "D10MPro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("码库") { showLibrary = true }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(ble.isConnected ? "断开" : "扫描") {
                        if ble.isConnected { ble.disconnect() } else { ble.startScan() }
                    }
                }
            }
            .sheet(isPresented: $showLibrary) { LibraryView() }
            .onAppear { CmdTable.sanitizeStoredModules() }
        }
        .navigationViewStyle(.stack)
    }

    private var devicePanel: some View {
        VStack(spacing: 0) {
            HStack {
                Text(ble.centralState).font(.footnote).foregroundColor(.secondary)
                Spacer()
                if ble.isScanning { ProgressView() }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(sortedDevices) { d in
                        Button { ble.connect(d) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(d.name.isEmpty ? "(无名称)" : d.name).foregroundColor(MP.title)
                                    Text(d.id.uuidString).font(.caption2).foregroundColor(.secondary)
                                }
                                Spacer()
                                Text("\(d.rssi) dBm").font(.caption).foregroundColor(.secondary)
                            }
                            .padding(12)
                            .background(MP.card).cornerRadius(10)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(MP.line, lineWidth: 0.6))
                        }
                        .buttonStyle(.plain)
                    }
                    if ble.devices.isEmpty {
                        Text("点右上角「扫描」搜索附近的设备")
                            .font(.footnote).foregroundColor(.secondary).padding(.top, 40)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }
        }
        .background(MP.bg)
    }

    private var connectedPanel: some View {
        ScrollView {
            VStack(spacing: 12) {
                MPCard {
                    HStack(spacing: 10) {
                        if let b = ble.battery { MPPill(text: "电量 \(b)%", color: MP.green) }
                        MPPill(text: ble.isConnected ? "在线" : "离线", color: MP.green)
                        Spacer()
                        Toggle("握手", isOn: $ble.autoHandshake).labelsHidden()
                    }
                    if !ble.mac.isEmpty {
                        Text("设备号 \(ble.mac)")
                            .font(.system(size: 11, design: .monospaced)).foregroundColor(MP.gray)
                    }
                    if !ble.deviceState.isEmpty {
                        Text(ble.deviceState).font(.system(size: 12)).foregroundColor(MP.gray)
                    }
                }

                MPCard {
                    HStack(spacing: 8) {
                        MPButton(title: "开始接收", style: .primary) { ble.sendHex(CmdTable.startReceive(recvModules)) }
                        MPButton(title: "停止接收") { ble.sendHex("DD0102") }
                    }
                    Text("DD05A1\(String(format: "%02X%02X%02X%02X", fm1, fm2, fm3, fm4))")
                        .font(.system(size: 11, design: .monospaced)).foregroundColor(MP.gray)
                }

                if showQuickCmd {
                    MPCard {
                    Text("常用指令").font(.system(size: 15, weight: .semibold)).foregroundColor(MP.title)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                        ForEach(CmdTable.common, id: \.hex) { c in
                            Button { ble.sendHex(c.hex) } label: {
                                VStack(spacing: 2) {
                                    Text(c.title).font(.system(size: 13)).foregroundColor(MP.title)
                                    Text(c.hex).font(.system(size: 10, design: .monospaced)).foregroundColor(MP.gray)
                                }
                                .frame(maxWidth: .infinity).padding(.vertical, 8)
                                .background(MP.fieldBg).cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                }

                MPCard {
                    HStack(spacing: 8) {
                        TextField("自定义十六进制，如 DD0102", text: $manualHex)
                            .font(.system(size: 13, design: .monospaced))
                            .padding(9).background(MP.fieldBg).cornerRadius(8)
                            .autocapitalization(.allCharacters)
                            .disableAutocorrection(true)
                        Button("发送") { ble.sendHex(manualHex) }
                            .font(.system(size: 14, weight: .medium)).foregroundColor(.white)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .background(MP.blue).cornerRadius(8)
                    }
                }

                if showLog {
                    MPCard { LogListView().frame(height: 300) }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .background(MP.bg)
    }
}

struct LogListView: View {
    @ObservedObject private var ble = BLEManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("通信日志 \(ble.logs.count) 条").font(.system(size: 12)).foregroundColor(MP.gray)
                Spacer()
                Button("清空") { ble.clearLogs() }.font(.system(size: 12)).foregroundColor(MP.blue)
                Button("复制") { UIPasteboard.general.string = ble.logText }.font(.system(size: 12)).foregroundColor(MP.blue)
            }
            LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(Array(ble.logs.reversed())) { e in
                    HStack(alignment: .top, spacing: 6) {
                        Text(e.timeText)
                            .font(.system(size: 10, design: .monospaced)).foregroundColor(MP.gray)
                        Text(e.dir.rawValue)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(e.dir == .tx ? MP.blue : (e.dir == .rx ? MP.green : MP.gray))
                            .frame(width: 20, alignment: .leading)
                        Text(e.text).font(.system(size: 11, design: .monospaced)).foregroundColor(MP.title)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }
}
