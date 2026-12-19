import SwiftUI

struct WorkflowEditorSheet: View {
    @State private var draft: Workflow
    let onSave: (Workflow) -> Void
    let onCancel: () -> Void

    init(workflow: Workflow,
         onSave: @escaping (Workflow) -> Void,
         onCancel: @escaping () -> Void) {
        _draft = State(initialValue: workflow)
        self.onSave = onSave
        self.onCancel = onCancel
    }

    private var isValid: Bool {
        !draft.keyword.trimmingCharacters(in: .whitespaces).isEmpty
            && !draft.title.trimmingCharacters(in: .whitespaces).isEmpty
            && !draft.payload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var payloadHint: String {
        switch draft.type {
        case .url: return "https://www.example.com/search?q={query}"
        case .script: return "echo \"参数：$WF_ARG\""
        case .appleScript: return "tell application \"Finder\" to activate"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("编辑工作流")
                        .font(.system(size: 17, weight: .bold))
                    Text("关键字触发，参数通过 {query} 传入")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                Spacer()
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                    Image(systemName: draft.icon.isEmpty ? "bolt.fill" : draft.icon)
                        .font(.system(size: 18))
                        .foregroundColor(.accentColor)
                }
                .frame(width: 38, height: 38)
            }

            HStack(spacing: 12) {
                field("关键字") {
                    TextField("例如 gh", text: $draft.keyword)
                        .textFieldStyle(.roundedBorder)
                }
                field("图标 (SF Symbol)") {
                    TextField("globe", text: $draft.icon)
                        .textFieldStyle(.roundedBorder)
                }
                .frame(width: 170)
            }

            field("标题") {
                TextField("显示在结果列表中的名称", text: $draft.title)
                    .textFieldStyle(.roundedBorder)
            }

            field("描述") {
                TextField("可选说明", text: $draft.subtitle)
                    .textFieldStyle(.roundedBorder)
            }

            field("类型") {
                Picker("", selection: $draft.type) {
                    ForEach(WorkflowType.allCases) { type in
                        Text(type.label).tag(type)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("内容")
                    .font(.system(size: 11.5, weight: .semibold))
                TextEditor(text: $draft.payload)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(height: 120)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor).opacity(0.7))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                    )
                    .overlay(alignment: .topLeading) {
                        if draft.payload.isEmpty {
                            Text(payloadHint)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(.secondary.opacity(0.65))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 16)
                                .allowsHitTesting(false)
                        }
                    }
            }

            if draft.type == .script {
                Toggle("捕获脚本输出并复制到剪贴板（同时大字号显示）", isOn: $draft.captureOutput)
                    .toggleStyle(.switch)
            }

            if draft.type == .url {
                Text("提示：网址中的 {query} 会被替换为用户输入；若没有 {query}，参数会直接拼接到末尾。")
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
            }

            Spacer(minLength: 0)

            HStack {
                Spacer()
                Button("取消", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("保存") {
                    var wf = draft
                    wf.keyword = wf.keyword
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .lowercased()
                        .replacingOccurrences(of: " ", with: "")
                    wf.title = wf.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    wf.subtitle = wf.subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    wf.icon = wf.icon.trimmingCharacters(in: .whitespaces)
                    if wf.icon.isEmpty { wf.icon = "bolt.fill" }
                    onSave(wf)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!isValid)
            }
        }
        .padding(22)
        .frame(width: 580, height: 545)
    }

    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 11.5, weight: .semibold))
            content()
        }
    }
}
