import AppKit
import ApplicationServices
import Carbon

public enum CaptureSource: Sendable {
    case accessibility
    case simulatedCopy
    case clipboardFallback
    case none
}

public struct CaptureResult: Sendable {
    public let rawText: String?
    public let source: CaptureSource
    public let hasAccessibilityPermission: Bool
    public let frontmostAppName: String?
}

@MainActor
public final class SelectionCaptureService {
    public static let shared = SelectionCaptureService()

    private init() {}

    public var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    public func promptAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    public func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Captures selected text from the currently active application (optimized for Apple Books).
    /// 1. Tries direct Accessibility kAXSelectedTextAttribute (zero clipboard disturbance).
    /// 2. Falls back to saving clipboard -> sending Cmd+C -> reading -> restoring clipboard.
    /// 3. If Accessibility isn't granted yet, falls back to reading current clipboard text.
    public func captureSelectedText() async -> CaptureResult {
        let frontApp = NSWorkspace.shared.frontmostApplication
        let frontAppName = frontApp?.localizedName
        let isSelfFrontmost = frontApp?.bundleIdentifier == Bundle.main.bundleIdentifier
        let hasPermission = isAccessibilityGranted

        if isSelfFrontmost {
            return CaptureResult(
                rawText: nil,
                source: .none,
                hasAccessibilityPermission: hasPermission,
                frontmostAppName: frontAppName
            )
        }

        if hasPermission {
            // Strategy 1: Direct AXSelectedText (works in many native/WebKit views without touching pasteboard)
            if let axText = readSelectedTextViaAccessibility(), !axText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return CaptureResult(
                    rawText: axText,
                    source: .accessibility,
                    hasAccessibilityPermission: true,
                    frontmostAppName: frontAppName
                )
            }

            // Strategy 2: Preserve pasteboard + synthesize Cmd+C (essential for Apple Books EPUB/PDF views)
            if let copiedText = await readSelectedTextViaSimulatedCopy() {
                return CaptureResult(
                    rawText: copiedText,
                    source: .simulatedCopy,
                    hasAccessibilityPermission: true,
                    frontmostAppName: frontAppName
                )
            }
        }

        // Strategy 3: Fallback to current clipboard text (lets users use Cmd+C then Hotkey immediately)
        if let clipboardText = NSPasteboard.general.string(forType: .string),
           !clipboardText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return CaptureResult(
                rawText: clipboardText,
                source: .clipboardFallback,
                hasAccessibilityPermission: hasPermission,
                frontmostAppName: frontAppName
            )
        }

        return CaptureResult(
            rawText: nil,
            source: .none,
            hasAccessibilityPermission: hasPermission,
            frontmostAppName: frontAppName
        )
    }

    private func readSelectedTextViaAccessibility() -> String? {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedObj: CFTypeRef?
        let focusStatus = AXUIElementCopyAttributeValue(
            systemWide,
            kAXFocusedUIElementAttribute as CFString,
            &focusedObj
        )
        guard focusStatus == .success, let focusedElement = focusedObj else {
            return nil
        }

        var selectedTextObj: CFTypeRef?
        let textStatus = AXUIElementCopyAttributeValue(
            focusedElement as! AXUIElement,
            kAXSelectedTextAttribute as CFString,
            &selectedTextObj
        )
        guard textStatus == .success, let text = selectedTextObj as? String else {
            return nil
        }
        return text
    }

    private func readSelectedTextViaSimulatedCopy() async -> String? {
        let pasteboard = NSPasteboard.general
        let savedItems = snapshotPasteboard(pasteboard)
        let baselineCount = pasteboard.changeCount

        // Give the user ~50ms to release the hotkey modifier keys before posting Cmd+C
        try? await Task.sleep(nanoseconds: 50_000_000)

        var copiedText: String? = nil

        for attempt in 0..<2 {
            postCommandC()

            // Poll pasteboard changeCount for up to 240ms per attempt
            let maxTicks = attempt == 0 ? 12 : 10
            for _ in 0..<maxTicks {
                try? await Task.sleep(nanoseconds: 20_000_000)
                if pasteboard.changeCount != baselineCount {
                    if let text = pasteboard.string(forType: .string),
                       !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        copiedText = text
                    }
                    break
                }
            }

            if copiedText != nil {
                break
            }
        }

        // Restore original clipboard content so we don't disrupt the user's clipboard
        if pasteboard.changeCount != baselineCount {
            restorePasteboard(pasteboard, items: savedItems)
        }

        return copiedText
    }

    private func postCommandC() {
        guard let source = CGEventSource(stateID: .privateState) else { return }
        let cKeyCode = CGKeyCode(kVK_ANSI_C)

        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: cKeyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: cKeyCode, keyDown: false) else {
            return
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand

        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }

    private func snapshotPasteboard(_ pasteboard: NSPasteboard) -> [[(NSPasteboard.PasteboardType, Data)]] {
        guard let items = pasteboard.pasteboardItems else { return [] }
        return items.map { item in
            item.types.compactMap { type in
                guard let data = item.data(forType: type) else { return nil }
                return (type, data)
            }
        }
    }

    private func restorePasteboard(_ pasteboard: NSPasteboard, items: [[(NSPasteboard.PasteboardType, Data)]]) {
        pasteboard.clearContents()
        guard !items.isEmpty else { return }

        let newItems: [NSPasteboardItem] = items.map { pairs in
            let pbItem = NSPasteboardItem()
            for (type, data) in pairs {
                pbItem.setData(data, forType: type)
            }
            return pbItem
        }
        pasteboard.writeObjects(newItems)
    }
}
