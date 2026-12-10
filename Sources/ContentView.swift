import SwiftUI
import UIKit

struct ContentView: View {
    @ObservedObject private var ble = BLEManager.shared

    var body: some View {
        TabView {
            DeviceHomeView()
                .tabItem { Label("设备主页", systemImage: "house") }
            ScanView()
                .tabItem { Label("扫描发射", systemImage: "dot.radiowaves.left.and.right") }
            SniffView()
                .tabItem { Label("嗅探信号", systemImage: "antenna.radiowaves.left.and.right") }
            BrowseView()
                .tabItem { Label("浏览数据", systemImage: "list.bullet.rectangle") }
            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape") }
        }
        .accentColor(.blue)
    }
}

struct DeviceHomeView: View {
    @ObservedObject private var ble = BLEManager.shared
    @State private var manualHex = ""
    @State private var modules = UserDefaults.standard.array(forKey: "recvModules") as? [Int] ?? [1, 1, 1, 1]
    @State private var showLibrary = false

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                if ble.isConnected {
                    connectedPanel
                } else {
                    devicePanel
                }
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

            List(ble.devices) { d in
                Button {
                    ble.connect(d)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(d.name.isEmpty ? "(无名称)" : d.name)
                            Text(d.id.uuidString).font(.caption2).foregroundColor(.secondary)
                        }
                        Spacer()
                        Text("\(d.rssi) dBm").font(.caption).foregroundColor(.secondary)
                    }
                }
            }
            .listStyle(.plain)

            if ble.devices.isEmpty {
                Text("点右上角「扫描」搜索附近的设备")
                    .font(.footnote).foregroundColor(.secondary)
                    .padding()
            }
        }
    }

    private var connectedPanel: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Label(ble.battery.map { "\($0)%" } ?? "--", systemImage: "battery.75")
                Label(ble.mac.isEmpty ? "--" : ble.mac, systemImage: "number")
                    .font(.caption)
                Spacer()
                Toggle("握手", isOn: $ble.autoHandshake).labelsHidden()
            }
            .padding(.horizontal)
            .padding(.vertical, 8)

            if !ble.deviceState.isEmpty || !ble.lastCode.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    if !ble.deviceState.isEmpty {
                        Text(ble.deviceState).font(.caption2).foregroundColor(.secondary)
                    }
                    if !ble.lastCode.isEmpty {
                        Text(ble.lastCode)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.green)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)
                .padding(.bottom, 6)
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Text("接收模块").font(.caption).foregroundColor(.secondary)
                        ForEach(0..<4, id: \.self) { i in
                            Button {
                                modules[i] = modules[i] >= 6 ? 1 : modules[i] + 1
                                UserDefaults.standard.set(modules, forKey: "recvModules")
                            } label: {
                                Text("\(modules[i])")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .frame(width: 26, height: 24)
                                    .background(Color(.secondarySystemBackground))
                                    .cornerRadius(6)
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                        Button("开始接收") {
                            ble.sendHex(CmdTable.startReceive(m1: modules[0], m2: modules[1],
                                                              m3: modules[2], m4: modules[3]))
                        }
                        .font(.caption)
                        .buttonStyle(.borderedProminent)
                    }

                    Text(CmdTable.startReceive(m1: modules[0], m2: modules[1],
                                               m3: modules[2], m4: modules[3]))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.secondary)

                    Text("常用指令").font(.caption).foregroundColor(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                        ForEach(CmdTable.common, id: \.hex) { c in
                            Button {
                                ble.sendHex(c.hex)
                            } label: {
                                VStack(spacing: 2) {
                                    Text(c.title).font(.footnote)
                                    Text(c.hex).font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(.secondary)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(Color(.secondarySystemBackground))
                                .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.top, 8)

                HStack {
                    TextField("自定义十六进制，如 DD0102", text: $manualHex)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 13, design: .monospaced))
                        .autocapitalization(.allCharacters)
                        .disableAutocorrection(true)
                    Button("发送") { ble.sendHex(manualHex) }
                        .buttonStyle(.borderedProminent)
                }
                .padding(.horizontal)
                .padding(.vertical, 8)

                LogListView()
            }
        }
    }
}

struct LogListView: View {
    @ObservedObject private var ble = BLEManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("通信日志 \(ble.logs.count) 条").font(.caption).foregroundColor(.secondary)
                Spacer()
                Button("清空") { ble.clearLogs() }.font(.caption)
                Button("复制") { UIPasteboard.general.string = ble.logText }.font(.caption)
            }
            .padding(.horizontal)

            LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(Array(ble.logs.reversed())) { e in
                    HStack(alignment: .top, spacing: 6) {
                        Text(e.timeText)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(.secondary)
                        Text(e.dir.rawValue)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(e.dir == .tx ? .blue : (e.dir == .rx ? .green : .gray))
                            .frame(width: 20, alignment: .leading)
                        Text(e.text)
                            .font(.system(size: 11, design: .monospaced))
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 20)
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View { ContentView() }
}