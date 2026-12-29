import Foundation
import Carbon

public enum ProviderPreset: String, CaseIterable, Identifiable, Codable {
    case deepseek = "deepseek"
    case openai = "openai"
    case gemini = "gemini"
    case ollama = "ollama"
    case custom = "custom"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .deepseek: return "DeepSeek"
        case .openai: return "OpenAI"
        case .gemini: return "Google Gemini"
        case .ollama: return "Ollama（本地免费）"
        case .custom: return "自定义 OpenAI 兼容接口"
        }
    }

    public var defaultBaseURL: String {
        switch self {
        case .deepseek: return "https://api.deepseek.com/v1"
        case .openai: return "https://api.openai.com/v1"
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta/openai"
        case .ollama: return "http://localhost:11434/v1"
        case .custom: return ""
        }
    }

    public var defaultModel: String {
        switch self {
        case .deepseek: return "deepseek-chat"
        case .openai: return "gpt-4o-mini"
        case .gemini: return "gemini-2.5-flash"
        case .ollama: return "qwen2.5:7b"
        case .custom: return ""
        }
    }

    public var requiresAPIKey: Bool {
        self != .ollama
    }
}

public enum HotkeyPreset: String, CaseIterable, Identifiable, Codable {
    case optionT = "option_t"
    case optionD = "option_d"
    case controlOptionT = "ctrl_option_t"
    case commandShiftE = "cmd_shift_e"
    case commandShiftT = "cmd_shift_t"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .optionT: return "⌥ T（Option + T）"
        case .optionD: return "⌥ D（Option + D）"
        case .controlOptionT: return "⌃⌥ T（Control + Option + T）"
        case .commandShiftE: return "⌘⇧ E（Command + Shift + E）"
        case .commandShiftT: return "⌘⇧ T（Command + Shift + T）"
        }
    }

    public var shortLabel: String {
        switch self {
        case .optionT: return "⌥T"
        case .optionD: return "⌥D"
        case .controlOptionT: return "⌃⌥T"
        case .commandShiftE: return "⌘⇧E"
        case .commandShiftT: return "⌘⇧T"
        }
    }

    public var keyCode: UInt32 {
        switch self {
        case .optionT, .controlOptionT, .commandShiftT:
            return UInt32(kVK_ANSI_T)
        case .optionD:
            return UInt32(kVK_ANSI_D)
        case .commandShiftE:
            return UInt32(kVK_ANSI_E)
        }
    }

    public var carbonModifiers: UInt32 {
        switch self {
        case .optionT, .optionD:
            return UInt32(optionKey)
        case .controlOptionT:
            return UInt32(controlKey | optionKey)
        case .commandShiftE, .commandShiftT:
            return UInt32(cmdKey | shiftKey)
        }
    }
}

@MainActor
public final class AppConfig: ObservableObject {
    public static let shared = AppConfig()

    private enum Keys {
        static let provider = "bct.provider"
        static let baseURL = "bct.baseURL"
        static let apiKey = "bct.apiKey"
        static let model = "bct.model"
        static let hotkey = "bct.hotkey"
        static let bookContextHint = "bct.bookContextHint"
        static let isPinned = "bct.isPinned"
        static let speechAccent = "bct.speechAccent"
        static let speechSpeed = "bct.speechSpeed"
        static let autoSpeakOnCapture = "bct.autoSpeakOnCapture"
    }

    private let defaults = UserDefaults.standard

    @Published public var provider: ProviderPreset {
        didSet {
            defaults.set(provider.rawValue, forKey: Keys.provider)
        }
    }

    @Published public var baseURL: String {
        didSet {
            defaults.set(baseURL, forKey: Keys.baseURL)
        }
    }

    @Published public var apiKey: String {
        didSet {
            defaults.set(apiKey, forKey: Keys.apiKey)
        }
    }

    @Published public var model: String {
        didSet {
            defaults.set(model, forKey: Keys.model)
        }
    }

    @Published public var hotkey: HotkeyPreset {
        didSet {
            defaults.set(hotkey.rawValue, forKey: Keys.hotkey)
            onHotkeyChanged?(hotkey)
        }
    }

    @Published public var bookContextHint: String {
        didSet {
            defaults.set(bookContextHint, forKey: Keys.bookContextHint)
        }
    }

    @Published public var isPinned: Bool {
        didSet {
            defaults.set(isPinned, forKey: Keys.isPinned)
        }
    }

    @Published public var speechAccent: SpeechAccent {
        didSet {
            defaults.set(speechAccent.rawValue, forKey: Keys.speechAccent)
        }
    }

    @Published public var speechSpeed: SpeechSpeed {
        didSet {
            defaults.set(speechSpeed.rawValue, forKey: Keys.speechSpeed)
        }
    }

    @Published public var autoSpeakOnCapture: Bool {
        didSet {
            defaults.set(autoSpeakOnCapture, forKey: Keys.autoSpeakOnCapture)
        }
    }

    public var onHotkeyChanged: ((HotkeyPreset) -> Void)?

    public var isConfigured: Bool {
        let trimmedURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty, !trimmedModel.isEmpty else { return false }
        if provider.requiresAPIKey {
            return !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return true
    }

    private init() {
        let savedProvider = defaults.string(forKey: Keys.provider).flatMap(ProviderPreset.init(rawValue:)) ?? .deepseek
        self.provider = savedProvider
        self.baseURL = defaults.string(forKey: Keys.baseURL) ?? savedProvider.defaultBaseURL
        self.apiKey = defaults.string(forKey: Keys.apiKey) ?? ""
        self.model = defaults.string(forKey: Keys.model) ?? savedProvider.defaultModel
        self.hotkey = defaults.string(forKey: Keys.hotkey).flatMap(HotkeyPreset.init(rawValue:)) ?? .optionT
        self.bookContextHint = defaults.string(forKey: Keys.bookContextHint) ?? ""
        self.isPinned = defaults.bool(forKey: Keys.isPinned)
        self.speechAccent = defaults.string(forKey: Keys.speechAccent).flatMap(SpeechAccent.init(rawValue:)) ?? .enUS
        self.speechSpeed = defaults.string(forKey: Keys.speechSpeed).flatMap(SpeechSpeed.init(rawValue:)) ?? .normal
        self.autoSpeakOnCapture = defaults.bool(forKey: Keys.autoSpeakOnCapture)
    }

    public func applyPreset(_ preset: ProviderPreset) {
        self.provider = preset
        if preset != .custom {
            self.baseURL = preset.defaultBaseURL
            self.model = preset.defaultModel
        }
    }
}
