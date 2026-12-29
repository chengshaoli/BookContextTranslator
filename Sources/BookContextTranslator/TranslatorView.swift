import SwiftUI
import AppKit

struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

struct TranslatorView: View {
    @ObservedObject var viewModel: TranslatorViewModel
    @ObservedObject var config: AppConfig
    @ObservedObject var speech: SpeechService = .shared
    var onOpenSettings: () -> Void
    var onClose: () -> Void

    @State private var isEditingSource: Bool = false

    private var isSpeakingSource: Bool {
        speech.isCurrentlySpeaking(viewModel.sourceText)
    }

    private var activeBookBadge: String? {
        if let detected = viewModel.detectedBookTitle, !detected.isEmpty {
            return detected
        }
        let hint = config.bookContextHint.trimmingCharacters(in: .whitespacesAndNewlines)
        return hint.isEmpty ? nil : hint
    }

    var body: some View {
        ZStack {
            VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow)

            VStack(spacing: 0) {
                headerBar
                Divider().opacity(0.35)

                if !viewModel.hasAccessibilityPermission {
                    accessibilityBanner
                    Divider().opacity(0.25)
                }

                sourceSection
                Divider().opacity(0.3)

                resultSection

                Divider().opacity(0.35)
                footerBar
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
        )
        .frame(minWidth: 420, idealWidth: 470, maxWidth: 680, minHeight: 340, idealHeight: 480, maxHeight: 760)
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "book.pages.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.tint)

            Text("语境译读")
                .font(.system(size: 13, weight: .semibold))

            if let badge = activeBookBadge {
                HStack(spacing: 4) {
                    Image(systemName: "bookmark.fill")
                        .font(.system(size: 9))
                    Text(badge)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Color.primary.opacity(0.07), in: Capsule())
                .frame(maxWidth: 200, alignment: .leading)
                .help("当前上下文书籍：\(badge)")
            }

            Spacer(minLength: 4)

            Button {
                config.isPinned.toggle()
            } label: {
                Image(systemName: config.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(config.isPinned ? Color.accentColor : Color.secondary)
                    .frame(width: 24, height: 24)
                    .background(
                        config.isPinned ? Color.accentColor.opacity(0.14) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 6)
                    )
            }
            .buttonStyle(.plain)
            .help(config.isPinned ? "已固定窗口（点外部不自动收起）" : "固定窗口")

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .help("打开设置")

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .help("关闭 (Esc)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var accessibilityBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 11))
                .foregroundStyle(.orange)

            Text("授权「辅助功能」后，在图书里划词按 \(config.hotkey.shortLabel) 即可直译（无需先 ⌘C）")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(2)

            Spacer(minLength: 4)

            Button("去授权") {
                SelectionCaptureService.shared.promptAccessibilityPermission()
                SelectionCaptureService.shared.openAccessibilitySettings()
            }
            .font(.system(size: 11, weight: .medium))
            .buttonStyle(.bordered)
            .controlSize(.mini)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(Color.orange.opacity(0.08))
    }

    private var sourceSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("原文")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)

