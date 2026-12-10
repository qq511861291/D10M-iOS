import SwiftUI
import UIKit

struct BrowseView: View {
    @ObservedObject private var ble = BLEManager.shared
    @ObservedObject private var store = CodeStore.shared

    @State private var tab = 0
    @State private var search = ""

    private let tabs = ["设备数据", "手机数据", "遥控器管理"]

    private var filtered: [SavedCode] {
        if search.isEmpty { return store.items }
        let s = search.uppercased()
        return store.items.filter {
            $0.code.uppercased().contains(s) || $0.freq.contains(s)
                || $0.proto.uppercased().contains(s) || ($0.keys ?? "").contains(s)
        }
    }

    private var segBar: some View {
        HStack(spacing: 0) {
            ForEach(tabs.indices, id: \.self) { i in
                Button { tab = i } label: {
                    Text(i == 1 ? "\(tabs[i]) \(store.items.count)" : "\(tabs[i]) \(i == 0 ? 0 : 0)")
                        .font(.system(size: 14, weight: tab == i ? .semibold : .regular))
                        .foregroundColor(tab == i ? MP.blue : MP.gray)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(tab == i ? Color.white : Color.clear)
                        .cornerRadius(8)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(MP.fieldBg)
        .cornerRadius(10)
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

                HStack(spacing: 8) {
                    Text(ble.isConnected ? "已连接 \(ble.connectedName)" : "未连接设备")
                        .font(.system(size: 15)).foregroundColor(MP.gray)
                    Spacer()
                    chipButton("同步设备") { ble.sendHex("DD0109") }
                    chipButton("批量处理") { ble.sendHex("DD010C") }
                }

                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").font(.system(size: 13)).foregroundColor(MP.gray)
                        TextField(tab == 1 ? "搜索码值/频率/芯片" : "搜索设备记录", text: $search)
                            .font(.system(size: 15))
                    }
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(Color.white).cornerRadius(9)
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(MP.line, lineWidth: 0.8))

                    chipButton("去重") { store.dedupe() }
                }

                if tab == 0 {
                    MPCard {
                        Text(ble.isConnected ? "点「同步设备」把设备里的记录读出来" : "连接设备后可同步数据。")
                            .font(.system(size: 15)).foregroundColor(MP.gray)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 18)
                    }
                    if !ble.lastRecord.isEmpty {
                        MPCard {
                            Text("最新记录").font(.system(size: 14)).foregroundColor(MP.gray)
                            Text(ble.lastRecord)
                                .font(.system(size: 14, design: .monospaced)).foregroundColor(MP.navy)
                        }
                    }
                } else if tab == 1 {
                    if filtered.isEmpty {
                        MPCard {
                            Text("还没有手机记录，嗅探页收到码会自动存这里。")
                                .font(.system(size: 15)).foregroundColor(MP.gray)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 18)
                        }
                    } else {
                        ScrollView {
                            VStack(spacing: 8) {
                                ForEach(filtered) { c in
                                    MPCard {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(c.addr ?? c.code)
                                                    .font(.system(size: 17, weight: .semibold, design: .monospaced))
                                                    .foregroundColor(MP.navy)
                                                Text("\(c.proto) · \(c.freq)M · \(c.width)μs · \(c.keys ?? "----")")
                                                    .font(.system(size: 12)).foregroundColor(MP.gray)
                                            }
                                            Spacer()
                                            Button("发射") {
                                                if let hex = c.recordHex { ble.sendHex("DD0CA4" + hex) }
                                            }
                                            .font(.system(size: 14)).foregroundColor(MP.blue)
                                            Button("复制") { UIPasteboard.general.string = c.code }
                                                .font(.system(size: 14)).foregroundColor(MP.blue)
                                        }
                                    }
                                }
                            }
                            .padding(.bottom, 20)
                        }
                    }
                } else {
                    MPCard {
                        MPRow(label: "手机记录", value: "\(store.items.count) 条")
                        Divider().background(MP.line)
                        MPRow(label: "设备记录", value: ble.isConnected ? "已连接" : "未读取")
                        HStack(spacing: 8) {
                            MPButton(title: "读取设备码列表", style: .soft) { ble.sendHex("DD0109") }
                            MPButton(title: "清空手机记录", style: .danger) { store.clear() }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .background(MP.bg)
            .navigationTitle("浏览数据")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(.stack)
    }
}
