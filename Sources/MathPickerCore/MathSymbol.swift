import Foundation

public enum MathCategory: String, CaseIterable, Identifiable, Sendable, Codable {
    case setsAndNumbers
    case greek
    case calculus
    case logic
    case relations
    case operators
    case arrows
    case delimiters
    case geometryAndMisc
    case scripts
    case calligraphic
    case blackboard
    case fraktur
    case mathFonts
    case accents

    public var id: String { rawValue }

    public var displayTitle: String {
        switch self {
        case .setsAndNumbers: "Sets & Numbers"
        case .greek: "Greek"
        case .calculus: "Calculus & Big Operators"
        case .logic: "Logic & Proof"
        case .relations: "Relations"
        case .operators: "Binary Operators"
        case .arrows: "Arrows"
        case .delimiters: "Delimiters & Dots"
        case .geometryAndMisc: "Geometry & Misc"
        case .scripts: "Superscripts & Subscripts"
        case .calligraphic: "Calligraphic (\\mathcal)"
        case .blackboard: "Blackboard Bold (\\mathbb)"
        case .fraktur: "Fraktur (\\mathfrak)"
        case .mathFonts: "Bold, Sans, Mono & Italic"
        case .accents: "Combining Accents"
        }
    }
}

public struct MathSymbol: Identifiable, Hashable, Sendable {
    /// Stable identifier (the glyph itself, which is unique across the catalog).
    public let id: String
    /// The exact character or grapheme cluster copied to the clipboard (e.g. "𝔼", "∞", "ℝ", "ω", "ℱ").
    public let glyph: String
    /// Human-readable display name shown in the inspector and tooltips.
    public let name: String
    /// Primary category for browsing.
    public let category: MathCategory
    /// Associated LaTeX commands (e.g. `["\\mathcal{F}", "\\mathscr{F}"]`).
    public let latexCommands: [String]
    /// High-signal search tokens users type directly (e.g. "infinite", "e", "R", "omega", "calF").
    public let shortcuts: [String]
    /// Additional descriptive keywords for search.
    public let keywords: [String]
    /// Ranking tier: 0 = core everyday math, 1 = standard LaTeX, 2 = extended math alphabets.
    public let priority: Int

    public init(
        glyph: String,
        name: String,
        category: MathCategory,
        latexCommands: [String] = [],
        shortcuts: [String],
        keywords: [String] = [],
        priority: Int = 1
    ) {
        self.id = glyph
        self.glyph = glyph
        self.name = name
        self.category = category
        self.latexCommands = latexCommands
        self.shortcuts = shortcuts
        self.keywords = keywords
        self.priority = priority
    }

    /// Visual string rendered inside tiles and previews.
    /// Combining accents are displayed over a dotted circle (`◌`) so they remain legible,
    /// while clicking copies the raw combining mark (`glyph`) to attach to any preceding character.
    public var displayGlyph: String {
        if category == .accents {
            return "\u{25CC}" + glyph
        }
        return glyph
    }

    /// Primary LaTeX command for display in the inspector footer.
    public var primaryLatex: String? {
        latexCommands.first
    }

    /// Formatted Unicode scalar representation, e.g. `U+211D` or `U+207B U+00B9`.
    public var unicodeDescription: String {
        glyph.unicodeScalars
            .map { String(format: "U+%04X", $0.value) }
            .joined(separator: " ")
    }

    /// Compact comma-separated hint of the most helpful search terms for tooltips and the inspector footer.
    public var searchHint: String {
        var seen = Set<String>()
        var terms: [String] = []
        for term in latexCommands + shortcuts + keywords {
            let key = term.lowercased()
            if seen.insert(key).inserted {
                terms.append(term)
            }
            if terms.count == 4 { break }
        }
        return terms.joined(separator: ", ")
    }
}
