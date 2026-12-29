import Foundation
import AVFoundation

public enum SpeechAccent: String, CaseIterable, Identifiable, Codable {
    case enUS = "en-US"
    case enGB = "en-GB"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .enUS: return "美式英语 (US)"
        case .enGB: return "英式英语 (UK)"
        }
    }

    public var shortLabel: String {
        switch self {
        case .enUS: return "美"
        case .enGB: return "英"
        }
    }

    public var languageCode: String { rawValue }

    fileprivate var preferredVoiceNames: [String] {
        switch self {
        case .enUS:
            return ["Ava", "Zoe", "Samantha", "Nicky", "Aaron", "Allison", "Alex"]
        case .enGB:
            return ["Serena", "Daniel", "Jamie", "Martha", "Stephanie", "Arthur", "Kate"]
        }
    }
}

public enum SpeechSpeed: String, CaseIterable, Identifiable, Codable {
    case slow = "slow"
    case normal = "normal"
    case fast = "fast"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .slow: return "慢速（适合跟读）"
        case .normal: return "标准"
        case .fast: return "稍快"
        }
    }

    public var utteranceRate: Float {
        switch self {
        case .slow: return 0.39
        case .normal: return 0.48
        case .fast: return 0.56
        }
    }
}

@MainActor
public final class SpeechService: NSObject, ObservableObject {
    public static let shared = SpeechService()

    @Published public private(set) var isSpeaking: Bool = false
    @Published public private(set) var activeText: String? = nil

    private let synthesizer = AVSpeechSynthesizer()

    private override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// Toggles speech: if the exact same text is currently being spoken, stops it;
    /// otherwise stops any current utterance and speaks the new text.
    public func toggleSpeak(
        _ rawText: String,
        accent: SpeechAccent? = nil,
        speed: SpeechSpeed? = nil
    ) {
        let cleaned = sanitizeForSpeech(rawText)
        guard !cleaned.isEmpty else { return }

        if isSpeaking && activeText == cleaned {
            stop()
            return
        }
        speak(cleaned, accent: accent, speed: speed)
    }

    public func speak(
        _ rawText: String,
        accent: SpeechAccent? = nil,
        speed: SpeechSpeed? = nil
    ) {
        let cleaned = sanitizeForSpeech(rawText)
        guard !cleaned.isEmpty else { return }

        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let targetAccent = accent ?? AppConfig.shared.speechAccent
        let targetSpeed = speed ?? AppConfig.shared.speechSpeed

        let utterance = AVSpeechUtterance(string: cleaned)
        utterance.voice = bestVoice(for: targetAccent)
        utterance.rate = targetSpeed.utteranceRate
        utterance.pitchMultiplier = 1.0
        utterance.volume = 1.0

        activeText = cleaned
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    public func stop() {
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
        activeText = nil
    }

    public func isCurrentlySpeaking(_ rawText: String) -> Bool {
        let cleaned = sanitizeForSpeech(rawText)
        return isSpeaking && !cleaned.isEmpty && activeText == cleaned
    }

    public func activeVoiceDescription(for accent: SpeechAccent) -> String {
        guard let voice = bestVoice(for: accent) else {
            return "系统默认语音"
        }
        let qualityTag: String
        switch voice.quality {
        case .premium: qualityTag = "高保真"
        case .enhanced: qualityTag = "增强"
        default: qualityTag = "标准"
        }
        return "\(voice.name)（\(voice.language) · \(qualityTag)）"
    }

    private func bestVoice(for accent: SpeechAccent) -> AVSpeechSynthesisVoice? {
        let allVoices = AVSpeechSynthesisVoice.speechVoices()
        let matching = allVoices.filter {
            $0.language.lowercased() == accent.languageCode.lowercased()
        }

        if !matching.isEmpty {
            let sorted = matching.sorted { lhs, rhs in
                // 1. Higher quality (premium > enhanced > default)
                if lhs.quality.rawValue != rhs.quality.rawValue {
                    return lhs.quality.rawValue > rhs.quality.rawValue
                }
                // 2. Preferred natural voice ordering
                let lhsRank = preferredRank(name: lhs.name, accent: accent)
                let rhsRank = preferredRank(name: rhs.name, accent: accent)
                if lhsRank != rhsRank {
                    return lhsRank < rhsRank
                }
                return lhs.name < rhs.name
            }
            if let best = sorted.first {
                return best
            }
        }

        return AVSpeechSynthesisVoice(language: accent.languageCode)
            ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    private func preferredRank(name: String, accent: SpeechAccent) -> Int {
        for (idx, preferred) in accent.preferredVoiceNames.enumerated() {
            if name.localizedCaseInsensitiveContains(preferred) {
                return idx
            }
        }
        return Int.max
    }

    private func sanitizeForSpeech(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Extracts a pronounceable English word or short phrase from a Markdown vocabulary bullet,
    /// e.g. "**self-denial**（n. /.../）：**自我克制**" -> "self-denial".
    public static func extractLeadingEnglishTerm(from bulletMarkdown: String) -> String? {
        let trimmed = bulletMarkdown.trimmingCharacters(in: .whitespacesAndNewlines)
        let patterns = [
            #"^\*\*([^*]+)\*\*"#,
            #"^`([^`]+)`"#
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
                  let range = Range(match.range(at: 1), in: trimmed) else {
                continue
            }
            let candidate = String(trimmed[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            if isLikelyEnglishTerm(candidate) {
                return candidate
            }
        }
        return nil
    }

    private static func isLikelyEnglishTerm(_ text: String) -> Bool {
        guard !text.isEmpty, text.count <= 80 else { return false }
        let hasLatinLetter = text.unicodeScalars.contains { scalar in
            (scalar.value >= 65 && scalar.value <= 90) || (scalar.value >= 97 && scalar.value <= 122)
        }
        let hasCJK = text.unicodeScalars.contains { scalar in
            (0x4E00...0x9FFF).contains(scalar.value)
        }
        return hasLatinLetter && !hasCJK
    }
}

extension SpeechService: AVSpeechSynthesizerDelegate {
    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if self.activeText == utterance.speechString {
                self.isSpeaking = false
                self.activeText = nil
            }
        }
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if self.activeText == utterance.speechString {
                self.isSpeaking = false
                self.activeText = nil
            }
        }
    }
}
