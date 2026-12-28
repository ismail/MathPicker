import Foundation

/// Converts inline math/LaTeX expressions into Unicode text, such as:
/// - `x^2` -> `x²`
/// - `x^2 x^3` -> `x² x³`
/// - `x^{-1}` or `x^-1` -> `x⁻¹`
/// - `x_i^2` -> `xᵢ²`
/// - `\mathbb{R}^n` -> `ℝⁿ`
/// - `\mathcal{F}_t` -> `ℱₜ`
/// - `\hat{\theta}` -> `θ̂`
/// - `\sum_{i=1}^n x_i` -> `∑ᵢ₌₁ⁿ xᵢ`
public enum MathExpressionRenderer {
    // MARK: - Lookup Tables

    private static let superscriptMap: [Character: Character] = [
        "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴",
        "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹",
        "+": "⁺", "-": "⁻", "−": "⁻", "=": "⁼", "(": "⁽", ")": "⁾",
        "a": "ᵃ", "b": "ᵇ", "c": "ᶜ", "d": "ᵈ", "e": "ᵉ",
        "f": "ᶠ", "g": "ᵍ", "h": "ʰ", "i": "ⁱ", "j": "ʲ",
        "k": "ᵏ", "l": "ˡ", "m": "ᵐ", "n": "ⁿ", "o": "ᵒ",
        "p": "ᵖ", "q": "\u{107A5}", "r": "ʳ", "s": "ˢ", "t": "ᵗ", "u": "ᵘ",
        "v": "ᵛ", "w": "ʷ", "x": "ˣ", "y": "ʸ", "z": "ᶻ",
        "A": "ᴬ", "B": "ᴮ", "D": "ᴰ", "E": "ᴱ", "G": "ᴳ",
        "H": "ᴴ", "I": "ᴵ", "J": "ᴶ", "K": "ᴷ", "L": "ᴸ",
        "M": "ᴹ", "N": "ᴺ", "O": "ᴼ", "P": "ᴾ", "R": "ᴿ",
        "T": "ᵀ", "U": "ᵁ", "V": "ⱽ", "W": "ᵂ",
        "β": "ᵝ", "γ": "ᵞ", "δ": "ᵟ", "θ": "ᶿ", "φ": "ᵠ", "ϕ": "ᵠ", "χ": "ᵡ",
    ]

    private static let subscriptMap: [Character: Character] = [
        "0": "₀", "1": "₁", "2": "₂", "3": "₃", "4": "₄",
        "5": "₅", "6": "₆", "7": "₇", "8": "₈", "9": "₉",
        "+": "₊", "-": "₋", "−": "₋", "=": "₌", "(": "₍", ")": "₎",
        "a": "ₐ", "e": "ₑ", "h": "ₕ", "i": "ᵢ", "j": "ⱼ",
        "k": "ₖ", "l": "ₗ", "m": "ₘ", "n": "ₙ", "o": "ₒ",
        "p": "ₚ", "r": "ᵣ", "s": "ₛ", "t": "ₜ", "u": "ᵤ",
        "v": "ᵥ", "w": "\u{209D}", "x": "ₓ", "y": "\u{209E}", "z": "\u{209F}",
        "β": "ᵦ", "γ": "ᵧ", "ρ": "ᵨ", "φ": "ᵩ", "ϕ": "ᵩ", "χ": "ᵪ",
    ]

    private static let accentCombiningMap: [String: String] = [
        "hat": "\u{0302}",
        "widehat": "\u{0302}",
        "tilde": "\u{0303}",
        "widetilde": "\u{0303}",
        "bar": "\u{0304}",
        "overline": "\u{0305}",
        "vec": "\u{20D7}",
        "dot": "\u{0307}",
        "ddot": "\u{0308}",
        "dddot": "\u{20DB}",
        "check": "\u{030C}",
        "breve": "\u{0306}",
        "acute": "\u{0301}",
        "grave": "\u{0300}",
        "underline": "\u{0332}",
    ]

