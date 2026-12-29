import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private let hotKeyManager = HotKeyManager()
    private let viewModel = TranslatorViewModel()
    private var floatingPanelController: FloatingPanelController?
    private var settingsWindow: NSWindow?
    private var hotkeyMenuItem: NSMenuItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        floatingPanelController = FloatingPanelController(
            viewModel: viewModel,
            onOpenSettings: { [weak self] in
                self?.openSettings()
            }
        )

        setupMenuBar()
        registerCurrentHotkey()

        AppConfig.shared.onHotkeyChanged = { [weak self] _ in
            self?.registerCurrentHotkey()
        }

        // On first launch (unconfigured), open Settings so the user can enter their API key right away
        if !AppConfig.shared.isConfigured {
            openSettings()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeyManager.unregister()
    }

    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "book.pages", accessibilityDescription: "语境译读")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "语境译读 · Apple Books 上下文翻译助手"
        }

        let menu = NSMenu()

        let translateItem = NSMenuItem(title: "翻译剪贴板内容", action: #selector(translateClipboardAction), keyEquivalent: "")
        translateItem.target = self
        menu.addItem(translateItem)

        let openPanelItem = NSMenuItem(title: "打开悬浮翻译窗", action: #selector(openPanelAction), keyEquivalent: "")
        openPanelItem.target = self
        menu.addItem(openPanelItem)

        menu.addItem(.separator())

        let hotkeyInfo = NSMenuItem(title: "当前划词快捷键：\(AppConfig.shared.hotkey.shortLabel)", action: nil, keyEquivalent: "")
        hotkeyInfo.isEnabled = false
        menu.addItem(hotkeyInfo)
        self.hotkeyMenuItem = hotkeyInfo

        let settingsItem = NSMenuItem(title: "设置…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let permItem = NSMenuItem(title: "打开辅助功能权限设置", action: #selector(openAccessibilitySettings), keyEquivalent: "")
        permItem.target = self
        menu.addItem(permItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 语境译读", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        item.menu = menu
        self.statusItem = item
    }

    private func registerCurrentHotkey() {
        let preset = AppConfig.shared.hotkey
        hotkeyMenuItem?.title = "当前划词快捷键：\(preset.shortLabel)"
        hotKeyManager.register(preset: preset) { [weak self] in
            Task { @MainActor in
                await self?.handleGlobalHotkeyTriggered()
            }
        }
    }

    private func handleGlobalHotkeyTriggered() async {
        let captureResult = await SelectionCaptureService.shared.captureSelectedText()
        floatingPanelController?.showNearMouse()
        viewModel.handleCapture(captureResult)
    }

    @objc private func translateClipboardAction() {
        floatingPanelController?.showCentered()
        viewModel.translateFromClipboardManually()
    }

    @objc private func openPanelAction() {
        floatingPanelController?.showCentered()
    }

    @objc private func openAccessibilitySettings() {
        SelectionCaptureService.shared.promptAccessibilityPermission()
        SelectionCaptureService.shared.openAccessibilitySettings()
    }

    @objc func openSettings() {
        if let existing = settingsWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let settingsView = SettingsView(config: AppConfig.shared)
        let hostingController = NSHostingController(rootView: settingsView)

        let window = NSWindow(contentViewController: hostingController)
        window.title = "语境译读 · 设置"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()

        self.settingsWindow = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
