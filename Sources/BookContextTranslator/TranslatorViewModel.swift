import Foundation
import AppKit

@MainActor
public final class TranslatorViewModel: ObservableObject {
    @Published public var sourceText: String = ""
    @Published public var detectedBookTitle: String? = nil
    @Published public var translationMarkdown: String = ""
    @Published public var isLoading: Bool = false
    @Published public var errorMessage: String? = nil
    @Published public var statusHint: String? = nil
    @Published public var hasAccessibilityPermission: Bool = SelectionCaptureService.shared.isAccessibilityGranted
    @Published public var copiedToast: Bool = false

    private var activeTask: Task<Void, Never>?

    public init() {}

    public func refreshPermissionStatus() {
        hasAccessibilityPermission = SelectionCaptureService.shared.isAccessibilityGranted
    }

    public func handleCapture(_ result: CaptureResult) {
        SpeechService.shared.stop()
        hasAccessibilityPermission = result.hasAccessibilityPermission

        guard let rawText = result.rawText,
              !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            activeTask?.cancel()
            isLoading = false
            errorMessage = nil
            statusHint = result.hasAccessibilityPermission
                ? "未检测到选中文本，可直接在上方粘贴或输入英文词句后点击翻译。"
                : "未开启辅助功能权限：请先按 ⌘C 复制书中的词句，再按快捷键（或在下方一键授权实现划词即译）。"
            return
        }

        let cleaned = AppleBooksCleaner.clean(rawText)
        self.sourceText = cleaned.text
        self.detectedBookTitle = cleaned.detectedBookTitle

        var hints: [String] = []
        if cleaned.wasAppleBooksExcerpt {
            hints.append("已自动去除 Apple Books 摘录版权尾巴")
        }
        if result.source == .clipboardFallback && !result.hasAccessibilityPermission {
            hints.append("来自剪贴板（授权辅助功能后无需手动 ⌘C）")
        }
        self.statusHint = hints.isEmpty ? nil : hints.joined(separator: " · ")

        startTranslation(text: cleaned.text, detectedBookTitle: cleaned.detectedBookTitle)
        if AppConfig.shared.autoSpeakOnCapture {
            SpeechService.shared.speak(cleaned.text)
        }
    }

    public func translateFromClipboardManually() {
        refreshPermissionStatus()
        if let text = NSPasteboard.general.string(forType: .string),
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let cleaned = AppleBooksCleaner.clean(text)
            self.sourceText = cleaned.text
            self.detectedBookTitle = cleaned.detectedBookTitle
            self.statusHint = cleaned.wasAppleBooksExcerpt
                ? "已从剪贴板读取并清理 Apple Books 摘录版权尾巴"
                : "已从剪贴板读取"
            startTranslation(text: cleaned.text, detectedBookTitle: cleaned.detectedBookTitle)
        } else {
            self.statusHint = "剪贴板为空，可在上方输入框粘贴英文词句后点击翻译。"
        }
    }

    public func retranslateCurrentText() {
        let cleaned = AppleBooksCleaner.clean(sourceText)
        guard !cleaned.text.isEmpty else {
            errorMessage = "请输入或粘贴需要翻译的英文词句。"
            return
        }
        if cleaned.wasAppleBooksExcerpt {
            sourceText = cleaned.text
            if let title = cleaned.detectedBookTitle {
                detectedBookTitle = title
            }
        }
        startTranslation(text: cleaned.text, detectedBookTitle: detectedBookTitle)
    }

    public func cancelTranslation() {
        activeTask?.cancel()
        activeTask = nil
        isLoading = false
    }

    public func copyTranslation() {
        let text = translationMarkdown.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        copiedToast = true
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            copiedToast = false
        }
    }

    private func startTranslation(text: String, detectedBookTitle: String?) {
        activeTask?.cancel()
        translationMarkdown = ""
        errorMessage = nil
        isLoading = true

        let config = AppConfig.shared
        let provider = config.provider
        let baseURL = config.baseURL
        let apiKey = config.apiKey
        let model = config.model
        let manualHint = config.bookContextHint

        activeTask = Task { [weak self] in
            guard let self else { return }
            do {
                _ = try await LLMTranslationClient.shared.streamContextualTranslation(
                    text: text,
                    bookTitle: detectedBookTitle,
                    bookContextHint: manualHint,
                    provider: provider,
                    baseURL: baseURL,
                    apiKey: apiKey,
                    model: model
                ) { [weak self] chunk in
                    self?.translationMarkdown += chunk
                }
                self.isLoading = false
            } catch is CancellationError {
                self.isLoading = false
            } catch {
                self.isLoading = false
                self.errorMessage = error.localizedDescription
            }
        }
    }
}