    private static let vulgarFractions: [String: String] = [
        "1/2": "½", "1/3": "⅓", "2/3": "⅔", "1/4": "¼", "3/4": "¾",
        "1/5": "⅕", "2/5": "⅖", "3/5": "⅗", "4/5": "⅘", "1/6": "⅙",
        "5/6": "⅚", "1/7": "⅐", "1/8": "⅛", "3/8": "⅜", "5/8": "⅝",
        "7/8": "⅞", "1/9": "⅑", "1/10": "⅒",
    ]

    private static let spacingCommands: [String: String] = [
        ",": "\u{2009}", // thin space
        ":": " ",
        ">": " ",
        ";": " ",
        " ": " ",
        "!": "",
        "quad": " ",
        "qquad": "  ",
        "enspace": "\u{2002}",
        "thinspace": "\u{2009}",
    ]

    private static let escapedLiterals: [String: String] = [
        "{": "{",
        "}": "}",
        "|": "‖",
        "%": "%",
        "&": "&",
        "_": "_",
        "$": "$",
        "#": "#",
    ]

    private static let operatorNames: Set<String> = [
        "lim", "limsup", "liminf", "log", "ln", "lg", "exp",
        "sin", "cos", "tan", "cot", "sec", "csc",
        "arcsin", "arccos", "arctan", "sinh", "cosh", "tanh", "coth",
        "min", "max", "sup", "inf", "arg", "argmax", "argmin",
        "det", "dim", "ker", "hom", "deg", "gcd", "Pr",
        "Var", "Cov", "Corr", "tr", "rank", "span", "diag", "sign", "sgn",
        "mod", "bmod",
    ]

    private static let textWrapperCommands: Set<String> = [
        "text", "textrm", "mathrm", "operatorname", "mbox",
    ]

    private static let ignoredStyleCommands: Set<String> = [
        "limits", "nolimits", "displaystyle", "textstyle", "scriptstyle", "scriptscriptstyle",
    ]

    private static let delimiterSizingCommands: Set<String> = [
        "left", "right",
        "big", "Big", "bigg", "Bigg",
        "bigl", "bigr", "Bigl", "Bigr", "biggl", "biggr", "Biggl", "Biggr",
        "bigm", "Bigm", "biggm", "Biggm",
    ]

    private static let negatedPairs: [String: String] = [
        "=": "≠",
        "<": "≮",
        ">": "≯",
        "∈": "∉",
        "∋": "∌",
        "⊂": "⊄",
        "⊃": "⊅",
        "⊆": "⊈",
        "⊇": "⊉",
        "≡": "≢",
        "≈": "≉",
        "∼": "≁",
        "≃": "≄",
        "≅": "≇",
        "≤": "≰",
        "≥": "≱",
        "∣": "∤",
        "∥": "∦",
        "≺": "⊀",
        "≻": "⊁",
    ]

    /// Direct LaTeX command -> glyph map built once from SymbolCatalog.
    private static let latexLookup: [String: String] = {
        var map: [String: String] = [:]
        map.reserveCapacity(SymbolCatalog.all.count * 2)
        // Iterate in reverse priority order (lower priority first) so higher-priority symbols win collisions.
        for symbol in SymbolCatalog.all.reversed() {
            for cmd in symbol.latexCommands where cmd.hasPrefix("\\") {
                map[cmd] = symbol.glyph
            }
        }
        // Re-apply priority 0 symbols to guarantee canonical mappings (e.g. \epsilon, \phi, \infty).
        for symbol in SymbolCatalog.all where symbol.priority == 0 {
            for cmd in symbol.latexCommands where cmd.hasPrefix("\\") {
                map[cmd] = symbol.glyph
            }
        }
        return map
    }()

    // MARK: - Public API

    /// Renders `input` into a Unicode math expression if it contains convertible scripts (`^`, `_`)
    /// or inline LaTeX syntax. Returns `nil` when no transformation occurs.
    /// - Parameter supportsGlyph: Availability filter for rendered super/subscript glyphs
    ///   (defaults to live system font support so missing Unicode 18.0 glyphs never show LastResort boxes).
    public static func render(
        _ input: String,
        supportsGlyph: (Character) -> Bool = { GlyphAvailability.isSupported(String($0)) }
    ) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let (body, strippedDelimiters) = stripOuterMathDelimiters(trimmed)
        guard !body.isEmpty else { return nil }
        guard strippedDelimiters || body.contains("^") || body.contains("_") || body.contains("\\") else {
            return nil
        }

