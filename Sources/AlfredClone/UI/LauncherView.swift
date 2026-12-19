import AppKit
import SwiftUI

struct LauncherView: View {
    @ObservedObject var model: LauncherModel
    @ObservedObject var prefsStore = PreferencesStore.shared
    var onHide: () -> Void

    private var theme: LauncherTheme {
        LauncherTheme(config: prefsStore.prefs.theme)
    }

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Rectangle()
                .fill(Color.white.opacity(0.07))
                .frame(height: 1)
            content
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.11), lineWidth: 1)
        )
        .environment(\.colorScheme, .dark)
    }

    private var background: some View {
        ZStack {
            VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
            Color.black.opacity(theme.overlayOpacity)
        }
    }

    // MARK: Search bar

    private var searchBar: some View {
        HStack(spacing: 12) {
            Image(systemName: model.isClipboardMode ? "doc.on.clipboard.fill" : "magnifyingglass")
                .font(.system(size: 19, weight: .semibold))
                .foregroundColor(theme.accent)
                .frame(width: 24)

            SearchField(text: $model.query,
                        focusToken: model.focusToken,
                        fontSize: 21,
                        placeholder: model.isClipboardMode ? "搜索剪贴板历史…" : "搜索应用、文件或输入命令…",
                        onKeyDown: model.handleKey,
                        onCommand: model.handleCommand)

            if !model.query.isEmpty {
                Button(action: {
                    model.query = ""
                    model.focusToken += 1
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(Color.white.opacity(0.35))
                }
                .buttonStyle(.plain)
                .help("清空")
            }
        }
        .padding(.horizontal, 18)
        .frame(height: 64)
    }

    // MARK: Results

    private var content: some View {
        Group {
            if model.results.isEmpty {
                emptyState
            } else {
                resultList
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: model.isClipboardMode ? "doc.on.clipboard" : "sparkle.magnifyingglass")
                .font(.system(size: 26, weight: .light))
                .foregroundColor(theme.accent.opacity(0.7))
            Text(model.query.isEmpty ? "输入以开始搜索" : "没有找到结果")
                .font(.system(size: 13))
                .foregroundColor(theme.secondaryText)
            if !model.query.isEmpty {
                Text("试试其他关键词，或在末尾加 .com 打开网址")
                    .font(.system(size: 11))
                    .foregroundColor(theme.tertiaryText)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var resultList: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 2) {
                    ForEach(Array(model.results.enumerated()), id: \.element.id) { index, result in
                        ResultRowView(result: result,
                                      isSelected: index == model.selectedIndex,
                                      theme: theme)
                            .id(result.id)
                            .onHover { hovering in
                                if hovering, model.selectedIndex != index {
                                    model.selectedIndex = index
                                    model.actionIndex = 0
                                }
                            }
                            .onTapGesture(count: 2) {
                                model.openPrimary(at: index)
                            }
                            .onTapGesture {
                                model.selectedIndex = index
                            }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
            }
            .onChange(of: model.selectedIndex) { newValue in
                guard model.results.indices.contains(newValue) else { return }
                let id = model.results[newValue].id
                withAnimation(.easeOut(duration: 0.12)) {
                    proxy.scrollTo(id, anchor: .center)
                }
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 14) {
            if model.results.isEmpty {
                Text(model.query.isEmpty ? "⇥ 动作列表 · ⎋ 关闭" : "⌘, 打开设置 · ⎋ 关闭")
                    .font(.system(size: 11))
                    .foregroundColor(theme.tertiaryText)
                Spacer(minLength: 0)
            } else if model.actionsVisible {
                ForEach(Array(model.currentActions.enumerated()), id: \.offset) { index, action in
                    actionChip(index: index, action: action, highlighted: index == model.actionIndex)
                }
                Spacer(minLength: 8)
                Text("↑↓ 选择动作 · ⏎ 执行 · ⎋ 返回")
                    .font(.system(size: 10.5))
                    .foregroundColor(theme.tertiaryText)
                    .lineLimit(1)
            } else {
                ForEach(Array(model.currentActions.prefix(5).enumerated()), id: \.offset) { index, action in
                    actionChip(index: index, action: action, highlighted: false)
                }
                Spacer(minLength: 8)
                Text("⇥ 动作 · ⏎ 执行 · ⎋ 关闭")
                    .font(.system(size: 10.5))
                    .foregroundColor(theme.tertiaryText)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 38)
        .background(Color.white.opacity(0.035))
        .overlay(alignment: .top) {
            Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
        }
    }

    private func actionChip(index: Int, action: ResultAction, highlighted: Bool) -> some View {
        HStack(spacing: 5) {
            Text("⌘\(index + 1)")
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .foregroundColor(highlighted ? theme.accent : theme.tertiaryText)
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.08))
                )
            Text(action.title)
                .font(.system(size: 10.5))
                .foregroundColor(highlighted ? theme.primaryText : theme.secondaryText)
                .lineLimit(1)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(highlighted ? theme.accent.opacity(0.18) : Color.clear)
        )
    }
}
