import Foundation

public enum SymbolCatalog {
    /// Complete validated LaTeX / amsmath / amssymb / stmaryrd / unicode-math symbol catalog.
    public static let all: [MathSymbol] = GeneratedSymbolCatalog.all

    public static let byID: [String: MathSymbol] = Dictionary(
        uniqueKeysWithValues: all.map { ($0.id, $0) }
    )

    private static let byCategory: [MathCategory: [MathSymbol]] = Dictionary(
        grouping: all,
        by: \.category
    )

    public static func symbols(in category: MathCategory) -> [MathSymbol] {
        byCategory[category] ?? []
    }
}