        let chars = Array(body)
        let (parsed, parsedChanged) = parseSequence(chars, start: 0, end: chars.count, supportsGlyph: supportsGlyph)
        let changed = strippedDelimiters || parsedChanged
        guard changed, !parsed.isEmpty else {
            return nil
        }
        let rendered = formatMathSpacing(parsed).trimmingCharacters(in: .whitespaces)
        guard rendered != trimmed, !rendered.isEmpty else {
            return nil
        }
        return rendered
    }

    private static func stripOuterMathDelimiters(_ text: String) -> (String, Bool) {
        if text.hasPrefix("$$"), text.hasSuffix("$$"), text.count > 4 {
            let inner = text.dropFirst(2).dropLast(2).trimmingCharacters(in: .whitespacesAndNewlines)
            if !inner.isEmpty { return (inner, true) }
        }
        if text.hasPrefix("$"), text.hasSuffix("$"), text.count > 2,
           !text.dropFirst().dropLast().contains("$") {
            let inner = text.dropFirst().dropLast().trimmingCharacters(in: .whitespacesAndNewlines)
            if !inner.isEmpty { return (inner, true) }
        }
        if text.hasPrefix(#"\("#), text.hasSuffix(#"\)"#), text.count > 4 {
            let inner = text.dropFirst(2).dropLast(2).trimmingCharacters(in: .whitespacesAndNewlines)
            if !inner.isEmpty { return (inner, true) }
        }
        if text.hasPrefix(#"\["#), text.hasSuffix(#"\]"#), text.count > 4 {
            let inner = text.dropFirst(2).dropLast(2).trimmingCharacters(in: .whitespacesAndNewlines)
            if !inner.isEmpty { return (inner, true) }
        }
        return (text, false)
    }

    // MARK: - Math Operator Spacing

    private static let spacedBinaryOperators: Set<Character> = [
        "+", "-", "−", "=",
        "≠", "≈", "≡", "≢", "≤", "≥", "⩽", "⩾", "≪", "≫",
        "∈", "∉", "∋", "⊂", "⊃", "⊆", "⊇", "∪", "∩", "∖",
        "→", "←", "↔", "⇒", "⇐", "⇔", "↦", "⟶", "⟹", "⟺",
        "±", "∓", "×", "÷", "⊕", "⊗", "⊙", "≔", "≕", "≜", "∼", "∝",
    ]

    private static let unaryPredecessors: Set<Character> = [
        "(", "[", "{", "⟨", "⌊", "⌈", "⟦", ",", ";", ":",
        "+", "-", "−", "=", "<", ">", "*", "/",
        "≠", "≈", "≡", "≤", "≥", "∈", "→", "⇒", "⇔", "↦", "≔", "≜",
    ]

    /// Adds balanced spaces around binary math operators and converts ASCII `-` into proper minus `−`,
    /// while keeping unary signs tight (e.g. `−x²`, `y = −x²`, `(−x² + y²)`).
    private static func formatMathSpacing(_ text: String) -> String {
        let chars = Array(text)
        var out: [Character] = []
        out.reserveCapacity(chars.count + 8)

        var i = 0
        while i < chars.count {
            let ch = chars[i]

            if spacedBinaryOperators.contains(ch) {
                let prevNonSpace = out.last(where: { $0 != " " })
                let isUnarySign = (ch == "-" || ch == "−" || ch == "+")
                    && (prevNonSpace == nil || unaryPredecessors.contains(prevNonSpace!))

                let displayOp: Character = (ch == "-") ? "−" : ch

                if isUnarySign {
                    // Keep unary minus/plus attached directly to its operand (e.g. `−x²`, `y = −x²`).
                    out.append(displayOp)
                    // Consume any space directly after unary sign only if none existed originally;
                    // preserve explicit user spacing if they typed one.
                    i += 1
                } else {
                    // Trim trailing spaces before the operator and insert exactly one space before & after.
                    while out.last == " " {
                        out.removeLast()
                    }
                    if !out.isEmpty {
                        out.append(" ")
                    }
                    out.append(displayOp)

                    // Skip existing spaces after the operator so we never produce double spaces.
                    var j = i + 1
                    while j < chars.count && chars[j] == " " {
                        j += 1
                    }
                    if j < chars.count {
                        out.append(" ")
                    }
                    i = j
                }
            } else {
                out.append(ch)
                i += 1
            }
        }

        return String(out)
    }

    // MARK: - Recursive Descent Parser

    private static func parseSequence(
        _ chars: [Character],
        start: Int,
        end: Int,
        supportsGlyph: (Character) -> Bool
    ) -> (String, Bool) {
        var output = ""
        var changed = false
        var i = start

        while i < end {
            let ch = chars[i]

            if ch == "\\" {
                let (token, nextIndex, didChange) = parseLatexCommand(chars, at: i, end: end, supportsGlyph: supportsGlyph)
                output.append(token)
                changed = changed || didChange
                i = nextIndex
            } else if ch == "^" || ch == "_" {
                let isSuper = (ch == "^")
                let map = isSuper ? superscriptMap : subscriptMap
                let (converted, nextIndex, didChange) = parseScript(chars, at: i, end: end, map: map, supportsGlyph: supportsGlyph)
                output.append(converted)
                changed = changed || didChange
                i = nextIndex
            } else {
                output.append(ch)
                i += 1
            }
        }

        return (output, changed)
    }

    /// Parses a LaTeX command starting at `chars[index] == "\\"`.
    private static func parseLatexCommand(
        _ chars: [Character],
        at index: Int,
        end: Int,
        supportsGlyph: (Character) -> Bool
    ) -> (String, Int, Bool) {
        let nameStart = index + 1
        guard nameStart < end else {
            return ("\\", end, false)
        }

        var nameEnd = nameStart
        while nameEnd < end, chars[nameEnd].isLetter {
            nameEnd += 1
        }

        // Non-alphabetic escape like `\,`, `\;`, `\!`, `\{`, `\}`, `\|`
        if nameEnd == nameStart {
            let single = String(chars[nameStart])
            if let space = spacingCommands[single] {
                return (space, nameStart + 1, true)
            }
            if let literal = escapedLiterals[single] {
                return (literal, nameStart + 1, true)
            }
            let raw = String(chars[index...nameStart])
            if let direct = latexLookup[raw] {
                return (direct, nameStart + 1, true)
            }
            return (raw, nameStart + 1, false)
        }

        let commandName = String(chars[nameStart..<nameEnd])
        let fullCommand = "\\" + commandName

        // 0a. Spacing & ignored layout commands (\quad, \qquad, \limits, \displaystyle, ...)
        if let space = spacingCommands[commandName] {
            return (space, nameEnd, true)
        }
        if ignoredStyleCommands.contains(commandName) {
            return ("", nameEnd, true)
        }

        // 0b. Delimiter sizing macros (\left, \right, \big, \Bigl, ...).
        // Swallow invisible "." delimiter (e.g. `\left.` or `\right.`).
        if delimiterSizingCommands.contains(commandName) {
            var after = nameEnd
            while after < end && chars[after] == " " {
                after += 1
            }
            if after < end && chars[after] == "." {
                return ("", after + 1, true)
            }
            return ("", nameEnd, true)
        }

        // 0c. Compound negation: \not=, \not\in, \not\subset, ...
        if commandName == "not", nameEnd < end {
            var targetStart = nameEnd
            while targetStart < end && chars[targetStart] == " " {
                targetStart += 1
            }
            if targetStart < end {
                if chars[targetStart] == "\\" {
                    let (targetGlyph, afterTarget, didResolve) = parseLatexCommand(chars, at: targetStart, end: end, supportsGlyph: supportsGlyph)
                    if didResolve, let negated = negatedPairs[targetGlyph] {
                        return (negated, afterTarget, true)
                    }
                } else {
                    let targetChar = String(chars[targetStart])
                    if let negated = negatedPairs[targetChar] {
                        return (negated, targetStart + 1, true)
                    }
                }
            }
        }

        // 0d. \pmod{n} -> (mod n)
        if commandName == "pmod",
           let (argChars, afterArg) = readBraceGroup(chars, at: nameEnd, end: end) {
            let (inner, _) = parseSequence(argChars, start: 0, end: argChars.count, supportsGlyph: supportsGlyph)
            return ("(mod \(inner))", afterArg, true)
        }

        // 0e. Text & upright wrappers: \text{...}, \mathrm{...}, \operatorname{...}, ...
        if textWrapperCommands.contains(commandName),
           let (argChars, afterArg) = readBraceGroup(chars, at: nameEnd, end: end) {
            // Check exact catalog match first (e.g. \mathrm{e} -> ℯ).
            let directForm = "\(fullCommand){\(String(argChars))}"
            if commandName == "mathrm", let exact = latexLookup[directForm] {
                return (exact, afterArg, true)
            }
            let (inner, _) = parseSequence(argChars, start: 0, end: argChars.count, supportsGlyph: supportsGlyph)
            return (inner, afterArg, true)
        }

        // 0f. Standard LaTeX operator names: \lim, \sin, \log, \Pr, \argmax, ...
        if operatorNames.contains(commandName) {
            return (commandName, nameEnd, true)
        }

        // 1. \frac{num}{den}
        if commandName == "frac" {
            if let (numChars, afterNum) = readBraceGroup(chars, at: nameEnd, end: end),
               let (denChars, afterDen) = readBraceGroup(chars, at: afterNum, end: end) {
                let (num, _) = parseSequence(numChars, start: 0, end: numChars.count, supportsGlyph: supportsGlyph)
                let (den, _) = parseSequence(denChars, start: 0, end: denChars.count, supportsGlyph: supportsGlyph)
                let key = "\(num)/\(den)"
                if let vulgar = vulgarFractions[key] {
                    return (vulgar, afterDen, true)
                }
                return ("\(num)/\(den)", afterDen, true)
            }
        }

        // 2. \sqrt{arg}
        if commandName == "sqrt" {
            if let (argChars, afterArg) = readBraceGroup(chars, at: nameEnd, end: end) {
                let (inner, _) = parseSequence(argChars, start: 0, end: argChars.count, supportsGlyph: supportsGlyph)
                let rendered = inner.count <= 1 ? "√\(inner)" : "√(\(inner))"
                return (rendered, afterArg, true)
            }
        }

        // 3. Combining accents with argument: \hat{x}, \vec{v}, \hat{\theta}, etc.
        if let combining = accentCombiningMap[commandName],
           let (argChars, afterArg) = readBraceGroup(chars, at: nameEnd, end: end) {
            let (inner, _) = parseSequence(argChars, start: 0, end: argChars.count, supportsGlyph: supportsGlyph)
            if !inner.isEmpty {
                return (inner + combining, afterArg, true)
            }
        }

        // 4. Single-argument LaTeX font commands: \mathbb{R}, \mathcal{F}, \mathfrak{g}, \mathbf{x}, \boldsymbol{\omega}, ...
        if let (argChars, afterArg) = readBraceGroup(chars, at: nameEnd, end: end) {
            let argRaw = String(argChars)
            let directForm = "\(fullCommand){\(argRaw)}"
            if let exact = latexLookup[directForm] {
                return (exact, afterArg, true)
            }

            // Support multi-character font blocks like \mathbf{xy} or \mathbb{RN}
            if argChars.count > 1, !argRaw.contains("\\") {
                var built = ""
                var allMatched = true
                for c in argChars {
                    if let mapped = latexLookup["\(fullCommand){\(c)}"] {
                        built.append(mapped)
                    } else if c == " " {
                        built.append(" ")
                    } else {
                        allMatched = false
                        break
                    }
                }
                if allMatched, !built.isEmpty {
                    return (built, afterArg, true)
                }
            }
        }

        // 5. Plain zero-argument LaTeX command: \omega, \infty, \sum, \in, \to, ...
        if let glyph = latexLookup[fullCommand] {
            return (glyph, nameEnd, true)
        }

        return (fullCommand, nameEnd, false)
    }

    /// Parses a `^` or `_` script starting at `chars[index]`.
    private static func parseScript(
        _ chars: [Character],
        at index: Int,
        end: Int,
        map: [Character: Character],
        supportsGlyph: (Character) -> Bool
    ) -> (String, Int, Bool) {
        let marker = chars[index]
        let next = index + 1
        guard next < end else {
            return (String(marker), next, false)
        }

        // Case A: Braced group `^{...}` or `_{...}`
        if chars[next] == "{" {
            guard let (innerChars, afterBrace) = readBraceGroup(chars, at: next, end: end) else {
                // Unclosed brace while user is still typing: leave untouched.
                return (String(marker), next, false)
            }
            guard !innerChars.isEmpty else {
                return (String(chars[index..<afterBrace]), afterBrace, false)
            }
            let (resolved, innerChanged) = parseSequence(innerChars, start: 0, end: innerChars.count, supportsGlyph: supportsGlyph)
            if let mapped = convertString(resolved, using: map, supportsGlyph: supportsGlyph) {
                return (mapped, afterBrace, true)
            }
            if innerChanged {
                let fallback = resolved.count == 1 ? "\(marker)\(resolved)" : "\(marker){\(resolved)}"
                return (fallback, afterBrace, true)
            }
            return (String(chars[index..<afterBrace]), afterBrace, false)
        }

        // Case B: LaTeX command directly after `^` or `_`, e.g. `x^\beta` or `x_\theta`
        if chars[next] == "\\" {
            let (resolved, afterCmd, didResolve) = parseLatexCommand(chars, at: next, end: end, supportsGlyph: supportsGlyph)
            if didResolve, let mapped = convertString(resolved, using: map, supportsGlyph: supportsGlyph) {
                return (mapped, afterCmd, true)
            }
            return (String(marker) + resolved, afterCmd, didResolve)
        }

        // Case C: Unbraced sign + digits/letter (e.g. `x^-1`, `10^-6`, `x^-n`)
        if (chars[next] == "-" || chars[next] == "+"), next + 1 < end {
            let afterSign = next + 1
            if chars[afterSign].isNumber {
                var endNum = afterSign
                while endNum < end, chars[endNum].isNumber {
                    endNum += 1
                }
                let raw = String(chars[next..<endNum])
                if let mapped = convertString(raw, using: map, supportsGlyph: supportsGlyph) {
                    return (mapped, endNum, true)
                }
            } else if chars[afterSign].isLetter {
                let raw = String(chars[next...afterSign])
                if let mapped = convertString(raw, using: map, supportsGlyph: supportsGlyph) {
                    return (mapped, afterSign + 1, true)
                }
            }
        }

        // Case D: Unbraced digit run (e.g. `x^2`, `2^10`, `x_12`)
        if chars[next].isNumber {
            var endNum = next
            while endNum < end, chars[endNum].isNumber {
                endNum += 1
            }
            let raw = String(chars[next..<endNum])
            if let mapped = convertString(raw, using: map, supportsGlyph: supportsGlyph) {
                return (mapped, endNum, true)
            }
            return (String(chars[index..<endNum]), endNum, false)
        }

        // Case E: Single character (e.g. `x^n`, `A^T`, `x_i`)
        if let mapped = map[chars[next]], supportsGlyph(mapped) {
            return (String(mapped), next + 1, true)
        }

        return (String(marker), next, false)
    }

    /// Reads a balanced `{...}` group starting at `chars[index] == "{"`.
    private static func readBraceGroup(_ chars: [Character], at index: Int, end: Int) -> ([Character], Int)? {
        guard index < end, chars[index] == "{" else { return nil }
        var depth = 0
        var i = index
        while i < end {
            if chars[i] == "{" {
                depth += 1
            } else if chars[i] == "}" {
                depth -= 1
                if depth == 0 {
                    let inner = Array(chars[(index + 1)..<i])
                    return (inner, i + 1)
                }
            }
            i += 1
        }
        return nil
    }

    private static func convertString(
        _ text: String,
        using map: [Character: Character],
        supportsGlyph: (Character) -> Bool
    ) -> String? {
        guard !text.isEmpty else { return nil }
        var out = ""
        out.reserveCapacity(text.count)
        for ch in text {
            if ch == " " {
                out.append(" ")
            } else if let mapped = map[ch], supportsGlyph(mapped) {
                out.append(mapped)
            } else {
                return nil
            }
        }
        return out
    }
}
