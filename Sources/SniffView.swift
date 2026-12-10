import SwiftUI

struct SniffView: View {
    @ObservedObject private var ble = BLEManager.shared
    @ObservedObject private var store = CodeStore.shared

    @AppStorage("mod1") private var m1 = 1
    @AppStorage("mod2") private var m2 = 1
    @AppStorage("mod3") private var m3 = 1
    @AppStorage("mod4") private var m4 = 1
    @AppStorage("autoSave") private var autoSave = true

    @State private var receiving = false

    private func moduleTile(_ title: String, _ value: Binding<Int>) -> some View {
        Button {
            value.wrappedValue = value.wrappedValue >= 6 ? 1 : value.wrappedValue + 1
        } label: {
            HStack {
                Text(title).font(.subheadline).foregroundColor(.secondary)
                Spacer()
                Text("\(value.wrappedValue)")
                    .font(.system(size: 17, weight: .semibold, design: .monospaced))
                    .foregroundColor(.blue)
            }
            .padding(.vertical, 9)
            .padding(.horizontal, 10)
            .background(Color(.tertiarySystemGroupedBackground))
            .cornerRadius(10)
        }
        .buttonStyle(.plain)
    }


    private var startFrame: String {
        CmdTable.startReceive(m1: m1, m2: m2, m3: m3, m4: m4)
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 12) {
                    Card {
                        HStack {
                            Text("接收频率").font(.headline)
                            Spacer()
                            Text(ble.isConnected ? "在线" : "未连接")
                                .font(.caption)
                                .foregroundColor(ble.isConnected ? .green : .secondary)
                        }
                        VStack(spacing: 8) {
                            HStack(spacing: 8) {
                                moduleTile("模块 1", $m1)
                                moduleTile("模块 2", $m2)
                            }
                            HStack(spacing: 8) {
                                moduleTile("模块 3", $m3)
                                moduleTile("模块 4", $m4)
                            }
                            HStack(spacing: 8) {
                                Button("全部 = 1") { m1 = 1; m2 = 1; m3 = 1; m4 = 1 }
                                    .font(.caption)
                                    .buttonStyle(.bordered)
                                Text("四个值要一致才接收（1—6 号模块）")
                                    .font(.caption2).foregroundColor(.secondary)
                            }
                        }
                    }

                    Card {
                        HStack {
                            Text(receiving ? "接收中" : "已停止接收")
                                .font(.subheadline)
                                .foregroundColor(receiving ? .green : .secondary)
                            Spacer()
                            Text("\(store.items.count) 条码库")
                                .font(.caption).foregroundColor(.secondary)
                        }
                        Toggle("自动保存到手机", isOn: $autoSave)
                            .font(.subheadline)
                        HStack(spacing: 8) {
                            TileButton(title: receiving ? "重新开始" : "开始接收", subtitle: nil, filled: true) {
                                ble.sendHex(startFrame)
                                receiving = true
                            }
                            TileButton(title: "停止接收", subtitle: nil) {
                                ble.sendHex("DD0102")
                                receiving = false
                            }
                        }
                    }

                    Card(title: "接收结果") {
                        if ble.lastCode.isEmpty {
                            Text("暂无接收结果").foregroundColor(.secondary).font(.subheadline)
                        } else {
                            Text(ble.lastCode)
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundColor(.green)
                        }
                        Text("下发帧：\(startFrame)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary)
                    }

                    Card {
                        LogListView()
                            .frame(height: 340)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .background(Color(.systemGroupedBackground))
            .onChange(of: ble.deviceState) { s in
                if s.contains("接收") { receiving = true }
                if s.contains("停止") || s.contains("待机") { receiving = false }
            }
            .navigationTitle("嗅探信号")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(.stack)
    }
}