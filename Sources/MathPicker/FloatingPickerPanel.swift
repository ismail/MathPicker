import AppKit
import SwiftUI

/// Hosting view that allows single-click actions even when the floating panel is not the active app window.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}

enum GridKeyAction {
    case moveHorizontal(Int)
    case moveVertical(Int)
    case copySelected
    case insertSelected
}

/// Floating utility panel modeled after the macOS Emoji Picker (Character Viewer).
final class FloatingPickerPanel: NSPanel {
    var onEscapePressed: (() -> Void)?
    var onGridKeyAction: ((GridKeyAction) -> Void)?
    var isQueryEmpty: (() -> Bool)?

    private var localKeyMonitor: Any?

    init<Content: View>(
        contentRect: NSRect,
        rootView: Content
    ) {
        super.init(
            contentRect: contentRect,
            styleMask: [
                .titled,
                .closable,
                .resizable,
                .fullSizeContentView,
                .nonactivatingPanel
            ],
            backing: .buffered,
            defer: false
        )

        title = "MathPicker"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isFloatingPanel = true
        level = .floating
        hidesOnDeactivate = false
        allowsToolTipsWhenApplicationIsInactive = true
        isReleasedWhenClosed = false
        isMovableByWindowBackground = true
        becomesKeyOnlyIfNeeded = true
        animationBehavior = .utilityWindow
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        minSize = NSSize(width: 320, height: 340)
        maxSize = NSSize(width: 560, height: 760)
        backgroundColor = .clear
        isOpaque = false

        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true

        let backdrop = NSVisualEffectView(frame: NSRect(origin: .zero, size: contentRect.size))
        backdrop.material = .popover
        backdrop.blendingMode = .behindWindow
        backdrop.state = .active
        backdrop.autoresizingMask = [.width, .height]

        let hostingView = FirstClickHostingView(rootView: rootView)
        hostingView.frame = backdrop.bounds
        hostingView.autoresizingMask = [.width, .height]
        backdrop.addSubview(hostingView)

        contentView = backdrop

        setFrameAutosaveName("MathPickerFloatingPanelFrame")
        installKeyMonitor()
    }

    isolated deinit {
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
        }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onEscapePressed?()
    }

    private func hasSelectedTextInFieldEditor() -> Bool {
        guard let textView = firstResponder as? NSTextView else {
            return false
        }
        return textView.selectedRange().length > 0
    }

    private func installKeyMonitor() {
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isKeyWindow else {
                return event
            }

            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

            // Cmd+C copies the highlighted symbol unless the user has text selected in the search box.
            if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "c" {
                if !self.hasSelectedTextInFieldEditor() {
                    self.onGridKeyAction?(.copySelected)
                    return nil
                }
                return event
            }

            // Option+Return copies the highlighted symbol to clipboard instead of direct insert.
            if modifiers == .option, event.keyCode == 36 || event.keyCode == 76 {
                self.onGridKeyAction?(.copySelected)
                return nil
            }

            // Option+Left / Option+Right navigates tiles even while typing a query.
            if modifiers == .option {
                switch event.keyCode {
                case 123: // Left
                    self.onGridKeyAction?(.moveHorizontal(-1))
                    return nil
                case 124: // Right
                    self.onGridKeyAction?(.moveHorizontal(1))
                    return nil
                default:
                    return event
                }
            }

            // Shift+Tab steps backward horizontally through tiles.
            if modifiers == .shift, event.keyCode == 48 {
                self.onGridKeyAction?(.moveHorizontal(-1))
                return nil
            }

            // Ignore other modified shortcuts (Cmd+A, Cmd+V, Cmd+W, Cmd+Q, etc.).
            guard modifiers.isDisjoint(with: [.command, .control, .option]) else {
                return event
            }

            switch event.keyCode {
            case 125: // Down arrow (row down)
                self.onGridKeyAction?(.moveVertical(1))
                return nil
            case 126: // Up arrow (row up)
                self.onGridKeyAction?(.moveVertical(-1))
                return nil
            case 124: // Right arrow (when search box is empty)
                if self.isQueryEmpty?() == true {
                    self.onGridKeyAction?(.moveHorizontal(1))
                    return nil
                }
                return event
            case 123: // Left arrow (when search box is empty)
                if self.isQueryEmpty?() == true {
                    self.onGridKeyAction?(.moveHorizontal(-1))
                    return nil
                }
                return event
            case 48: // Tab (step forward)
                self.onGridKeyAction?(.moveHorizontal(1))
                return nil
            case 53: // Escape
                self.onEscapePressed?()
                return nil
            default:
                return event
            }
        }
    }
}
