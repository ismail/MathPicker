import AppKit
import CoreText
import MathPickerCore
import ServiceManagement
import SwiftUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let openNearCursorKey = "MathPicker.OpenNearCursor"

    private let viewModel = PickerViewModel()
    private let tooltipModel = HoverTooltipModel()
    private let hotKey = GlobalHotKey()
    private var panel: FloatingPickerPanel?
    private var statusItem: NSStatusItem?
    private var previousApplication: NSRunningApplication?
    private var workspaceObserver: NSObjectProtocol?
    private var pasteTask: Task<Void, Never>?
    private var hasPromptedForAccessibility = false

    private var openNearCursor: Bool {
        get {
            if UserDefaults.standard.object(forKey: Self.openNearCursorKey) == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: Self.openNearCursorKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: Self.openNearCursorKey)
        }
    }

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        captureFrontmostAppIfExternal()
        observeActiveApplications()
        setupMainMenu()
        setupStatusItem()
        setupFloatingPanel()
        registerGlobalShortcut()
        showPanel(focusSearch: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKey.unregister()
        pasteTask?.cancel()
        if let workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel(focusSearch: true)
        return true
    }

    // MARK: - Panel Setup

    private func setupFloatingPanel() {
        let defaultSize = NSSize(width: 360, height: 460)
        let origin: NSPoint
        if let screen = NSScreen.main {
            let visible = screen.visibleFrame
            origin = NSPoint(
                x: visible.midX - defaultSize.width / 2,
                y: visible.midY - defaultSize.height / 2 + 40
            )
        } else {
            origin = NSPoint(x: 240, y: 240)
        }

        let contentView = PickerContentView(
            viewModel: viewModel,
            tooltipModel: tooltipModel,
            onRequestKeyFocus: { [weak self] in
                self?.panel?.makeKey()
            }
        )

        let panel = FloatingPickerPanel(
            contentRect: NSRect(origin: origin, size: defaultSize),
            rootView: contentView
        )

        panel.onEscapePressed = { [weak self] in
            guard let self else { return }
            if !self.viewModel.query.isEmpty {
                self.viewModel.clearQuery()
                self.viewModel.requestSearchFocus()
            } else {
                self.hidePanel()
            }
        }

        panel.isQueryEmpty = { [weak self] in
            self?.viewModel.query.isEmpty ?? true
        }

        panel.onGridKeyAction = { [weak self] action in
            guard let self else { return }
            switch action {
            case .moveHorizontal(let delta):
                self.viewModel.moveSelectionHorizontal(by: delta)
            case .moveVertical(let rows):
                self.viewModel.moveSelectionVertical(rows: rows)
            case .copySelected:
                self.viewModel.chooseSelected(action: .copyToClipboard)
            case .insertSelected:
                self.viewModel.chooseSelected(action: .insertDirectly)
            }
        }

        viewModel.onSymbolChosen = { [weak self] symbol, action in
            self?.handleSymbolChosen(symbol, action: action)
        }

        self.panel = panel
    }

    private func captureFrontmostAppIfExternal() {
        let myPID = ProcessInfo.processInfo.processIdentifier
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != myPID {
            previousApplication = front
        }
    }

    private func observeActiveApplications() {
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            Task { @MainActor [weak self] in
                guard let self, let app else { return }
                if app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                    self.previousApplication = app
                }
            }
        }
    }

    private func handleSymbolChosen(_ symbol: MathSymbol, action: SelectionAction) {
        let targetApp = previousApplication
        let wasActive = NSApp.isActive
        let glyph = symbol.glyph

        hidePanel()
        viewModel.clearQuery()

        if action == .copyToClipboard {
            if wasActive {
                targetApp?.activate()
            }
            return
        }

        if !AutoPaster.isAccessibilityGranted {
            if !hasPromptedForAccessibility {
                hasPromptedForAccessibility = true
                AutoPaster.promptToEnableAccessibility()
            } else if wasActive {
                targetApp?.activate()
            }
            return
        }

        if wasActive {
            targetApp?.activate()
        }

        pasteTask?.cancel()
        pasteTask = Task { @MainActor in
            if wasActive, let targetApp {
                // Wait briefly for the previous application to become active before typing the symbol.
                for _ in 0..<15 {
                    guard !Task.isCancelled else { return }
                    if targetApp.isActive {
                        break
                    }
                    try? await Task.sleep(for: .milliseconds(15))
                }
                try? await Task.sleep(for: .milliseconds(30))
            } else {
                // Non-activating click: target window is already active; short beat after panel dismissal.
                try? await Task.sleep(for: .milliseconds(35))
            }

            guard !Task.isCancelled else { return }
            await AutoPaster.insertIntoActiveWindow(glyph)
        }
    }

    private func showPanel(focusSearch: Bool) {
        guard let panel else { return }
        captureFrontmostAppIfExternal()

        if openNearCursor {
            // Query focused caret bounds *before* MathPicker activates.
            let targetOrigin = CaretPositioner.bestOrigin(for: panel.frame.size)
            panel.setFrameOrigin(targetOrigin)
        }

        if focusSearch {
            NSApp.activate()
            panel.makeKeyAndOrderFront(nil)
            viewModel.requestSearchFocus()
        } else {
            panel.orderFrontRegardless()
        }
    }

    private func hidePanel() {
        tooltipModel.hideAll()
        panel?.orderOut(nil)
    }

    @objc private func togglePanel() {
        guard let panel else { return }
        if panel.isVisible {
            hidePanel()
        } else {
            showPanel(focusSearch: true)
        }
    }

    @objc private func focusSearchField() {
        showPanel(focusSearch: true)
    }

    @objc private func clearRecentsAction() {
        viewModel.clearRecents()
    }

    @objc private func requestAccessibilityAction() {
        AutoPaster.registerForAccessibility(promptSystemDialog: true)
        AutoPaster.openAccessibilitySettings()
    }

    @objc private func toggleOpenNearCursorAction() {
        openNearCursor.toggle()
    }

    @objc private func toggleLaunchAtLoginAction() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
                if service.status == .requiresApproval,
                   let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
                    NSWorkspace.shared.open(url)
                }
            }
        } catch {
            NSApp.activate()
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Could Not Update Launch at Login"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    // MARK: - Global Hot Key

    private func registerGlobalShortcut() {
        hotKey.register { [weak self] in
            self?.togglePanel()
        }
    }

    // MARK: - Menu Bar Status Item

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = makeStatusBarIcon()
            button.toolTip = "MathPicker (⌃⌥Space)"
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        statusItem = item
    }

    private func makeStatusBarIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let fontSize: CGFloat = 15.5
            let font = NSFont(name: "STIXTwoMath-Regular", size: fontSize)
                ?? NSFont(name: "TimesNewRomanPS-ItalicMT", size: fontSize)
                ?? NSFont.systemFont(ofSize: fontSize, weight: .medium)
            let glyph = font.fontName == "STIXTwoMath-Regular" ? "\u{1D715}" : "∂"
            let attr = NSAttributedString(
                string: glyph,
                attributes: [
                    .font: font,
                    .foregroundColor: NSColor.black,
                ]
            )
            let line = CTLineCreateWithAttributedString(attr)
            let bounds = CTLineGetImageBounds(line, ctx)
            ctx.textMatrix = .identity
            ctx.textPosition = CGPoint(
                x: rect.midX - bounds.midX,
                y: rect.midY - bounds.midY
            )
            CTLineDraw(line, ctx)
            return true
        }
        image.isTemplate = true
        return image
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            togglePanel()
            return
        }

        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            let menu = NSMenu()
            let isVisible = panel?.isVisible ?? false
            let toggleItem = NSMenuItem(
                title: isVisible ? "Hide MathPicker" : "Show MathPicker",
                action: #selector(togglePanel),
                keyEquivalent: ""
            )
            toggleItem.target = self
            menu.addItem(toggleItem)

            let hintItem = NSMenuItem(title: "Global Shortcut: ⌃⌥Space", action: nil, keyEquivalent: "")
            hintItem.isEnabled = false
            menu.addItem(hintItem)

            if AutoPaster.isAccessibilityGranted {
                let accessItem = NSMenuItem(title: "Auto-Insert: Enabled", action: nil, keyEquivalent: "")
                accessItem.isEnabled = false
                menu.addItem(accessItem)
            } else {
                let accessItem = NSMenuItem(
                    title: "Enable Auto-Insert (Accessibility)…",
                    action: #selector(requestAccessibilityAction),
                    keyEquivalent: ""
                )
                accessItem.target = self
                menu.addItem(accessItem)
            }

            menu.addItem(.separator())

            let cursorItem = NSMenuItem(
                title: "Open Near Cursor",
                action: #selector(toggleOpenNearCursorAction),
                keyEquivalent: ""
            )
            cursorItem.target = self
            cursorItem.state = openNearCursor ? .on : .off
            menu.addItem(cursorItem)

            let loginItem = NSMenuItem(
                title: "Launch at Login",
                action: #selector(toggleLaunchAtLoginAction),
                keyEquivalent: ""
            )
            loginItem.target = self
            loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
            menu.addItem(loginItem)

            menu.addItem(.separator())

            let clearItem = NSMenuItem(
                title: "Clear Recently Used",
                action: #selector(clearRecentsAction),
                keyEquivalent: ""
            )
            clearItem.target = self
            clearItem.isEnabled = !viewModel.recentSymbols.isEmpty
            menu.addItem(clearItem)

            menu.addItem(.separator())

            let quitItem = NSMenuItem(
                title: "Quit MathPicker",
                action: #selector(NSApplication.terminate(_:)),
                keyEquivalent: "q"
            )
            menu.addItem(quitItem)

            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
        } else {
            togglePanel()
        }
    }

    // MARK: - Standard Application Menu

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        let toggleItem = NSMenuItem(title: "Toggle MathPicker", action: #selector(togglePanel), keyEquivalent: "m")
        toggleItem.keyEquivalentModifierMask = [.command, .shift]
        toggleItem.target = self
        appMenu.addItem(toggleItem)
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Hide MathPicker", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Quit MathPicker", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"))
        editMenu.addItem(NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "Z"))
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editMenu.addItem(.separator())
        let findItem = NSMenuItem(title: "Focus Search", action: #selector(focusSearchField), keyEquivalent: "f")
        findItem.target = self
        editMenu.addItem(findItem)
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }
}
