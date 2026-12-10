import SwiftUI

enum MP {
    static let bg = Color(red: 0.957, green: 0.965, blue: 0.980)
    static let card = Color.white
    static let fieldBg = Color(red: 0.922, green: 0.945, blue: 0.984)
    static let fieldBorder = Color(red: 0.847, green: 0.890, blue: 0.961)
    static let navy = Color(red: 0.106, green: 0.243, blue: 0.435)
    static let blue = Color(red: 0.118, green: 0.325, blue: 0.639)
    static let green = Color(red: 0.16, green: 0.60, blue: 0.33)
    static let red = Color(red: 0.85, green: 0.25, blue: 0.28)
    static let gray = Color(red: 0.53, green: 0.57, blue: 0.62)
    static let line = Color(red: 0.902, green: 0.914, blue: 0.937)
    static let title = Color(red: 0.10, green: 0.11, blue: 0.13)
}

struct MPCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MP.card)
            .cornerRadius(12)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(MP.line, lineWidth: 0.6))
    }
}

struct MPTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 19, weight: .bold)).foregroundColor(MP.title)
    }
}

struct MPPill: View {
    let text: String
    var color: Color = MP.green
    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(color.opacity(0.12))
            .cornerRadius(6)
    }
}

struct MPFieldBox: View {
    let text: String
    var width: CGFloat? = nil
    var body: some View {
        Text(text)
            .font(.system(size: 17, weight: .medium))
            .foregroundColor(MP.title)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(minWidth: 62)
            .frame(width: width)
            .background(MP.fieldBg)
            .cornerRadius(8)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(MP.fieldBorder, lineWidth: 0.8))
    }
}

struct MPSelectBox: View {
    let label: String?
    let value: String
    let options: [(String, () -> Void)]
    var valueColor: Color = MP.navy
    var body: some View {
        Menu {
            ForEach(Array(options.enumerated()), id: \.offset) { _, o in
                Button(o.0) { o.1() }
            }
        } label: {
            HStack(spacing: 4) {
                if let l = label {
                    Text(l).font(.system(size: 14)).foregroundColor(MP.gray)
                }
                Spacer(minLength: 4)
                Text(value).font(.system(size: 16, weight: .semibold)).foregroundColor(valueColor)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(valueColor)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(MP.fieldBg)
            .cornerRadius(9)
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(MP.fieldBorder, lineWidth: 0.8))
        }
    }
}

enum MPBtnStyle { case primary, secondary, soft, danger }

struct MPButton: View {
    let title: String
    var style: MPBtnStyle = .secondary
    var small = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: small ? 14 : 16, weight: .medium))
                .foregroundColor(fg)
                .frame(maxWidth: .infinity)
                .padding(.vertical, small ? 8 : 13)
                .background(bg)
                .cornerRadius(10)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(border, lineWidth: style == .secondary ? 0.8 : 0))
        }
        .buttonStyle(.plain)
    }

    private var fg: Color {
        switch style {
        case .primary: return .white
        case .secondary: return MP.blue
        case .soft: return MP.blue
        case .danger: return MP.red
        }
    }
    private var bg: Color {
        switch style {
        case .primary: return MP.blue
        case .secondary: return MP.card
        case .soft: return MP.fieldBg
        case .danger: return MP.red.opacity(0.10)
        }
    }
    private var border: Color {
        style == .secondary ? MP.fieldBorder : .clear
    }
}

struct MPToggleLine: View {
    let title: String
    @Binding var isOn: Bool
    var body: some View {
        Toggle(isOn: $isOn) {
            Text(title).font(.system(size: 16)).foregroundColor(MP.title)
        }
        .toggleStyle(SwitchToggleStyle(tint: MP.blue))
        .padding(.vertical, 11)
    }
}

struct MPRow: View {
    let label: String
    let value: String
    var valueColor: Color = MP.gray
    var mono = false
    var body: some View {
        HStack {
            Text(label).font(.system(size: 15)).foregroundColor(MP.gray)
            Spacer()
            Text(value)
                .font(mono ? .system(size: 15, weight: .medium, design: .monospaced)
                           : .system(size: 15, weight: .medium))
                .foregroundColor(valueColor)
        }
        .padding(.vertical, 11)
    }
}

struct MPSectionLabel: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 18, weight: .bold)).foregroundColor(MP.title)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
    }
}
