import SwiftUI
import UIKit

struct SniffView: View {
    @ObservedObject private var ble = BLEManager.shared
    @ObservedObject private var store = CodeStore.shared

    @AppStorage("fm1") private var m1 = 2
    @AppStorage("fm2") private var m2 = 0
    @AppStorage("fm3") private var m3 = 2
    @AppStorage("fm4") private var m4 = 0
    @AppStorage("autoSave") private var autoSave = true
    @AppStorage("vibrate") private var vibrate = true

    @State private var receiving = false

    private var pickBg: Color { Color(red: 0.925, green: 0.949, blue: 0.992) }

    private func moduleBox(_ title: String, _ value: Binding<Int>, index: Int) -> some View {
        let list = CmdTable.moduleFreqs[index]
        let label = list.first { $0.code == value.wrappedValue }?.label ?? "无"
        return Menu {
            ForEach(list, id: \.code) { f in
                Button(f.label) { value.wrappedValue = f.code }
            }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 12)).foregroundColor(.secondary)
                HStack(spacing: 2) {
                    Spacer(minLength: 0)
                    Text(label)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color(red: 0.13, green: 0.31, blue: 0.55))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Color(red: 0.13, green: 0.31, blue: 0.55))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(pickBg)
            .cornerRadius(9)
        }
    }

    private func pill(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(color.opacity(0.12))
            .cornerRadius(6)
    }

    private func row(_ label: String, _ value: String, mono: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(.system(size: 14))
                .foregroundColor(.secondary)
            Spacer(minLength: 8)
            Text(value)
                .font(mono ? .system(size: 15, weight: .medium, design: .monospaced)
                           : .system(size: 15, weight: .medium))
                .foregroundColor(.primary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 11)
        .padding(.horizontal, 12)
    }

    private var startFrame: String { CmdTable.startReceive([m1, m2, m3, m4]) }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 12) {
                    Card {
                        HStack(spacing: 6) {
                            Text("接收频率").font(.system(size: 19, weight: .bold))
                            Spacer()
                            if let b = ble.battery, b > 0 { pill("电量 \(b)%", Color.green) }
                            pill(ble.isConnected ? "在线" : "未连接", ble.isConnected ? Color.green : Color.secondary)
                        }
                        VStack(spacing: 8) {
                            HStack(spacing: 8) {
                                moduleBox("模块 1", $m1, index: 0)
                                moduleBox("模块 2", $m2, index: 1)
                            }
                            HStack(spacing: 8) {
                                moduleBox("模块 3", $m3, index: 2)
                                moduleBox("模块 4", $m4, index: 3)
                            }
                        }
                    }

                    Card {
                        HStack(spacing: 8) {
                            pill(receiving ? "正在接收" : "已停止", receiving ? Color.green : Color.secondary)
                            Text("\(ble.rxFrameCount) 帧").font(.system(size: 14)).foregroundColor(.secondary)
                            Spacer()
                        }
                        Toggle("震动提示", isOn: $vibrate).font(.system(size: 15))
                        Toggle("自动保存到手机", isOn: $autoSave).font(.system(size: 15))
                        Divider()
                        HStack(spacing: 8) {
                            Button {
                                ble.sendHex(startFrame)
                                receiving = true
                            } label: {
                                Text("开始接收")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(Color(red: 0.35, green: 0.45, blue: 0.58))
                                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                                    .background(pickBg).cornerRadius(9)
                            }
                            Button {
                                ble.sendHex("DD0102")
                                receiving = false
                            } label: {
                                Text("停止接收")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(Color(red: 0.85, green: 0.24, blue: 0.30))
                                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                                    .background(Color(red: 1.0, green: 0.93, blue: 0.94)).cornerRadius(9)
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    Card(title: "接收结果") {
                        if let s = ble.lastSignal {
                            VStack(spacing: 0) {
                                row("芯片 / 频率", "\(s.chipLabel) · \(s.freqLabel)M")
                                Divider()
                                row("周期 / 计数", "\(s.period) μs · \(s.count)")
                                Divider()
                                row("码值", s.codeStr, mono: true)
                                Divider()
                                row("按键值", s.keyStr, mono: true)
                                Divider()
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("原始报文（HEX）").font(.system(size: 14)).foregroundColor(.secondary)
                                    Text(s.rawHex)
                                        .font(.system(size: 15, weight: .medium, design: .monospaced))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12).padding(.vertical, 11)
                            }
                            .background(Color(.secondarySystemGroupedBackground))
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color(.separator), lineWidth: 0.5))
                            Button {
                                _ = store.add(SavedCode(group: s.group, freq: s.freqLabel, proto: s.chipLabel,
                                                        width: s.period, code: s.codeStr,
                                                        recordHex: nil, keys: s.keyStr, addr: s.codeStr))
                            } label: {
                                Text("保存当前信号到手机")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundColor(Color(red: 0.13, green: 0.36, blue: 0.65))
                                    .frame(maxWidth: .infinity).padding(.vertical, 11)
                                    .background(pickBg).cornerRadius(9)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Text("暂无接收结果，点「开始接收」后用遥控器按一下")
                                .font(.system(size: 14)).foregroundColor(.secondary)
                        }
                    }

                    Card {
                        HStack {
                            Text("最近接收").font(.system(size: 17, weight: .bold))
                            Spacer()
                            Text("合并重复 · \(store.items.count) 条")
                                .font(.system(size: 12)).foregroundColor(.secondary)
                        }
                        if store.items.isEmpty {
                            Text("还没有记录").font(.system(size: 13)).foregroundColor(.secondary)
                        } else {
                            ForEach(Array(store.items.prefix(5).enumerated()), id: \.element.id) { i, c in
                                HStack(spacing: 6) {
                                    Text("#\(store.items.count - i)")
                                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                                        .foregroundColor(.secondary)
                                    Text("\(c.proto) · \(c.freq)M · \(c.addr ?? c.code)")
                                        .font(.system(size: 13, design: .monospaced))
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .padding(.vertical, 7).padding(.horizontal, 8)
                                .background(pickBg).cornerRadius(8)
                            }
                        }
                    }

                    Card {
                        LogListView().frame(height: 240)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .background(Color(.systemGroupedBackground))
            .onChange(of: ble.deviceState) { s in
                if s.contains("接收") && !s.contains("停止") { receiving = true }
                if s.contains("停止") || s.contains("待机") { receiving = false }
            }
            .onChange(of: ble.lastSignal?.rawHex) { _ in
                if vibrate { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            }
            .navigationTitle("嗅探信号")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(.stack)
    }
}