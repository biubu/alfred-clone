import SwiftUI

struct ResultIconView: View {
    let spec: IconSpec

    var body: some View {
        Group {
            switch spec {
            case .app(let path), .file(let path):
                Image(nsImage: IconProvider.shared.image(forFile: path))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            case .system(let name):
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.white.opacity(0.10))
                    Image(systemName: name)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.white.opacity(0.88))
                }
            }
        }
        .frame(width: 26, height: 26)
    }
}

struct ResultRowView: View {
    let result: SearchResult
    let isSelected: Bool
    let theme: LauncherTheme

    var body: some View {
        HStack(spacing: 12) {
            ResultIconView(spec: result.icon)
                .padding(.leading, 2)

            VStack(alignment: .leading, spacing: 2) {
                highlightedTitle
                    .font(.system(size: theme.fontSize + 1, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(theme.primaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if theme.showSubtitles, !result.subtitle.isEmpty {
                    Text(result.subtitle)
                        .font(.system(size: theme.fontSize - 3))
                        .foregroundColor(isSelected ? Color.white.opacity(0.62) : theme.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: 8)

            if theme.showKindBadge {
                Text(result.kindLabel)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(isSelected ? Color.white.opacity(0.72) : theme.tertiaryText)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill(Color.white.opacity(isSelected ? 0.14 : 0.06))
                    )
            }
        }
        .padding(.horizontal, 12)
        .frame(height: theme.rowHeight)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isSelected ? theme.accent.opacity(0.22) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(isSelected ? theme.accent.opacity(0.55) : Color.clear, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    /// 标题里命中的字符用强调色 + 加粗标出，方便扫读匹配原因。
    private var highlightedTitle: Text {
        let indices = Set(result.titleHighlights)
        guard !indices.isEmpty else { return Text(result.title) }
        var output = Text("")
        for (index, character) in result.title.enumerated() {
            let piece = Text(String(character))
            if indices.contains(index) {
                output = output + piece.foregroundColor(theme.accent).bold()
            } else {
                output = output + piece
            }
        }
        return output
    }
}
