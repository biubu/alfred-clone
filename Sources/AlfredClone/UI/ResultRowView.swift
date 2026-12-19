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
                Text(result.title)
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
}
