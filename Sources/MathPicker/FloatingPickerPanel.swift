import AppKit
import MathPickerCore
import SwiftUI

/// Hosting view that allows single-click actions even when the floating panel is not the active app window.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}

enum GridKeyAction {
    case copySelected
    case insertSelected
}

/// Floating utility panel modeled after the macOS Emoji Picker (Character Viewer).
final class FloatingPickerPanel: NSPanel {
    var onEscapePressed: (() -> Void)?
    var onGridKeyAction: ((GridKeyAction) -> Void)?
    var onNavigationKey: ((GridNavigationKey, Bool, Bool) -> Bool)?
    var onExitGridNavigation: (() -> Void)?

    private var localEventMonitor: Any?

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
        if let localEventMonitor {
            NSEvent.removeMonitor(localEventMonitor)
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

    private func hasMarkedTextInFieldEditor() -> Bool {
        guard let textView = firstResponder as? NSTextView else {
            return false
        }
        return textView.hasMarkedText()
    }

    private func isCaretAtEndOfFieldEditor() -> Bool {
        guard let textView = firstResponder as? NSTextView else {
            return true
        }
        let range = textView.selectedRange()
        let utf16Length = (textView.string as NSString).length
        return range.length == 0 && range.location >= utf16Length
    }

    private func installKeyMonitor() {
        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { [weak self] event in
            guard let self else {
                return event
            }

            if event.type == .leftMouseDown {
                if event.window === self,
                   let hitView = self.contentView?.hitTest(event.locationInWindow),
                   hitView is NSTextView || hitView is NSTextField {
                    self.onExitGridNavigation?()
                }
                return event
            }

            guard self.isKeyWindow else {
                return event
            }

            // Never intercept navigation or Return while an IME/dead-key composition is active.
            if self.hasMarkedTextInFieldEditor() {
                return event
            }

            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let primaryModifiers = modifiers.intersection([.command, .control, .option, .shift])

            // Cmd+C copies the highlighted symbol unless the user has text selected in the search box.
            if primaryModifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "c" {
                if !self.hasSelectedTextInFieldEditor() {
                    self.onGridKeyAction?(.copySelected)
                    return nil
                }
                return event
            }

            // Option+Return copies the highlighted symbol to clipboard instead of direct insert.
            if primaryModifiers == .option, event.keyCode == 36 || event.keyCode == 76 {
                self.onGridKeyAction?(.copySelected)
                return nil
            }

            // Shift+Tab steps backward horizontally through tiles.
            if primaryModifiers == .shift, event.keyCode == 48 {
                _ = self.onNavigationKey?(.tabBackward, self.isCaretAtEndOfFieldEditor(), event.isARepeat)
                return nil
            }

            // Any other modified shortcut (Cmd+A, Cmd+V, Cmd+Left, Option+Left, Shift+Left, Shift+Letter, etc.)
            // exits grid mode and passes straight through to the search text field.
            guard primaryModifiers.isEmpty else {
                self.onExitGridNavigation?()
                return event
            }

            switch event.keyCode {
            case 125: // Down arrow
                if self.onNavigationKey?(.down, self.isCaretAtEndOfFieldEditor(), event.isARepeat) == true {
                    return nil
                }
                return event
            case 126: // Up arrow
                if self.onNavigationKey?(.up, self.isCaretAtEndOfFieldEditor(), event.isARepeat) == true {
                    return nil
                }
                return event
            case 124: // Right arrow
                if self.onNavigationKey?(.right, self.isCaretAtEndOfFieldEditor(), event.isARepeat) == true {
                    return nil
                }
                return event
            case 123: // Left arrow
                if self.onNavigationKey?(.left, self.isCaretAtEndOfFieldEditor(), event.isARepeat) == true {
                    return nil
                }
                return event
            case 48: // Tab
                if self.onNavigationKey?(.tabForward, self.isCaretAtEndOfFieldEditor(), event.isARepeat) == true {
                    return nil
                }
                return event
            case 36, 76: // Return / Numpad Enter
                self.onGridKeyAction?(.insertSelected)
                return nil
            case 53: // Escape
                self.onEscapePressed?()
                return nil
            default:
                // Any printable key, Backspace, Delete, etc. seamlessly returns to search editing.
                self.onExitGridNavigation?()
                return event
            }
        }
    }
}
