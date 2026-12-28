import Foundation
import Testing
@testable import MathPickerCore

@Suite("SymbolCatalog integrity")
struct SymbolCatalogTests {
    @Test("Catalog contains full LaTeX set with unique IDs and valid metadata")
    func catalogIntegrity() {
        #expect(SymbolCatalog.all.count >= 1_000)

        var seenIDs = Set<String>()
        for symbol in SymbolCatalog.all {
            #expect(seenIDs.insert(symbol.id).inserted, "Duplicate symbol id: \(symbol.id)")
            #expect(!symbol.glyph.isEmpty)
            #expect(!symbol.name.isEmpty)
            #expect(!symbol.shortcuts.isEmpty || !symbol.latexCommands.isEmpty)
            #expect(!symbol.unicodeDescription.isEmpty)
        }
    }

    @Test("Every category has symbols")
    func allCategoriesPopulated() {
        for category in MathCategory.allCases {
            #expect(!SymbolCatalog.symbols(in: category).isEmpty, "Empty category: \(category.rawValue)")
        }
    }

    @Test("Combining accents display with dotted circle while copying raw mark")
    func accentDisplayVsCopyGlyph() {
        let hat = SymbolCatalog.byID["\u{0302}"]
        #expect(hat != nil)
        #expect(hat?.glyph == "\u{0302}")
        #expect(hat?.displayGlyph == "\u{25CC}\u{0302}")
    }

    @Test("Unicode formatting handles single and multi-scalar symbols")
    func unicodeDescriptions() {
        let reals = SymbolCatalog.byID["ℝ"]
        #expect(reals?.unicodeDescription == "U+211D")

        let expected = SymbolCatalog.byID["𝔼"]
        #expect(expected?.unicodeDescription == "U+1D53C")

        let calF = SymbolCatalog.byID["ℱ"]
        #expect(calF?.unicodeDescription == "U+2131")

        let inverse = SymbolCatalog.byID["⁻¹"]
        #expect(inverse?.unicodeDescription == "U+207B U+00B9")
    }
}

@Suite("SymbolSearchEngine ranking")
struct SymbolSearchEngineTests {
    let engine = SymbolSearchEngine()

    @Test("Matches user prompt examples at top rank even with 1,000+ LaTeX symbols")
    func userPromptExamples() {
        // "infinite" -> ∞
        #expect(engine.search("infinite").first?.glyph == "∞")

        // "e" -> 𝔼 at top, along with common e-related math symbols
        let eResults = engine.search("e")
        #expect(eResults.first?.glyph == "𝔼")
        let eTop = Set(eResults.prefix(8).map(\.glyph))
        #expect(eTop.contains("𝔼"))
        #expect(eTop.contains("∈"))
        #expect(eTop.contains("ε"))
        #expect(eTop.contains("∃"))

        // "R" and "r" -> ℝ at top
        #expect(engine.search("R").first?.glyph == "ℝ")
        #expect(engine.search("r").first?.glyph == "ℝ")

        // "omega" -> ω first, Ω second
        let omegaResults = engine.search("omega")
        #expect(omegaResults.count >= 2)
        #expect(omegaResults[0].glyph == "ω")
        #expect(omegaResults[1].glyph == "Ω")

        // "Omega" -> Ω first, ω second
        let upperOmegaResults = engine.search("Omega")
        #expect(upperOmegaResults.count >= 2)
        #expect(upperOmegaResults[0].glyph == "Ω")
        #expect(upperOmegaResults[1].glyph == "ω")
    }

