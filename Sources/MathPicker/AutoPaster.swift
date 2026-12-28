import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

/// Types Unicode mathematical symbols directly into the active window without touching the clipboard.
@MainActor
enum AutoPaster {
    static var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    /// Registers MathPicker with macOS Accessibility / PostEvent TCC and returns whether access is already granted.
    @discardableResult
    static func registerForAccessibility(promptSystemDialog: Bool = true) -> Bool {
        let options = ["AXTrustedCheckOptionPrompt": promptSystemDialog] as CFDictionary
        let axTrusted = AXIsProcessTrustedWithOptions(options)
        if !axTrusted {
            _ = CGRequestPostEventAccess()
        }
        return axTrusted
    }

    /// Opens System Settings directly to Privacy & Security -> Accessibility.
    static func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    /// Presents a visible macOS alert guiding the user to enable Accessibility for auto-insert.
    static func promptToEnableAccessibility() {
        guard !registerForAccessibility(promptSystemDialog: true) else {
            return
        }

        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "Enable Auto-Insert for MathPicker"
        alert.informativeText = """
        To insert symbols directly into the active window, enable MathPicker in System Settings → Privacy & Security → Accessibility.
        """
        alert.addButton(withTitle: "Open Accessibility Settings")
        alert.addButton(withTitle: "Not Now")

        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            openAccessibilitySettings()
        }
    }

    /// Inserts `text` directly into the active window via synthetic Unicode key events,
    /// leaving the system clipboard completely untouched.
    @discardableResult
    static func insertIntoActiveWindow(_ text: String) async -> Bool {
        guard isAccessibilityGranted, !text.isEmpty else {
            return false
        }

        let source = CGEventSource(stateID: .hidSystemState)
        let scalars = Array(text.unicodeScalars)

        // Emit one event pair per Unicode scalar so surrogate pairs (e.g. 𝔼 = U+1D53C) stay intact
        // while multi-character expressions (e.g. x² x³) arrive reliably in order across all apps.
        for (idx, scalar) in scalars.enumerated() {
            let utf16 = Array(String(scalar).utf16)
            guard
                let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
                let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false)
            else {
                return false
            }

            keyDown.flags = []
            keyUp.flags = []
            keyDown.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
            keyUp.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)

            keyDown.post(tap: .cghidEventTap)
            keyUp.post(tap: .cghidEventTap)

            if scalars.count > 1 && idx + 1 < scalars.count {
                try? await Task.sleep(for: .milliseconds(2))
            }
        }

        return true
    }
}
