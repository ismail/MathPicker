import CoreText
import Foundation

/// Checks whether the running macOS system has real (non-LastResort) font glyphs for a Unicode string.
/// Allows MathPicker to include up-to-Unicode-18.0 symbols cleanly without displaying LastResort
/// placeholder boxes on OS/font versions that have not yet shipped glyphs for newer scalars.
public enum GlyphAvailability {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var scalarCache: [UInt32: Bool] = [:]

    nonisolated(unsafe) private static let baseFont: CTFont = {
        CTFontCreateWithName("STIXTwoMath-Regular" as CFString, 22, nil)
    }()

    public static func isSupported(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        for scalar in text.unicodeScalars {
            if !isScalarSupported(scalar) {
                return false
            }
        }
        return true
    }

    public static func isScalarSupported(_ scalar: UnicodeScalar) -> Bool {
        let value = scalar.value
        lock.lock()
        if let cached = scalarCache[value] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let supported = probeScalar(scalar)

        lock.lock()
        scalarCache[value] = supported
        lock.unlock()
        return supported
    }

    private static func probeScalar(_ scalar: UnicodeScalar) -> Bool {
        let str = String(scalar) as CFString
        let range = CFRange(location: 0, length: CFStringGetLength(str))
        let resolved = CTFontCreateForString(baseFont, str, range)
        let psName = CTFontCopyPostScriptName(resolved) as String
        if psName == "LastResort" || psName.hasPrefix("LastResort") {
            return false
        }
        var utf16 = Array(String(scalar).utf16)
        var glyphs = [CGGlyph](repeating: 0, count: utf16.count)
        return CTFontGetGlyphsForCharacters(resolved, &utf16, &glyphs, utf16.count)
    }
}
