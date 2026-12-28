import AppKit
import ApplicationServices
import Foundation

/// Computes the ideal screen origin for the floating picker panel:
/// directly beside the active text caret (via Accessibility), falling back to the mouse cursor.
@MainActor
enum CaretPositioner {
    private static let verticalGap: CGFloat = 8
    private static let screenMargin: CGFloat = 12

    /// Returns a clamped bottom-left Cocoa screen origin for a panel of `panelSize`.
    /// Must be called *before* MathPicker activates so the previously active app still owns the focused caret.
    static func bestOrigin(for panelSize: NSSize) -> NSPoint {
        if let caretRect = focusedCaretCocoaRect() {
            return origin(nearAnchorRect: caretRect, panelSize: panelSize)
        }

        let mouse = NSEvent.mouseLocation
        let mouseAnchor = NSRect(x: mouse.x, y: mouse.y, width: 1, height: 1)
        return origin(nearAnchorRect: mouseAnchor, panelSize: panelSize)
    }

    /// Queries the focused UI element's text insertion point bounds and converts them from
    /// Quartz top-left screen coordinates to AppKit bottom-left screen coordinates.
    private static func focusedCaretCocoaRect() -> NSRect? {
        guard AXIsProcessTrusted() else { return nil }

        let systemWide = AXUIElementCreateSystemWide()
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            systemWide,
            kAXFocusedUIElementAttribute as CFString,
            &focusedRef
        ) == .success, let focusedRef else {
            return nil
        }

        // swiftlint:disable:next force_cast
        let focusedElement = focusedRef as! AXUIElement

        var rangeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            focusedElement,
            kAXSelectedTextRangeAttribute as CFString,
            &rangeRef
        ) == .success, let rangeRef else {
            return nil
        }

        var boundsRef: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
            focusedElement,
            kAXBoundsForRangeParameterizedAttribute as CFString,
            rangeRef,
            &boundsRef
        ) == .success, let boundsRef else {
            return nil
        }

        guard CFGetTypeID(boundsRef) == AXValueGetTypeID() else {
            return nil
        }
        // swiftlint:disable:next force_cast
        let axValue = boundsRef as! AXValue
        var quartzRect = CGRect.zero
        guard AXValueGetValue(axValue, .cgRect, &quartzRect) else {
            return nil
        }

        // Ignore bogus (0, 0, 0, 0) bounds reported by apps that do not expose caret geometry.
        guard quartzRect.origin.x.isFinite,
              quartzRect.origin.y.isFinite,
              quartzRect.size.width.isFinite,
              quartzRect.size.height.isFinite,
              !(quartzRect.origin == .zero && quartzRect.size == .zero),
              quartzRect.size.height > 0 || quartzRect.size.width > 0
        else {
            return nil
        }

        // Quartz AX coordinates are top-left relative to the primary display (screens[0]).
        guard let primaryScreen = NSScreen.screens.first else {
            return nil
        }
        let primaryHeight = primaryScreen.frame.maxY
        let cocoaRect = NSRect(
            x: quartzRect.origin.x,
            y: primaryHeight - quartzRect.origin.y - quartzRect.size.height,
            width: max(1, quartzRect.size.width),
            height: max(1, quartzRect.size.height)
        )

        // Ensure the caret actually lies on an attached screen.
        let onAnyScreen = NSScreen.screens.contains { $0.frame.intersects(cocoaRect.insetBy(dx: -4, dy: -4)) }
        return onAnyScreen ? cocoaRect : nil
    }

    private static func origin(nearAnchorRect anchor: NSRect, panelSize: NSSize) -> NSPoint {
        let screen = NSScreen.screens.first { $0.frame.contains(NSPoint(x: anchor.midX, y: anchor.midY)) }
            ?? NSScreen.main
            ?? NSScreen.screens.first

        guard let visible = screen?.visibleFrame else {
            return NSPoint(x: anchor.minX, y: anchor.minY - panelSize.height - verticalGap)
        }

        // Prefer opening directly below the caret; flip above if there isn't room below.
        let belowY = anchor.minY - panelSize.height - verticalGap
        let aboveY = anchor.maxY + verticalGap
        let preferredY: CGFloat
        if belowY >= visible.minY + screenMargin {
            preferredY = belowY
        } else if aboveY + panelSize.height <= visible.maxY - screenMargin {
            preferredY = aboveY
        } else {
            preferredY = belowY
        }

        let minX = visible.minX + screenMargin
        let maxX = max(minX, visible.maxX - panelSize.width - screenMargin)
        let clampedX = min(max(anchor.minX, minX), maxX)

        let minY = visible.minY + screenMargin
        let maxY = max(minY, visible.maxY - panelSize.height - screenMargin)
        let clampedY = min(max(preferredY, minY), maxY)

        return NSPoint(x: round(clampedX), y: round(clampedY))
    }
}
