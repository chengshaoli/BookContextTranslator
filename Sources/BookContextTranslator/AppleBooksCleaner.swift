import Foundation

public struct CleanedExcerpt: Equatable, Sendable {
    public let text: String
    public let detectedBookTitle: String?
    public let wasAppleBooksExcerpt: Bool

    public init(text: String, detectedBookTitle: String?, wasAppleBooksExcerpt: Bool) {
        self.text = text
        self.detectedBookTitle = detectedBookTitle
        self.wasAppleBooksExcerpt = wasAppleBooksExcerpt
    }
}

public enum AppleBooksCleaner {
    /// Cleans copied text from Apple Books (and PDF/EPUB line wrapping),
    /// stripping copyright/excerpt footers while extracting the book title as extra context.
    public static func clean(_ rawInput: String) -> CleanedExcerpt {
        let normalizedNewlines = rawInput
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !normalizedNewlines.isEmpty else {
            return CleanedExcerpt(text: "", detectedBookTitle: nil, wasAppleBooksExcerpt: false)
        }

        var body = normalizedNewlines
        var bookTitle: String? = nil
        var isAppleBooks = false

        // Pattern 1: Standard multiline Apple Books excerpt footer (Chinese & English)
        // Example:
        // “...”
        //
        // 摘录来自
        // Beyond Feelings
        // Vincent Ryan Ruggiero
        // https://...
        // 此材料可能受版权保护。
        let multilineMarkers = [
            "\n\n摘录来自\n",
            "\n摘录来自\n",
            "\n\n摘錄來自\n",
            "\n摘錄來自\n",
            "\n\nExcerpt From\n",
            "\nExcerpt From\n"
        ]

        for marker in multilineMarkers {
            if let range = body.range(of: marker, options: .backwards) {
                let footer = String(body[range.upperBound...])
                if isLikelyAppleBooksFooter(footer) {
                    isAppleBooks = true
                    body = String(body[..<range.lowerBound])
                    bookTitle = extractMultilineBookTitle(from: footer)
                    break
                }
            }
        }

        // Pattern 2: Single-line Apple Books citation format
        // Example:
        // 摘录来自: Author. “Book Title”. Apple Books.
        // Excerpt From: Author. “Book Title.” Apple Books.
        if !isAppleBooks {
            let inlineMarkers = [
                "\n\n摘录来自:",
                "\n\n摘录来自：",
                "\n摘录来自:",
                "\n摘录来自：",
                "\n\n摘錄來自:",
                "\n\n摘錄來自：",
                "\n\nExcerpt From:",
                "\nExcerpt From:"
            ]
            for marker in inlineMarkers {
                if let range = body.range(of: marker, options: .backwards) {
                    let footer = String(body[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                    isAppleBooks = true
                    body = String(body[..<range.lowerBound])
                    bookTitle = extractInlineBookTitle(from: footer)
                    break
                }
            }
        }

        body = body.trimmingCharacters(in: .whitespacesAndNewlines)

        // Apple Books automatically wraps copied excerpts in smart quotes (“...”)
        if isAppleBooks {
            body = stripOuterQuotes(body)
        }

        body = normalizeReadingText(body)

        return CleanedExcerpt(
            text: body,
            detectedBookTitle: bookTitle?.isEmpty == true ? nil : bookTitle,
            wasAppleBooksExcerpt: isAppleBooks
        )
    }

    private static func isLikelyAppleBooksFooter(_ footer: String) -> Bool {
        let lower = footer.lowercased()
        let signals = [
            "此材料可能受版权保护",
            "此资料可能受版权保护",
            "此材料可能受版權保護",
            "this material may be protected by copyright",
            "books.apple.com",
            "itunes.apple.com",
            "apple books"
        ]
        if signals.contains(where: { lower.contains($0) }) {
            return true
        }
        // Even without URL/copyright line, 1-4 short metadata lines right after "Excerpt From" / "摘录来自"
        let lines = footer
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return !lines.isEmpty && lines.count <= 5
    }

    private static func extractMultilineBookTitle(from footer: String) -> String? {
        let lines = footer
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        for line in lines {
            let lower = line.lowercased()
            if lower.hasPrefix("http://") || lower.hasPrefix("https://") { continue }
            if lower.contains("版权保护") || lower.contains("版權保護") || lower.contains("copyright") { continue }
            return line
        }
        return nil
    }

    private static func extractInlineBookTitle(from footer: String) -> String? {
        // Look for quoted title like “Beyond Feelings” or "Beyond Feelings"
        let patterns = [
            #"“([^”]+)”"#,
            #"「([^」]+)」"#,
            #"《([^》]+)》"#,
            #""([^"]+)""#
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: footer, range: NSRange(footer.startIndex..., in: footer)),
               let range = Range(match.range(at: 1), in: footer) {
                let candidate = String(footer[range])
                    .trimmingCharacters(in: CharacterSet(charactersIn: " .。"))
                if !candidate.isEmpty {
                    return candidate
                }
            }
        }
        return footer.components(separatedBy: .newlines).first?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stripOuterQuotes(_ text: String) -> String {
        let pairs: [(Character, Character)] = [
            ("“", "”"),
            ("\"", "\""),
            ("「", "」")
        ]
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for (open, close) in pairs {
            if result.first == open && result.last == close && result.count >= 2 {
                result = String(result.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
        }
        return result
    }

    private static func normalizeReadingText(_ text: String) -> String {
        // Rejoin English words split with a hyphen across PDF/EPUB line breaks (e.g. "criti-\ncal" -> "critical")
        var cleaned = text.replacingOccurrences(
            of: #"([A-Za-z])-\n([A-Za-z])"#,
            with: "$1$2",
            options: .regularExpression
        )

        // Preserve double newlines (paragraph breaks), collapse single visual line wraps into spaces
        let paragraphPlaceholder = "<<<BCT_PARA>>>"
        cleaned = cleaned.replacingOccurrences(
            of: #"\n{2,}"#,
            with: paragraphPlaceholder,
            options: .regularExpression
        )
        cleaned = cleaned.replacingOccurrences(of: "\n", with: " ")
        cleaned = cleaned.replacingOccurrences(
            of: #"[ \t]{2,}"#,
            with: " ",
            options: .regularExpression
        )
        cleaned = cleaned.replacingOccurrences(of: paragraphPlaceholder, with: "\n\n")
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