                if let hint = viewModel.statusHint {
                    Text("· \(hint)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                Spacer()

                if !viewModel.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button {
                        config.speechAccent = (config.speechAccent == .enUS) ? .enGB : .enUS
                        if isSpeakingSource {
                            speech.speak(viewModel.sourceText, accent: config.speechAccent)
                        }
                    } label: {
                        Text(config.speechAccent.shortLabel)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.07), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("切换发音口音（当前：\(config.speechAccent.displayName)）")

                    Button {
                        speech.toggleSpeak(viewModel.sourceText)
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: isSpeakingSource ? "stop.circle.fill" : "speaker.wave.2.fill")
                                .font(.system(size: 11))
                            Text(isSpeakingSource ? "停止" : "朗读")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(isSpeakingSource ? Color.accentColor : Color.primary.opacity(0.85))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(
                            isSpeakingSource ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.07),
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut("l", modifiers: .command)
                    .help(isSpeakingSource ? "停止朗读 (⌘L)" : "朗读选中原文 (⌘L)")
                }

                Button {
                    isEditingSource.toggle()
                } label: {
                    Text(isEditingSource ? "完成" : "编辑/粘贴")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            if isEditingSource || viewModel.sourceText.isEmpty {
                VStack(alignment: .trailing, spacing: 6) {
                    TextEditor(text: $viewModel.sourceText)
                        .font(.system(size: 12.5))
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(minHeight: 54, maxHeight: 110)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.8)
                        )

                    HStack(spacing: 8) {
                        Button("读取剪贴板") {
                            viewModel.translateFromClipboardManually()
                            isEditingSource = false
                        }
                        .controlSize(.small)
                        .buttonStyle(.bordered)

                        Button("开始语境翻译") {
                            isEditingSource = false
                            viewModel.retranslateCurrentText()
                        }
                        .controlSize(.small)
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.return, modifiers: .command)
                    }
                }
            } else {
                ScrollView {
                    Text(viewModel.sourceText)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lineSpacing(3)
                }
                .frame(maxHeight: 82)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Color.primary.opacity(0.025))
    }

    private var resultSection: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let error = viewModel.errorMessage {
                        errorCard(error)
                    } else if viewModel.translationMarkdown.isEmpty && viewModel.isLoading {
                        loadingPlaceholder
                    } else if viewModel.translationMarkdown.isEmpty {
                        emptyPlaceholder
                    } else {
                        StructuredMarkdownView(markdown: viewModel.translationMarkdown)
                            .textSelection(.enabled)

                        if viewModel.isLoading {
                            HStack(spacing: 6) {
                                ProgressView()
                                    .controlSize(.mini)
                                Text("正在结合上下文精讲…")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.top, 2)
                        }
                    }
                    Color.clear.frame(height: 1).id("bottomAnchor")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: viewModel.translationMarkdown) { _ in
                if viewModel.isLoading {
                    proxy.scrollTo("bottomAnchor", anchor: .bottom)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(message)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                Button("打开模型设置") {
                    onOpenSettings()
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)

                Button("重试") {
                    viewModel.retranslateCurrentText()
                }
                .controlSize(.small)
                .buttonStyle(.bordered)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
    }

    private var loadingPlaceholder: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text("正在结合上下文理解词句…")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var emptyPlaceholder: some View {
        VStack(spacing: 8) {
            Image(systemName: "text.book.closed")
                .font(.system(size: 24))
                .foregroundStyle(.tertiary)
            Text("在 Apple Books 中选中一句或一段英文，按下 \(config.hotkey.shortLabel)")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Text("将自动给出贴合语境的译文，并挑出难词与熟词僻义精讲")
                .font(.system(size: 11.5))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
    }

    private var footerBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Circle()
                    .fill(config.isConfigured ? Color.green.opacity(0.85) : Color.orange)
                    .frame(width: 6, height: 6)
                Text(config.model.isEmpty ? config.provider.displayName : config.model)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Text("· 快捷键 \(config.hotkey.shortLabel)")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)

            Spacer()

            if viewModel.isLoading {
                Button("停止") {
                    viewModel.cancelTranslation()
                }
                .controlSize(.small)
                .buttonStyle(.bordered)
            } else {
                Button {
                    viewModel.retranslateCurrentText()
                } label: {
                    Label("重新生成", systemImage: "arrow.clockwise")
                        .font(.system(size: 11))
                }
                .controlSize(.small)
                .buttonStyle(.bordered)
                .disabled(viewModel.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button {
                    viewModel.copyTranslation()
                } label: {
                    Label(viewModel.copiedToast ? "已复制" : "复制结果", systemImage: viewModel.copiedToast ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11))
                }
                .controlSize(.small)
                .buttonStyle(.bordered)
                .disabled(viewModel.translationMarkdown.isEmpty)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}

/// Renders structured Markdown headings (###), bullet items (- / *), and inline bold/code nicely in SwiftUI.
struct StructuredMarkdownView: View {
    let markdown: String
    @ObservedObject private var speech = SpeechService.shared

    private enum Block: Identifiable {
        case heading(id: Int, title: String)
        case bullet(id: Int, text: String)
        case paragraph(id: Int, text: String)

        var id: Int {
            switch self {
            case .heading(let id, _): return id
            case .bullet(let id, _): return id
            case .paragraph(let id, _): return id
            }
        }
    }

    private var blocks: [Block] {
        let lines = markdown.components(separatedBy: .newlines)
        var result: [Block] = []
        var idCounter = 0
        var paragraphBuffer: [String] = []

        func flushParagraph() {
            let joined = paragraphBuffer.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty {
                result.append(.paragraph(id: idCounter, text: joined))
                idCounter += 1
            }
            paragraphBuffer.removeAll()
        }

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                flushParagraph()
                continue
            }

            if line.hasPrefix("### ") || line.hasPrefix("## ") || line.hasPrefix("# ") {
                flushParagraph()
                let title = line.replacingOccurrences(of: #"^#{1,3}\s+"#, with: "", options: .regularExpression)
                result.append(.heading(id: idCounter, title: title))
                idCounter += 1
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("• ") {
                flushParagraph()
                let content = String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                result.append(.bullet(id: idCounter, text: content))
                idCounter += 1
            } else {
                paragraphBuffer.append(line)
            }
        }
        flushParagraph()
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(blocks) { block in
                switch block {
                case .heading(_, let title):
                    HStack(spacing: 6) {
                        Image(systemName: iconForHeading(title))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.tint)
                        Text(title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.primary)
                    }
                    .padding(.top, 4)

                case .bullet(_, let text):
                    let speakableTerm = SpeechService.extractLeadingEnglishTerm(from: text)
                    let isTermSpeaking = speakableTerm.map { speech.isCurrentlySpeaking($0) } ?? false

                    HStack(alignment: .top, spacing: 7) {
                        if let term = speakableTerm {
                            Button {
                                speech.toggleSpeak(term)
                            } label: {
                                Image(systemName: isTermSpeaking ? "stop.circle.fill" : "speaker.wave.2")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(isTermSpeaking ? Color.accentColor : Color.accentColor.opacity(0.85))
                                    .frame(width: 18, height: 18)
                                    .background(
                                        isTermSpeaking ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.06),
                                        in: Circle()
                                    )
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 1)
                            .help("朗读：\(term)")
                        } else {
                            Text("•")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.tint)
                                .padding(.top, 1)
                        }
                        inlineMarkdownText(text)
                            .font(.system(size: 13))
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, 2)

                case .paragraph(_, let text):
                    inlineMarkdownText(text)
                        .font(.system(size: 13.5))
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func inlineMarkdownText(_ raw: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: raw,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attributed)
        }
        return Text(raw)
    }

    private func iconForHeading(_ title: String) -> String {
        if title.contains("译文") { return "text.quote" }
        if title.contains("难词") || title.contains("词") { return "sparkles" }
        if title.contains("句式") || title.contains("逻辑") { return "lightbulb" }
        return "bookmark"
    }
}
