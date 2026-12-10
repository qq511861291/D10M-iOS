import SwiftUI
import UIKit

struct LibraryView: View {
    @ObservedObject var store = CodeStore.shared
    @Environment(\.presentationMode) var presentation
    @State private var showAdd = false

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                if store.items.isEmpty {
                    Text("还没有码。连上设备点「开始接收」，再按遥控器即可入库。")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .padding()
                }
                List {
                    ForEach(store.items) { c in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(c.addr ?? c.code)
                                .font(.system(size: 16, weight: .medium, design: .monospaced))
                            Text("\(c.freq)M · \(c.proto) · \(c.width)us · 第\(c.group)组")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { UIPasteboard.general.string = c.code }
                    }
                    .onDelete { idx in
                        for i in idx { store.remove(store.items[i]) }
                    }
                }
                .listStyle(.plain)
            }
            .navigationTitle("码库 \(store.items.count)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { presentation.wrappedValue.dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 12) {
                        Button("清空") { store.clear() }
                        Button("新建") { showAdd = true }
                    }
                }
            }
            .sheet(isPresented: $showAdd) { AddCodeView() }
        }
        .navigationViewStyle(.stack)
    }
}

struct AddCodeView: View {
    @ObservedObject var store = CodeStore.shared
    @Environment(\.presentationMode) var presentation

    @State private var freqIdx = 9
    @State private var protoIdx = 1
    @State private var width = "350"
    @State private var code = ""
    @State private var note = ""

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("码参数")) {
                    Picker("频率", selection: $freqIdx) {
                        ForEach(0..<BLEManager.freqNames.count, id: \.self) { i in
                            Text("\(BLEManager.freqNames[i])M").tag(i)
                        }
                    }
                    Picker("协议", selection: $protoIdx) {
                        ForEach(0..<BLEManager.protoNames.count, id: \.self) { i in
                            Text(BLEManager.protoNames[i]).tag(i)
                        }
                    }
                    HStack {
                        Text("脉宽")
                        Spacer()
                        TextField("us", text: $width)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                }
                Section(header: Text("码值（十六进制，如 59CCA4）")) {
                    TextField("码值", text: $code)
                        .font(.system(size: 14, design: .monospaced))
                        .autocapitalization(.allCharacters)
                        .disableAutocorrection(true)
                    TextField("备注（可选）", text: $note)
                }
            }
            .navigationTitle("新建码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") { presentation.wrappedValue.dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("保存") {
                        let clean = code.replacingOccurrences(of: " ", with: "")
                        guard !clean.isEmpty else { return }
                        store.add(SavedCode(group: 0,
                                            freq: BLEManager.freqNames[freqIdx],
                                            proto: BLEManager.protoNames[protoIdx],
                                            width: Int(width) ?? 0,
                                            code: clean,
                                            note: note))
                        presentation.wrappedValue.dismiss()
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}