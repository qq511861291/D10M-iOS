import SwiftUI
import UIKit
import CryptoKit
import Security

/// 离线一机一码激活：机器码 = 本机 Keychain 里的 16 位机器码；
/// 激活码 = HMAC-SHA256(密钥, 机器码) 前 8 字节按 5 bit 切成 12 位（去掉易混字符）。
enum Activation {
    /// 生成器脚本里使用同一个密钥，改这里要同步改 tools/激活码生成器.py
    static let secret = "D10MPro_Activation_2026_v1"
    static let alphabet = Array("23456789ABCDEFGHJKLMNPQRSTUVWXYZ")

    private static let service = "cn.d10m.tool.activation"
    private static let accMachine = "machineID"
    private static let accFlag = "activated"

    // MARK: - 机器码

    static func machineID() -> String {
        if let v = read(accMachine), v.count == 16 { return v }
        var hex = UUID().uuidString.replacingOccurrences(of: "-", with: "").uppercased()
        hex = String(hex.prefix(16))
        write(accMachine, hex)
        return hex
    }

    /// 展示用：ABCD-EFGH-IJKL-MNOP
    static func machineCode() -> String {
        group(machineID(), by: 4)
    }

    // MARK: - 激活码

    static func expectedCode() -> String {
        let id = machineID()
        let key = SymmetricKey(data: Data(secret.utf8))
        let mac = HMAC<SHA256>.authenticationCode(for: Data(id.utf8), using: key)
        let bytes = Array(mac.prefix(8))

        var bits: [Int] = []
        for b in bytes {
            for i in (0..<8).reversed() {
                bits.append(Int((b >> UInt8(i)) & 1))
            }
        }
        var chars: [Character] = []
        var idx = 0
        for _ in 0..<12 {
            var v = 0
            for _ in 0..<5 {
                v = (v << 1) | bits[idx]
                idx += 1
            }
            chars.append(alphabet[v % 32])
        }
        return group(String(chars), by: 4)
    }

    static func normalize(_ s: String) -> String {
        String(s.uppercased().filter { $0.isLetter || $0.isNumber })
    }

    static func isActivated() -> Bool {
        read(accFlag) == "1"
    }

    @discardableResult
    static func activate(_ input: String) -> Bool {
        let ok = normalize(input) == normalize(expectedCode())
        if ok { write(accFlag, "1") }
        return ok
    }

    static func deactivate() {
        delete(accFlag)
    }

    private static func group(_ s: String, by n: Int) -> String {
        var out = ""
        for (i, ch) in s.enumerated() {
            if i > 0 && i % n == 0 { out += "-" }
            out.append(ch)
        }
        return out
    }

    // MARK: - Keychain

    private static func query(_ acc: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: acc
        ]
    }

    private static func read(_ acc: String) -> String? {
        var q = query(acc)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
              let d = item as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    private static func write(_ acc: String, _ value: String) {
        delete(acc)
        var q = query(acc)
        q[kSecValueData as String] = Data(value.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(q as CFDictionary, nil)
    }

    private static func delete(_ acc: String) {
        SecItemDelete(query(acc) as CFDictionary)
    }
}

// MARK: - 激活页

struct ActivationView: View {
    var onSuccess: () -> Void

    @State private var code = ""
    @State private var error = ""
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 30)

            VStack(spacing: 10) {
                Text("D10M 工具")
                    .font(.system(size: 26, weight: .bold)).foregroundColor(MP.title)
                Text("首次使用需要激活，一机一码")
                    .font(.system(size: 13)).foregroundColor(MP.gray)
            }

            Spacer(minLength: 24)

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("本机机器码").font(.system(size: 13)).foregroundColor(MP.gray)
                    HStack {
                        Text(Activation.machineCode())
                            .font(.system(size: 19, weight: .bold, design: .monospaced))
                            .foregroundColor(MP.navy)
                        Spacer()
                        Button {
                            UIPasteboard.general.string = Activation.machineCode()
                            copied = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copied = false }
                        } label: {
                            Text(copied ? "已复制" : "复制")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(MP.blue)
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(MP.fieldBg).cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(12)
                    .background(MP.fieldBg.opacity(0.7))
                    .cornerRadius(10)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("激活码").font(.system(size: 13)).foregroundColor(MP.gray)
                    TextField("XXXX-XXXX-XXXX", text: $code)
                        .font(.system(size: 19, weight: .semibold, design: .monospaced))
                        .multilineTextAlignment(.center)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .padding(.vertical, 12)
                        .background(MP.fieldBg)
                        .cornerRadius(10)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(MP.line, lineWidth: 0.8))
                }

                if !error.isEmpty {
                    Text(error).font(.system(size: 13)).foregroundColor(MP.red)
                        .frame(maxWidth: .infinity, alignment: .center)
                }

                MPButton(title: "激活", style: .primary) {
                    if code.trimmingCharacters(in: .whitespaces).isEmpty {
                        error = "先填激活码"
                        return
                    }
                    if Activation.activate(code) {
                        onSuccess()
                    } else {
                        error = "激活码和本机机器码不匹配，检查有没有抄错"
                    }
                }
            }
            .padding(16)
            .background(MP.card)
            .cornerRadius(14)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(MP.line, lineWidth: 0.6))
            .padding(.horizontal, 16)

            Spacer(minLength: 20)

            Text("把机器码发给工具提供者，换取这台设备专属的激活码。\n激活只校验本机，不联网、不上传任何数据。")
                .font(.system(size: 12)).foregroundColor(MP.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
                .padding(.bottom, 30)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MP.bg.ignoresSafeArea())
    }
}