import SwiftUI

/// 统一的卡片容器
struct Card<Content: View>: View {
    var title: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let t = title {
                Text(t).font(.headline)
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(12)
    }
}

struct FieldRow: View {
    let title: String
    let value: String
    var body: some View {
        HStack {
            Text(title).foregroundColor(.secondary)
            Spacer()
            Text(value).foregroundColor(.blue)
        }
        .font(.subheadline)
    }
}

/// 可点的小方块按钮
struct TileButton: View {
    let title: String
    let subtitle: String?
    var filled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .foregroundColor(filled ? .white : .blue)
                if let s = subtitle {
                    Text(s)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(filled ? Color.white.opacity(0.8) : .secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(filled ? Color.blue : Color(.tertiarySystemGroupedBackground))
            .cornerRadius(10)
        }
        .buttonStyle(.plain)
    }
}