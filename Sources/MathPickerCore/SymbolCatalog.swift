import Foundation

public enum SymbolCatalog {
    /// Complete validated LaTeX / unicode-math symbol catalog (up to Unicode 18.0).
    public static let all: [MathSymbol] = GeneratedSymbolCatalog.all

    /// Subset of `all` whose glyphs are supported by fonts installed on the current macOS system
    /// (excluding symbols that would render as LastResort placeholder boxes).
    public static let available: [MathSymbol] = all.filter { GlyphAvailability.isSupported($0.glyph) }

    public static let byID: [String: MathSymbol] = Dictionary(
        uniqueKeysWithValues: all.map { ($0.id, $0) }
    )

    private static let byCategory: [MathCategory: [MathSymbol]] = Dictionary(
        grouping: all,
        by: \.category
    )

    private static let availableByCategory: [MathCategory: [MathSymbol]] = Dictionary(
        grouping: available,
        by: \.category
    )

    public static func symbols(in category: MathCategory) -> [MathSymbol] {
        byCategory[category] ?? []
    }

    public static func availableSymbols(in category: MathCategory) -> [MathSymbol] {
        availableByCategory[category] ?? []
    }
}