    @Test("Supports comprehensive LaTeX commands across amsmath, amssymb, stmaryrd, and math alphabets")
    func fullLatexCommands() {
        let expectedMatches: [(String, String)] = [
            (#"\infty"#, "∞"),
            (#"\omega"#, "ω"),
            (#"\forall"#, "∀"),
            (#"\nabla"#, "∇"),
            (#"\mathbb{R}"#, "ℝ"),
            (#"\mathbb{E}"#, "𝔼"),
            (#"\mathbb{K}"#, "𝕂"),
            (#"\mathbb{0}"#, "𝟘"),
            (#"\mathcal{F}"#, "ℱ"),
            (#"\mathcal{L}"#, "ℒ"),
            (#"\mathcal{N}"#, "𝒩"),
            (#"\mathcal{A}"#, "𝒜"),
            (#"\mathcal{Z}"#, "𝒵"),
            (#"\mathfrak{g}"#, "𝔤"),
            (#"\mathfrak{R}"#, "ℜ"),
            (#"\Re"#, "ℜ"),
            (#"\Im"#, "ℑ"),
            (#"\mathbf{x}"#, "𝐱"),
            (#"\mathbf{A}"#, "𝐀"),
            (#"\mathsf{T}"#, "𝖳"),
            (#"\mathtt{a}"#, "𝚊"),
            (#"\mathit{h}"#, "ℎ"),
            (#"\boldsymbol{\omega}"#, "𝛚"),
            (#"\bm{\alpha}"#, "𝛂"),
            (#"\nsubseteq"#, "⊈"),
            (#"\rightleftharpoons"#, "⇌"),
            (#"\pitchfork"#, "⋔"),
            (#"\bigotimes"#, "⨂"),
            (#"\llbracket"#, "⟦"),
            (#"\rrbracket"#, "⟧"),
            (#"\aleph"#, "ℵ"),
            (#"\beth"#, "ℶ"),
            (#"\vartheta"#, "ϑ"),
            (#"\varkappa"#, "ϰ"),
            (#"\coprod"#, "∐"),
            (#"\iiint"#, "∭"),
            (#"\oiint"#, "∯"),
            (#"\ltimes"#, "⋉"),
            (#"\bowtie"#, "⋈"),
            (#"\coloneqq"#, "≔"),
            (#"\triangleq"#, "≜"),
            (#"\hat"#, "\u{0302}"),
            (#"\vec"#, "\u{20D7}"),
            ("calF", "ℱ"),
            ("fourier", "ℱ"),
            ("frakg", "𝔤"),
            ("bfx", "𝐱"),
        ]

        for (query, expectedGlyph) in expectedMatches {
            let top = engine.search(query).first?.glyph
            #expect(top == expectedGlyph, "Query '\(query)' returned '\(top ?? "nil")', expected '\(expectedGlyph)'")
        }
    }

    @Test("All 26 uppercase calligraphic, blackboard bold, and Fraktur letters are searchable")
    func completeAlphabets() {
        for scalar in UnicodeScalar("A").value...UnicodeScalar("Z").value {
            let letter = String(UnicodeScalar(scalar)!)
            #expect(engine.search(#"\mathcal{"# + letter + "}").first != nil)
            #expect(engine.search(#"\mathbb{"# + letter + "}").first != nil)
            #expect(engine.search(#"\mathfrak{"# + letter + "}").first != nil)
            #expect(engine.search(#"\mathbf{"# + letter + "}").first != nil)
        }
    }

    @Test("Supports exact glyph paste and prefix searches")
    func exactGlyphAndPrefixes() {
        #expect(engine.search("∞").first?.glyph == "∞")
        #expect(engine.search("ℱ").first?.glyph == "ℱ")
        #expect(engine.search("inf").first?.glyph == "∞")
        #expect(engine.search("expect").first?.glyph == "𝔼")
        #expect(engine.search("real").first?.glyph == "ℝ")
        #expect(engine.search("grad").first?.glyph == "∇")
        #expect(engine.search("imp").first?.glyph == "⇒")
        #expect(engine.search("sub").first?.glyph == "⊂")
    }

    @Test("Single-letter queries do not pollute results with mid-word substrings")
    func singleCharPrecision() {
        let results = engine.search("R")
        #expect(!results.contains(where: { $0.glyph == "∀" }))
        #expect(engine.search("F").prefix(2).map(\.glyph).contains("ℱ"))
    }

    @Test("Empty query returns full catalog or filtered category")
    func emptyQueryBehavior() {
        #expect(engine.search("").count == SymbolCatalog.all.count)
        #expect(engine.search("   ").count == SymbolCatalog.all.count)
        #expect(engine.search("", in: .greek) == SymbolCatalog.symbols(in: .greek))
    }

    @Test("Recent IDs break ties without overriding stronger matches")
    func recencyTieBreaking() {
        let subsetResults = engine.search("subset", recentIDs: ["⊆"])
        #expect(subsetResults.first?.glyph == "⊂")

        let floorDefault = engine.search("floor")
        #expect(floorDefault.first?.glyph == "⌊")

        let floorRecentRight = engine.search("floor", recentIDs: ["⌋"])
        #expect(floorRecentRight.first?.glyph == "⌋")
    }
}

@Suite("RecentsStore")
@MainActor
struct RecentsStoreTests {
    @Test("Records, deduplicates, orders, and caps recent symbols")
    func recordAndCap() {
        let persistence = InMemoryRecentsPersistence()
        let store = RecentsStore(maxCount: 3, persistence: persistence)

        let infinity = SymbolCatalog.byID["∞"]!
        let reals = SymbolCatalog.byID["ℝ"]!
        let expected = SymbolCatalog.byID["𝔼"]!
        let omega = SymbolCatalog.byID["ω"]!

        store.record(infinity)
        store.record(reals)
        store.record(expected)
        #expect(store.recentIDs == ["𝔼", "ℝ", "∞"])

        store.record(infinity)
        #expect(store.recentIDs == ["∞", "𝔼", "ℝ"])

        store.record(omega)
        #expect(store.recentIDs == ["ω", "∞", "𝔼"])
        #expect(persistence.loadIDs() == ["ω", "∞", "𝔼"])

        let reloaded = RecentsStore(maxCount: 3, persistence: InMemoryRecentsPersistence(initialIDs: ["UNKNOWN", "ℝ", "ω"]))
        #expect(reloaded.recentIDs == ["ℝ", "ω"])

        store.clear()
        #expect(store.recentIDs.isEmpty)
        #expect(persistence.loadIDs().isEmpty)
    }

    @Test("Computes bounded frecency boosts favoring frequent and recent symbols")
    func frecencyBoosts() {
        let persistence = InMemoryRecentsPersistence()
        let store = RecentsStore(maxCount: 12, persistence: persistence)

        let base = Date(timeIntervalSince1970: 1_750_000_000)
        let old = base.addingTimeInterval(-30 * 24 * 3600) // 30 days earlier

        let calF = SymbolCatalog.byID["ℱ"]!
        let fieldF = SymbolCatalog.byID["𝔽"]!

        store.record(fieldF, now: old)
        for _ in 0..<6 {
            store.record(calF, now: base)
        }

        let boosts = store.frecencyBoosts(now: base)
        let calFBoost = boosts["ℱ"] ?? 0
        let fieldFBoost = boosts["𝔽"] ?? 0

        #expect(calFBoost > fieldFBoost)
        #expect(calFBoost <= 45)
        #expect(fieldFBoost >= 1)

        // Frecency promotes frequently used prefix matches without overriding exact shortcuts.
        let engine = SymbolSearchEngine()
        let defaultSubse = engine.search("subse")
        #expect(defaultSubse.first?.glyph == "⊂")
        let boostedSubse = engine.search("subse", frecencyBoosts: ["⊆": 40])
        #expect(boostedSubse.first?.glyph == "⊆")

        // Exact single-letter shortcut "R" -> ℝ still wins even with another symbol boosted.
        let exactR = engine.search("R", frecencyBoosts: ["ρ": 45])
        #expect(exactR.first?.glyph == "ℝ")
    }
}

@Suite("MathExpressionRenderer")
struct MathExpressionRendererTests {
    @Test("Converts superscripts, subscripts, and multi-term expressions")
    func scriptsAndExpressions() {
        #expect(MathExpressionRenderer.render("x^2") == "x²")
        #expect(MathExpressionRenderer.render("x^3") == "x³")
        #expect(MathExpressionRenderer.render("x^2 x^3") == "x² x³")
        #expect(MathExpressionRenderer.render("x^2 + y^2 = r^2") == "x² + y² = r²")
        #expect(MathExpressionRenderer.render("x^2-y^2+x_3+\\mathbb{R}^n") == "x² − y² + x₃ + ℝⁿ")
        #expect(MathExpressionRenderer.render("-x^2+y^2") == "−x² + y²")
        #expect(MathExpressionRenderer.render("y=-x^2") == "y = −x²")
        #expect(MathExpressionRenderer.render("(-x^2+1)") == "(−x² + 1)")
        #expect(MathExpressionRenderer.render("x^{-1}") == "x⁻¹")
        #expect(MathExpressionRenderer.render("x^-1") == "x⁻¹")
        #expect(MathExpressionRenderer.render("10^-6") == "10⁻⁶")
        #expect(MathExpressionRenderer.render("2^10") == "2¹⁰")
        #expect(MathExpressionRenderer.render("x^2y") == "x²y")
        #expect(MathExpressionRenderer.render("x^n+1") == "xⁿ + 1")
        #expect(MathExpressionRenderer.render("x^{2n+1}") == "x²ⁿ⁺¹")
        #expect(MathExpressionRenderer.render("A^T") == "Aᵀ")
        #expect(MathExpressionRenderer.render("x_i") == "xᵢ")
        #expect(MathExpressionRenderer.render("x_0") == "x₀")
        #expect(MathExpressionRenderer.render("x_{i+1}") == "xᵢ₊₁")
        #expect(MathExpressionRenderer.render("x_i^2") == "xᵢ²")
        #expect(MathExpressionRenderer.render("x_12") == "x₁₂")
    }

    @Test("Converts inline LaTeX commands, fonts, accents, roots, and fractions")
    func inlineLatexExpressions() {
        #expect(MathExpressionRenderer.render(#"\mathbb{R}^n"#) == "ℝⁿ")
        #expect(MathExpressionRenderer.render(#"\mathcal{F}_t"#) == "ℱₜ")
        #expect(MathExpressionRenderer.render(#"\mathbb{E}[X]"#) == "𝔼[X]")
        #expect(MathExpressionRenderer.render(#"\omega_0"#) == "ω₀")
        #expect(MathExpressionRenderer.render(#"\alpha_i + \beta_j"#) == "αᵢ + βⱼ")
        #expect(MathExpressionRenderer.render(#"e^{i\theta}"#) == "eⁱᶿ")
        #expect(MathExpressionRenderer.render(#"\sum_{i=1}^n x_i"#) == "∑ᵢ₌₁ⁿ xᵢ")
        #expect(MathExpressionRenderer.render(#"\forall x \in \mathbb{R}"#) == "∀ x ∈ ℝ")
        #expect(MathExpressionRenderer.render(#"\forall x\in\mathbb{R}"#) == "∀ x ∈ ℝ")
        #expect(MathExpressionRenderer.render(#"\hat{x}"#) == "x\u{0302}")
        #expect(MathExpressionRenderer.render(#"\hat{\theta}"#) == "θ\u{0302}")
        #expect(MathExpressionRenderer.render(#"\vec{v}"#) == "v\u{20D7}")
        #expect(MathExpressionRenderer.render(#"\bar{x}"#) == "x\u{0304}")
        #expect(MathExpressionRenderer.render(#"\sqrt{2}"#) == "√2")
        #expect(MathExpressionRenderer.render(#"\sqrt{x+1}"#) == "√(x + 1)")
        #expect(MathExpressionRenderer.render(#"\frac{1}{2}"#) == "½")
        #expect(MathExpressionRenderer.render(#"\frac{3}{4}"#) == "¾")
        #expect(MathExpressionRenderer.render(#"\frac{a}{b}"#) == "a/b")
    }

    @Test("Handles math delimiters, spacing macros, operator names, wrappers, and compound negations")
    func extendedInlineLatex() {
        #expect(
            MathExpressionRenderer.render(#"$\mathbb{E}_P[X] = \int_\Omega X(\omega)\,P(d\omega)$"#)
                == "𝔼_P[X] = ∫_Ω X(ω)\u{2009}P(dω)"
        )
        #expect(MathExpressionRenderer.render(#"$$x^2 - y^2$$"#) == "x² − y²")
        #expect(MathExpressionRenderer.render(#"\(x^2 + 1\)"#) == "x² + 1")
        #expect(MathExpressionRenderer.render(#"\lim_{n\to\infty} x_n"#) == "lim_{n → ∞} xₙ")
        #expect(MathExpressionRenderer.render(#"\sin^2 x + \cos^2 x = 1"#) == "sin² x + cos² x = 1")
        #expect(MathExpressionRenderer.render(#"\Pr(X \in A)"#) == "Pr(X ∈ A)")
        #expect(MathExpressionRenderer.render(#"\operatorname{argmin}_x f(x)"#) == "argminₓ f(x)")
        #expect(MathExpressionRenderer.render(#"\left( x^2 + y^2 \right)"#) == "( x² + y² )")
        #expect(MathExpressionRenderer.render(#"\left\| x \right\|"#) == "‖ x ‖")
        #expect(MathExpressionRenderer.render(#"\left. f'(x) \right|_{x=0}"#) == "f'(x) |ₓ₌₀")
        #expect(MathExpressionRenderer.render(#"\sum\limits_{i=1}^n x_i"#) == "∑ᵢ₌₁ⁿ xᵢ")
        #expect(MathExpressionRenderer.render(#"x \not\in A"#) == "x ∉ A")
        #expect(MathExpressionRenderer.render(#"a \not= b"#) == "a ≠ b")
        #expect(MathExpressionRenderer.render(#"\mathrm{d}x"#) == "dx")
        #expect(MathExpressionRenderer.render(#"a \equiv b \pmod{n}"#) == "a ≡ b (mod n)")
    }

    @Test("Leaves plain queries, incomplete scripts, and unsupported glyphs untouched")
    func nonTransformCases() {
        #expect(MathExpressionRenderer.render("infinite") == nil)
        #expect(MathExpressionRenderer.render("omega") == nil)
        #expect(MathExpressionRenderer.render("x^") == nil)
        #expect(MathExpressionRenderer.render("x_") == nil)
        #expect(MathExpressionRenderer.render("x^{2") == nil)
        #expect(MathExpressionRenderer.render("x_q") == nil)
        #expect(MathExpressionRenderer.render("x^q", supportsGlyph: { _ in false }) == nil)
        // Partial conversion keeps unsupported script literal rather than dropping characters.
        #expect(MathExpressionRenderer.render("x^2 + y_q") == "x² + y_q")
    }

    @Test("Supports Unicode 6.1 through Unicode 18.0 math symbols and subscripts")
    func unicode18Support() {
        // Unicode 6.1 true math diagonals
        #expect(SymbolCatalog.byID["⟋"]?.latexCommands.contains(#"\diagup"#) == true)
        #expect(SymbolCatalog.byID["⟍"]?.latexCommands.contains(#"\diagdown"#) == true)
        #expect(GlyphAvailability.isSupported("⟋"))
        #expect(GlyphAvailability.isSupported("⟍"))

        // Unicode 18.0 subscripts (w, y, z) and Unicode 14.0 superscript q in catalog & expression renderer
        #expect(SymbolCatalog.byID["\u{209D}"] != nil)
        #expect(SymbolCatalog.byID["\u{209E}"] != nil)
        #expect(SymbolCatalog.byID["\u{209F}"] != nil)
        #expect(SymbolCatalog.byID["\u{107A5}"] != nil)
        #expect(SymbolCatalog.byID["\u{1D6A6}"] != nil)

        #expect(
            MathExpressionRenderer.render("x_w + y_y + z_z + a^q", supportsGlyph: { _ in true })
                == "x\u{209D} + y\u{209E} + z\u{209F} + a\u{107A5}"
        )

        // When font lacks glyphs for newer scalars, renderer keeps scripts literal instead of emitting LastResort boxes.
        #expect(MathExpressionRenderer.render("x_w", supportsGlyph: { _ in false }) == nil)
        #expect(SymbolCatalog.available.allSatisfy { GlyphAvailability.isSupported($0.glyph) })
    }
}


