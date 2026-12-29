import AppKit
import SwiftUI

final class TranslatorFloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class FloatingPanelController {
    private let panel: TranslatorFloatingPanel
    private let viewModel: TranslatorViewModel
    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?

    var isVisible: Bool {
        panel.isVisible
    }

    init(viewModel: TranslatorViewModel, onOpenSettings: @escaping () -> Void) {
        self.viewModel = viewModel

        let initialRect = NSRect(x: 0, y: 0, width: 470, height: 480)
        let styleMask: NSWindow.StyleMask = [
            .nonactivatingPanel,
            .titled,
            .closable,
            .resizable,
            .fullSizeContentView
        ]

        let panel = TranslatorFloatingPanel(
            contentRect: initialRect,
            styleMask: styleMask,
            backing: .buffered,
            defer: false
        )

        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.isMovableByWindowBackground = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.minSize = NSSize(width: 420, height: 340)

        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true

        self.panel = panel

        let rootView = TranslatorView(
            viewModel: viewModel,
            config: AppConfig.shared,
            onOpenSettings: onOpenSettings,
            onClose: { [weak self] in
                self?.hide()
            }
        )

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hostingView

        installEventMonitors()
    }

    deinit {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
        }
    }

    func showNearMouse() {
        viewModel.refreshPermissionStatus()
        positionPanelNearMouse()
        panel.orderFrontRegardless()
        panel.makeKey()
    }

    func showCentered() {
        viewModel.refreshPermissionStatus()
        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let visible = screen.visibleFrame
            let size = panel.frame.size
            let x = visible.midX - size.width / 2
            let y = visible.midY - size.height / 2
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }
        panel.orderFrontRegardless()
        panel.makeKey()
    }

    func hide() {
        SpeechService.shared.stop()
        panel.orderOut(nil)
    }

    private func positionPanelNearMouse() {
        let mouseLocation = NSEvent.mouseLocation
        let targetScreen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first

        guard let screen = targetScreen else { return }

        let visibleFrame = screen.visibleFrame
        let size = panel.frame.size
        let margin: CGFloat = 16

        // Prefer placing slightly below-right of cursor, then clamp safely within screen bounds
        var x = mouseLocation.x + 14
        var y = mouseLocation.y - size.height - 14

        if x + size.width > visibleFrame.maxX - margin {
            x = mouseLocation.x - size.width - 14
        }
        if x < visibleFrame.minX + margin {
            x = visibleFrame.minX + margin
        }
        if x + size.width > visibleFrame.maxX - margin {
            x = max(visibleFrame.minX + margin, visibleFrame.maxX - size.width - margin)
        }

        if y < visibleFrame.minY + margin {
            y = mouseLocation.y + 18
        }
        if y + size.height > visibleFrame.maxY - margin {
            y = visibleFrame.maxY - size.height - margin
        }
        if y < visibleFrame.minY + margin {
            y = visibleFrame.minY + margin
        }

        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func installEventMonitors() {
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.panel.isVisible else { return }
                guard !AppConfig.shared.isPinned else { return }

                let clickLocation = NSEvent.mouseLocation
                if !self.panel.frame.contains(clickLocation) {
                    self.hide()
                }
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Escape key
                Task { @MainActor in
                    if let self, self.panel.isVisible {
                        self.hide()
                    }
                }
                return nil
            }
            return event
        }
    }
}
