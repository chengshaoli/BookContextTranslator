import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var config: AppConfig
    @ObservedObject private var speech = SpeechService.shared
    @State private var showAPIKey: Bool = false
    @State private var isTesting: Bool = false
    @State private var testStatusMessage: String? = nil
    @State private var testSucceeded: Bool = false
    @State private var hasAccessibility: Bool = SelectionCaptureService.shared.isAccessibilityGranted

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            // Section 1: Provider & API
            GroupBox {
                VStack(alignment: .leading, spacing: 11) {
                    Picker("模型服务商", selection: Binding(
                        get: { config.provider },
                        set: { config.applyPreset($0) }
                    )) {
                        ForEach(ProviderPreset.allCases) { preset in
                            Text(preset.displayName).tag(preset)
                        }
                    }
                    .pickerStyle(.menu)

                    HStack {
                        Text("Base URL")
                            .frame(width: 82, alignment: .trailing)
                            .foregroundStyle(.secondary)
                        TextField("例如 https://api.deepseek.com/v1", text: $config.baseURL)
                            .textFieldStyle(.roundedBorder)
                    }

                    if config.provider.requiresAPIKey {
                        HStack {
                            Text("API Key")
                                .frame(width: 82, alignment: .trailing)
                                .foregroundStyle(.secondary)
                            Group {
                                if showAPIKey {
                                    TextField("请输入 API Key", text: $config.apiKey)
                                } else {
                                    SecureField("请输入 API Key", text: $config.apiKey)
                                }
                            }
                            .textFieldStyle(.roundedBorder)

                            Button {
                                showAPIKey.toggle()
                            } label: {
                                Image(systemName: showAPIKey ? "eye.slash" : "eye")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.borderless)
                            .help(showAPIKey ? "隐藏 API Key" : "显示 API Key")
                        }
                    }

                    HStack {
                        Text("模型名称")
                            .frame(width: 82, alignment: .trailing)
                            .foregroundStyle(.secondary)
                        TextField("例如 deepseek-chat / gpt-4o-mini", text: $config.model)
                            .textFieldStyle(.roundedBorder)
                    }

                    HStack {
                        Spacer().frame(width: 82)
                        Button {
                            runConnectionTest()
                        } label: {
                            if isTesting {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.mini)
                                    Text("测试连接中…")
                                }
                            } else {
                                Text("测试连接")
                            }
                        }
                        .disabled(isTesting)

                        if let status = testStatusMessage {
                            Text(status)
                                .font(.system(size: 11.5))
                                .foregroundStyle(testSucceeded ? .green : .red)
                                .lineLimit(2)
                        }
                    }
                }
                .padding(8)
            } label: {
                Label("大模型接口配置", systemImage: "cpu")
                    .font(.system(size: 13, weight: .semibold))
            }

            // Section 2: Hotkey & Book Context
            GroupBox {
                VStack(alignment: .leading, spacing: 11) {
                    Picker("全局划词快捷键", selection: $config.hotkey) {
                        ForEach(HotkeyPreset.allCases) { preset in
                            Text(preset.displayName).tag(preset)
                        }
                    }
                    .pickerStyle(.menu)

                    HStack(alignment: .top) {
                        Text("当前书目提示")
                            .frame(width: 82, alignment: .trailing)
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                        VStack(alignment: .leading, spacing: 4) {
                            TextField("可选，例如：Beyond Feelings（批判性思维与逻辑学）", text: $config.bookContextHint)
                                .textFieldStyle(.roundedBorder)
                            Text("注：在 Apple Books 中划词若包含摘录书名，会自动识别并补充到上下文中。")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .padding(8)
            } label: {
                Label("快捷键与阅读语境", systemImage: "keyboard")
                    .font(.system(size: 13, weight: .semibold))
            }

            // Section 3: Speech / Pronunciation
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Picker("发音口音", selection: $config.speechAccent) {
                            ForEach(SpeechAccent.allCases) { accent in
                                Text(accent.displayName).tag(accent)
                            }
                        }
                        .pickerStyle(.menu)

                        Picker("语速", selection: $config.speechSpeed) {
                            ForEach(SpeechSpeed.allCases) { speed in
                                Text(speed.displayName).tag(speed)
                            }
                        }
                        .pickerStyle(.menu)
                    }

                    HStack {
                        Text("当前音色：\(speech.activeVoiceDescription(for: config.speechAccent))")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        Spacer()

                        Button {
                            let sample = "Critical thinking requires examining our assumptions carefully."
                            speech.toggleSpeak(sample, accent: config.speechAccent, speed: config.speechSpeed)
                        } label: {
                            Label(speech.isSpeaking ? "停止试听" : "试听发音", systemImage: speech.isSpeaking ? "stop.fill" : "speaker.wave.2.fill")
                                .font(.system(size: 11))
                        }
                        .controlSize(.small)
                    }

                    Toggle("划词弹出翻译窗时自动朗读原文", isOn: $config.autoSpeakOnCapture)
                        .font(.system(size: 12))
                }
                .padding(8)
            } label: {
                Label("英语语音发音", systemImage: "speaker.wave.2")
                    .font(.system(size: 13, weight: .semibold))
            }

            // Section 4: Accessibility Permission
            GroupBox {
                HStack(spacing: 10) {
                    Image(systemName: hasAccessibility ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(hasAccessibility ? .green : .orange)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(hasAccessibility ? "辅助功能权限已开启" : "尚未开启辅助功能权限")
                            .font(.system(size: 12.5, weight: .medium))
                        Text(hasAccessibility
                             ? "已在 Apple Books 中启用划词一键取词（不覆盖剪贴板）"
                             : "开启后无需手动按 ⌘C，选中文字直接按 \(config.hotkey.shortLabel) 即可翻译")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if !hasAccessibility {
                        Button("前往开启") {
                            SelectionCaptureService.shared.promptAccessibilityPermission()
                            SelectionCaptureService.shared.openAccessibilitySettings()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }

                    Button("刷新") {
                        hasAccessibility = SelectionCaptureService.shared.isAccessibilityGranted
                    }
                    .controlSize(.small)
                }
                .padding(8)
            } label: {
                Label("macOS 划词权限", systemImage: "lock.shield")
                    .font(.system(size: 13, weight: .semibold))
            }
        }
        .padding(16)
        .frame(width: 500)
        .onAppear {
            hasAccessibility = SelectionCaptureService.shared.isAccessibilityGranted
        }
        .onDisappear {
            speech.stop()
        }
    }

    private func runConnectionTest() {
        isTesting = true
        testStatusMessage = nil
        let provider = config.provider
        let baseURL = config.baseURL
        let apiKey = config.apiKey
        let model = config.model

        Task {
            do {
                let elapsed = try await LLMTranslationClient.shared.testConnection(
                    provider: provider,
                    baseURL: baseURL,
                    apiKey: apiKey,
                    model: model
                )
                await MainActor.run {
                    self.isTesting = false
                    self.testSucceeded = true
                    self.testStatusMessage = String(format: "连接成功（%.1fs）", elapsed)
                }
            } catch {
                await MainActor.run {
                    self.isTesting = false
                    self.testSucceeded = false
                    self.testStatusMessage = error.localizedDescription
                }
            }
        }
    }
}
