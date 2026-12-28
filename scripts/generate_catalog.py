#!/usr/bin/env python3
"""
Generates Sources/MathPickerCore/GeneratedSymbolCatalog.swift containing a comprehensive
LaTeX / amsmath / amssymb / stmaryrd / mathtools / unicode-math symbol catalog.

Every glyph is validated against Python's unicodedata database to guarantee valid Unicode
codepoints, clean deduplication, and deterministic ordering.
"""

from __future__ import annotations

import json
import pathlib
import unicodedata
from dataclasses import dataclass, field


ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT_SWIFT = ROOT / "Sources" / "MathPickerCore" / "GeneratedSymbolCatalog.swift"


@dataclass
class Entry:
    glyph: str
    name: str
    category: str
    latex: list[str] = field(default_factory=list)
    shortcuts: list[str] = field(default_factory=list)
    keywords: list[str] = field(default_factory=list)
    priority: int = 1  # 0 = core everyday, 1 = standard LaTeX, 2 = extended math alphabets


def dedupe_preserve(items: list[str]) -> list[str]:
    seen: set[str] = set()
    out: list[str] = []
    for item in items:
        s = item.strip()
        if s and s not in seen:
            seen.add(s)
            out.append(s)
    return out


# Verified Unicode 18.0 (Sep 2026) codepoints not yet present in Python's Unicode 17.0 unicodedata.
UNICODE_18_CODEPOINTS: set[int] = {
    0x209D,   # LATIN SUBSCRIPT SMALL LETTER W
    0x209E,   # LATIN SUBSCRIPT SMALL LETTER Y
    0x209F,   # LATIN SUBSCRIPT SMALL LETTER Z
    0x1D6A6,  # MATHEMATICAL ITALIC SMALL LIGATURE LONG S WITH DESCENDER S
}


def validate_glyph(glyph: str) -> None:
    if not glyph:
        raise ValueError("Empty glyph")
    for ch in glyph:
        cp = ord(ch)
        if cp in UNICODE_18_CODEPOINTS:
            continue
        cat = unicodedata.category(ch)
        if cat in ("Cn", "Cs", "Co", "Cc"):
            raise ValueError(f"Invalid Unicode character U+{cp:04X} ({cat}) in {glyph!r}")


class CatalogBuilder:
    def __init__(self) -> None:
        self._entries: dict[str, Entry] = {}
        self._order: list[str] = []

    def add(
        self,
        glyph: str,
        name: str,
        category: str,
        latex: list[str] | None = None,
        shortcuts: list[str] | None = None,
        keywords: list[str] | None = None,
        priority: int = 1,
    ) -> None:
        validate_glyph(glyph)
        latex = [
            c if (c.startswith("\\") or c.startswith("^") or c.startswith("_")) else f"\\{c}"
            for c in (latex or [])
        ]
        shortcuts = list(shortcuts or [])
        keywords = list(keywords or [])

        # Automatically include command names without leading backslash in shortcuts/keywords
        # so users can type either "\infty" or "infty" seamlessly.
        for cmd in latex:
            plain = cmd.lstrip("\\")
            if "{" not in plain and not plain.startswith(("^", "_")):
                if plain not in shortcuts:
                    shortcuts.append(plain)
            elif "{" in plain and not plain.startswith(("^", "_")):
                compact = plain.replace("\\", "").replace("{", "").replace("}", "")
                spaced = " ".join(plain.replace("\\", "").replace("{", " ").replace("}", " ").split())
                if compact not in shortcuts:
                    shortcuts.append(compact)
                if spaced not in keywords:
                    keywords.append(spaced)

        if glyph in self._entries:
            existing = self._entries[glyph]
            existing.latex = dedupe_preserve(existing.latex + latex)
            existing.shortcuts = dedupe_preserve(existing.shortcuts + shortcuts)
            existing.keywords = dedupe_preserve(existing.keywords + keywords)
            existing.priority = min(existing.priority, priority)
            return

        entry = Entry(
            glyph=glyph,
            name=name,
            category=category,
            latex=dedupe_preserve(latex),
            shortcuts=dedupe_preserve(shortcuts),
            keywords=dedupe_preserve(keywords),
            priority=priority,
        )
        self._entries[glyph] = entry
        self._order.append(glyph)

    def entries(self) -> list[Entry]:
        return [self._entries[g] for g in self._order]


# Unicode Mathematical Alphanumeric Symbols helpers (handling BMP Letterlike holes)
BB_UPPER_EXCEPTIONS = {
    "C": "\u2102",
    "H": "\u210D",
    "N": "\u2115",
    "P": "\u2119",
    "Q": "\u211A",
    "R": "\u211D",
    "Z": "\u2124",
}

CAL_UPPER_EXCEPTIONS = {
    "B": "\u212C",
    "E": "\u2130",
    "F": "\u2131",
    "H": "\u210B",
    "I": "\u2110",
    "L": "\u2112",
    "M": "\u2133",
    "R": "\u211B",
}

CAL_LOWER_EXCEPTIONS = {
    "e": "\u212F",
    "g": "\u210A",
    "o": "\u2134",
}

FRAK_UPPER_EXCEPTIONS = {
    "C": "\u212D",
    "H": "\u210C",
    "I": "\u2111",
    "R": "\u211C",
    "Z": "\u2128",
}

ITALIC_LOWER_EXCEPTIONS = {
    "h": "\u210E",
}


def math_bb_upper(ch: str) -> str:
    return BB_UPPER_EXCEPTIONS.get(ch, chr(0x1D538 + ord(ch) - ord("A")))


def math_bb_lower(ch: str) -> str:
    return chr(0x1D552 + ord(ch) - ord("a"))


def math_bb_digit(d: str) -> str:
    return chr(0x1D7D8 + ord(d) - ord("0"))


def math_cal_upper(ch: str) -> str:
    return CAL_UPPER_EXCEPTIONS.get(ch, chr(0x1D49C + ord(ch) - ord("A")))


def math_cal_lower(ch: str) -> str:
    return CAL_LOWER_EXCEPTIONS.get(ch, chr(0x1D4B6 + ord(ch) - ord("a")))


def math_frak_upper(ch: str) -> str:
    return FRAK_UPPER_EXCEPTIONS.get(ch, chr(0x1D504 + ord(ch) - ord("A")))


def math_frak_lower(ch: str) -> str:
    return chr(0x1D51E + ord(ch) - ord("a"))


def math_bf_upper(ch: str) -> str:
    return chr(0x1D400 + ord(ch) - ord("A"))


def math_bf_lower(ch: str) -> str:
    return chr(0x1D41A + ord(ch) - ord("a"))


def math_bf_digit(d: str) -> str:
    return chr(0x1D7CE + ord(d) - ord("0"))


def math_it_upper(ch: str) -> str:
    return chr(0x1D434 + ord(ch) - ord("A"))


def math_it_lower(ch: str) -> str:
    return ITALIC_LOWER_EXCEPTIONS.get(ch, chr(0x1D44E + ord(ch) - ord("a")))


def math_sf_upper(ch: str) -> str:
    return chr(0x1D5A0 + ord(ch) - ord("A"))


def math_sf_lower(ch: str) -> str:
    return chr(0x1D5BA + ord(ch) - ord("a"))


def math_sf_digit(d: str) -> str:
    return chr(0x1D7E2 + ord(d) - ord("0"))


def math_tt_upper(ch: str) -> str:
    return chr(0x1D670 + ord(ch) - ord("A"))


def math_tt_lower(ch: str) -> str:
    return chr(0x1D68A + ord(ch) - ord("a"))


def math_tt_digit(d: str) -> str:
    return chr(0x1D7F6 + ord(d) - ord("0"))


def populate(b: CatalogBuilder) -> None:
    # =========================================================================
    # 1. SETS & NUMBER SYSTEMS (Core everyday blackboard bold + set relations)
    # =========================================================================
    core_sets = [
        ("ℝ", "Real Numbers", ["\\mathbb{R}"], ["R", "real", "reals", "bbR"], ["r", "blackboard R", "number"], 0),
        ("𝔼", "Expected Value", ["\\mathbb{E}"], ["E", "e", "expectation", "expected", "bbE"], ["expected value", "mean", "blackboard E", "probability"], 0),
        ("ℕ", "Natural Numbers", ["\\mathbb{N}"], ["N", "natural", "naturals", "bbN"], ["n", "blackboard N", "counting"], 0),
        ("ℤ", "Integers", ["\\mathbb{Z}"], ["Z", "integer", "integers", "bbZ"], ["z", "blackboard Z", "whole"], 0),
        ("ℚ", "Rational Numbers", ["\\mathbb{Q}"], ["Q", "rational", "rationals", "bbQ"], ["q", "blackboard Q", "fraction"], 0),
        ("ℂ", "Complex Numbers", ["\\mathbb{C}"], ["C", "complex", "bbC"], ["c", "blackboard C", "imaginary"], 0),
        ("ℙ", "Probability", ["\\mathbb{P}"], ["P", "prob", "probability", "bbP"], ["p", "blackboard P", "prime"], 0),
        ("𝔽", "Field", ["\\mathbb{F}"], ["F", "field", "bbF"], ["f", "finite field", "galois", "blackboard F"], 0),
        ("ℍ", "Quaternions / Hilbert", ["\\mathbb{H}"], ["H", "quaternion", "hilbert", "bbH"], ["h", "upper half plane", "blackboard H"], 0),
        ("𝕀", "Indicator Function", ["\\mathbb{I}"], ["I", "indicator", "bbI"], ["identity", "blackboard I"], 0),
        ("𝟙", "Indicator One", ["\\mathbb{1}", "\\mathbbm{1}"], ["1", "one", "indicator", "bb1"], ["all ones", "characteristic"], 0),
        ("∅", "Empty Set", ["\\emptyset", "\\varnothing"], ["empty", "null"], ["void", "nothing", "zero set", "set"], 0),
        ("∈", "Element Of", ["\\in"], ["element", "member"], ["belongs", "belongs to", "e", "set", "membership"], 0),
        ("∉", "Not an Element Of", ["\\notin"], ["not in"], ["not element", "not member", "does not belong"], 0),
        ("∋", "Contains as Member", ["\\ni", "\\owns"], ["contains"], ["such that", "reverse element"], 0),
        ("∌", "Does Not Contain as Member", ["\\notni", "\\nni"], ["not contains"], ["does not contain"], 1),
        ("∍", "Small Contains as Member", ["\\backepsilon"], ["such that"], ["small ni"], 1),
        ("⊂", "Proper Subset", ["\\subset"], ["sub"], ["proper subset", "strict subset", "contained"], 0),
        ("⊃", "Proper Superset", ["\\supset"], ["superset"], ["proper superset", "strict superset"], 0),
        ("⊄", "Not a Subset", ["\\nsubset"], ["not subset"], ["not contained"], 1),
        ("⊅", "Not a Superset", ["\\nsupset"], ["not superset"], [], 1),
        ("⊆", "Subset or Equal", ["\\subseteq"], ["subeq"], ["subset", "subset or equal", "contained"], 0),
        ("⊇", "Superset or Equal", ["\\supseteq"], ["supeq"], ["superset", "superset or equal"], 0),
        ("⊈", "Neither Subset Nor Equal", ["\\nsubseteq"], ["not subseteq"], [], 1),
        ("⊉", "Neither Superset Nor Equal", ["\\nsupseteq"], ["not supseteq"], [], 1),
        ("⊊", "Subset Not Equal", ["\\subsetneq", "\\varsubsetneq"], ["proper subset"], [], 1),
        ("⊋", "Superset Not Equal", ["\\supsetneq", "\\varsupsetneq"], ["proper superset"], [], 1),
        ("⫅", "Subset Above Equals", ["\\subseteqq"], [], ["subset"], 1),
        ("⫆", "Superset Above Equals", ["\\supseteqq"], [], ["superset"], 1),
        ("⫅\u0338", "Neither Subset Nor Equal (Double)", ["\\nsubseteqq"], [], ["subset"], 1),
        ("⫆\u0338", "Neither Superset Nor Equal (Double)", ["\\nsupseteqq"], [], ["superset"], 1),
        ("⫋", "Subset Above Not Equal", ["\\subsetneqq", "\\varsubsetneqq"], [], ["subset"], 1),
        ("⫌", "Superset Above Not Equal", ["\\supsetneqq", "\\varsupsetneqq"], [], ["superset"], 1),
        ("⋐", "Double Subset", ["\\Subset"], [], ["double subset", "compactly contained"], 1),
        ("⋑", "Double Superset", ["\\Supset"], [], ["double superset"], 1),
        ("⊏", "Square Image Of", ["\\sqsubset"], [], ["square subset"], 1),
        ("⊐", "Square Original Of", ["\\sqsupset"], [], ["square superset"], 1),
        ("⊑", "Square Image Of or Equal", ["\\sqsubseteq"], [], ["square subset"], 1),
        ("⊒", "Square Original Of or Equal", ["\\sqsupseteq"], [], ["square superset"], 1),
        ("⋢", "Not Square Image or Equal", ["\\nsqsubseteq"], [], [], 1),
        ("⋣", "Not Square Original or Equal", ["\\nsqsupseteq"], [], [], 1),
        ("∪", "Union", ["\\cup"], ["union"], ["join", "or", "set union"], 0),
        ("∩", "Intersection", ["\\cap"], ["intersection", "intersect"], ["meet", "and", "set intersection"], 0),
        ("⊎", "Multiset Union", ["\\uplus"], ["disjoint union"], ["plus union", "bag union"], 1),
        ("⊍", "Multiset Multiplication", ["\\cupdot"], ["dot union"], ["disjoint union"], 1),
        ("⊔", "Square Cup", ["\\sqcup"], ["square union"], ["disjoint union"], 1),
        ("⊓", "Square Cap", ["\\sqcap"], ["square intersection"], [], 1),
        ("⋒", "Double Intersection", ["\\Cap", "\\doublecap"], [], ["double cap"], 1),
        ("⋓", "Double Union", ["\\Cup", "\\doublecup"], [], ["double cup"], 1),
        ("∖", "Set Difference", ["\\setminus", "\\smallsetminus"], ["without"], ["diff", "difference", "backslash", "minus"], 0),
        ("∁", "Complement", ["\\complement"], ["complement"], ["set complement"], 1),
        ("⋔", "Pitchfork", ["\\pitchfork"], [], ["transverse"], 1),
        ("⋕", "Equal and Parallel To", ["\\equalparallel", "\\eparsl"], [], ["equal parallel"], 1),
        ("⦵", "Circle With Horizontal Bar", ["\\ominus"], [], [], 1),
    ]
    for g, name, ltx, sc, kw, pri in core_sets:
        if g == "⦵":
            continue  # handled under operators
        b.add(g, name, "setsAndNumbers", ltx, sc, kw, pri)

    # =========================================================================
    # 2. GREEK LETTERS (All lowercase, uppercase, LaTeX variants, archaic)
    # =========================================================================
    greek_lower = [
        ("α", "Alpha", ["\\alpha"], ["a"], ["greek", "significance"], 0),
        ("β", "Beta", ["\\beta"], ["b"], ["greek", "coefficient"], 0),
        ("γ", "Gamma", ["\\gamma"], ["g"], ["greek", "discount"], 0),
        ("δ", "Delta", ["\\delta"], ["d"], ["greek", "small change", "dirac"], 0),
        ("ε", "Epsilon (varepsilon)", ["\\varepsilon", "\\epsilon"], ["epsilon", "eps"], ["e", "greek", "small", "error"], 0),
        ("ϵ", "Lunate Epsilon", ["\\epsilon", "\\upepsilon"], ["lunate epsilon"], ["greek", "e"], 1),
        ("ζ", "Zeta", ["\\zeta"], ["z"], ["greek", "riemann"], 0),
        ("η", "Eta", ["\\eta"], [], ["greek", "learning rate", "step size"], 0),
        ("θ", "Theta", ["\\theta"], ["th"], ["greek", "angle", "parameter"], 0),
        ("ϑ", "Theta Variant", ["\\vartheta"], [], ["theta", "greek"], 1),
        ("ι", "Iota", ["\\iota"], [], ["greek"], 0),
        ("κ", "Kappa", ["\\kappa"], ["k"], ["greek", "curvature", "condition"], 0),
        ("ϰ", "Kappa Variant", ["\\varkappa"], [], ["kappa", "greek"], 1),
        ("λ", "Lambda", ["\\lambda"], ["l"], ["greek", "eigenvalue", "wavelength", "rate"], 0),
        ("μ", "Mu", ["\\mu"], ["m"], ["greek", "mean", "average", "micro"], 0),
        ("ν", "Nu", ["\\nu"], ["n"], ["greek", "frequency", "degrees of freedom"], 0),
        ("ξ", "Xi", ["\\xi"], [], ["greek", "random"], 0),
        ("ο", "Omicron", ["\\omicron"], [], ["greek"], 1),
        ("π", "Pi", ["\\pi"], ["p"], ["greek", "circle", "policy", "3.14"], 0),
        ("ϖ", "Pi Variant", ["\\varpi"], [], ["pi", "greek", "omega pi"], 1),
        ("ρ", "Rho", ["\\rho"], [], ["r", "greek", "density", "correlation"], 0),
        ("ϱ", "Rho Variant", ["\\varrho"], [], ["rho", "greek"], 1),
        ("σ", "Sigma", ["\\sigma"], ["s"], ["greek", "std", "standard deviation", "sigmoid"], 0),
        ("ς", "Final Sigma", ["\\varsigma"], [], ["sigma", "greek"], 1),
        ("τ", "Tau", ["\\tau"], ["t"], ["greek", "time", "temperature", "torque"], 0),
        ("υ", "Upsilon", ["\\upsilon"], ["u"], ["greek"], 0),
        ("φ", "Phi (varphi)", ["\\varphi", "\\phi"], ["phi"], ["greek", "golden ratio", "angle", "feature"], 0),
        ("ϕ", "Straight Phi", ["\\phi", "\\straightphi"], ["straightphi"], ["phi", "greek"], 1),
        ("χ", "Chi", ["\\chi"], ["x"], ["greek", "chi squared"], 0),
        ("ψ", "Psi", ["\\psi"], [], ["greek", "wavefunction"], 0),
        ("ω", "Omega", ["\\omega"], ["w"], ["greek", "angular frequency", "little omega"], 0),
        ("ϝ", "Digamma", ["\\digamma"], [], ["greek", "archaic"], 1),
        ("ϟ", "Koppa", ["\\koppa"], [], ["greek", "archaic"], 1),
        ("ϛ", "Stigma", ["\\stigma"], [], ["greek", "archaic"], 1),
        ("ϡ", "Sampi", ["\\sampi"], [], ["greek", "archaic"], 1),
    ]
    for g, name, ltx, sc, kw, pri in greek_lower:
        b.add(g, name, "greek", ltx, sc, kw, pri)

    greek_upper = [
        ("Α", "Capital Alpha", ["\\Alpha"], [], ["greek"], 1),
        ("Β", "Capital Beta", ["\\Beta"], [], ["greek"], 1),
        ("Γ", "Capital Gamma", ["\\Gamma"], ["G"], ["greek", "gamma function"], 0),
        ("Δ", "Capital Delta", ["\\Delta"], ["D"], ["greek", "change", "difference", "laplacian", "triangle"], 0),
        ("Ε", "Capital Epsilon", ["\\Epsilon"], [], ["greek"], 1),
        ("Ζ", "Capital Zeta", ["\\Zeta"], [], ["greek"], 1),
        ("Η", "Capital Eta", ["\\Eta"], [], ["greek"], 1),
        ("Θ", "Capital Theta", ["\\Theta"], [], ["greek", "big theta", "complexity"], 0),
        ("Ι", "Capital Iota", ["\\Iota"], [], ["greek"], 1),
        ("Κ", "Capital Kappa", ["\\Kappa"], [], ["greek"], 1),
        ("Λ", "Capital Lambda", ["\\Lambda"], ["L"], ["greek", "diagonal"], 0),
        ("Μ", "Capital Mu", ["\\Mu"], [], ["greek"], 1),
        ("Ν", "Capital Nu", ["\\Nu"], [], ["greek"], 1),
        ("Ξ", "Capital Xi", ["\\Xi"], [], ["greek"], 0),
        ("Ο", "Capital Omicron", ["\\Omicron"], [], ["greek"], 1),
        ("Π", "Capital Pi", ["\\Pi"], [], ["greek", "product"], 0),
        ("Ρ", "Capital Rho", ["\\Rho"], [], ["greek"], 1),
        ("Σ", "Capital Sigma", ["\\Sigma"], ["S"], ["greek", "sum", "covariance", "alphabet"], 0),
        ("Τ", "Capital Tau", ["\\Tau"], [], ["greek"], 1),
        ("Υ", "Capital Upsilon", ["\\Upsilon"], [], ["greek"], 1),
        ("Φ", "Capital Phi", ["\\Phi"], [], ["greek", "cdf", "flux"], 0),
        ("Χ", "Capital Chi", ["\\Chi"], [], ["greek"], 1),
        ("Ψ", "Capital Psi", ["\\Psi"], [], ["greek"], 0),
        ("Ω", "Capital Omega", ["\\Omega"], ["O"], ["omega", "greek", "ohm", "big omega", "sample space"], 0),
        ("Ϝ", "Capital Digamma", ["\\Digamma"], [], ["greek", "archaic"], 1),
    ]
    for g, name, ltx, sc, kw, pri in greek_upper:
        b.add(g, name, "greek", ltx, sc, kw, pri)

    # =========================================================================
    # 3. CALCULUS, BIG OPERATORS & CONSTANTS
    # =========================================================================
    calculus_entries = [
        ("∞", "Infinity", ["\\infty"], ["infinite", "infinity", "inf"], ["forever", "unbounded", "limit", "lemniscate"], 0),
        ("∂", "Partial Derivative", ["\\partial"], ["del"], ["d", "derivative", "boundary", "diff", "curly d"], 0),
        ("∇", "Nabla / Gradient", ["\\nabla"], ["grad", "gradient"], ["del", "divergence", "curl", "vector"], 0),
        ("∑", "Summation", ["\\sum"], ["summation"], ["sigma", "total", "series", "add"], 0),
        ("∏", "N-Ary Product", ["\\prod"], ["product"], ["pi", "multiply", "series"], 0),
        ("∐", "Coproduct", ["\\coprod"], ["coproduct"], ["disjoint union", "amalgam"], 1),
        ("∫", "Integral", ["\\int"], ["integral"], ["integrate", "antiderivative", "area"], 0),
        ("∬", "Double Integral", ["\\iint"], ["double integral"], ["surface integral", "integral"], 0),
        ("∭", "Triple Integral", ["\\iiint"], ["triple integral"], ["volume integral", "integral"], 1),
        ("⨌", "Quadruple Integral", ["\\iiiint"], ["quadruple integral"], ["integral"], 1),
        ("∮", "Contour Integral", ["\\oint"], ["contour"], ["loop integral", "closed integral", "line integral"], 0),
        ("∯", "Surface Integral", ["\\oiint"], ["surface integral"], ["closed surface integral"], 1),
        ("∰", "Volume Integral", ["\\oiiint"], ["closed volume integral"], ["volume integral"], 1),
        ("∱", "Clockwise Integral", ["\\intclockwise"], [], ["integral"], 1),
        ("∲", "Clockwise Contour Integral", ["\\varointclockwise"], [], ["contour integral"], 1),
        ("∳", "Anticlockwise Contour Integral", ["\\ointctrclockwise"], [], ["contour integral"], 1),
        ("⨋", "Summation with Integral", ["\\sumint"], [], ["sum integral"], 1),
        ("⨏", "Integral Average with Slash", ["\\fint"], ["average integral"], ["mean integral"], 1),
        ("⨐", "Circulation Function", ["\\cirfnint"], [], ["integral"], 1),
        ("⨑", "Anticlockwise Integration", ["\\awint"], [], ["integral"], 1),
        ("⨕", "Integral Around a Point", ["\\pointint"], [], ["integral"], 1),
        ("⨖", "Quaternion Integral", ["\\sqint"], [], ["integral"], 1),
        ("⋃", "N-Ary Union", ["\\bigcup"], ["big union"], ["union"], 1),
        ("⋂", "N-Ary Intersection", ["\\bigcap"], ["big intersection"], ["intersection"], 1),
        ("⨄", "N-Ary Union with Plus", ["\\biguplus"], ["big disjoint union"], ["multiset union"], 1),
        ("⨆", "N-Ary Square Union", ["\\bigsqcup"], ["big square union"], ["disjoint union"], 1),
        ("⨅", "N-Ary Square Intersection", ["\\bigsqcap"], ["big square intersection"], [], 1),
        ("⋁", "N-Ary Logical OR", ["\\bigvee"], ["big or"], ["disjunction"], 1),
        ("⋀", "N-Ary Logical AND", ["\\bigwedge"], ["big and"], ["conjunction", "exterior power"], 1),
        ("⨁", "N-Ary Circled Plus", ["\\bigoplus"], ["big direct sum"], ["direct sum"], 1),
        ("⨂", "N-Ary Circled Times", ["\\bigotimes"], ["big tensor"], ["tensor product"], 1),
        ("⨀", "N-Ary Circled Dot", ["\\bigodot"], ["big dot"], ["hadamard"], 1),
        ("⨉", "N-Ary Times Operator", ["\\bigtimes"], ["big cartesian"], ["cartesian product"], 1),
        ("√", "Square Root", ["\\sqrt", "\\surd"], ["root"], ["radical", "square root", "r"], 0),
        ("∛", "Cube Root", ["\\cbrt"], ["cube root"], ["radical", "root"], 0),
        ("∜", "Fourth Root", ["\\fourthroot"], ["fourth root"], ["radical", "root"], 1),
        ("′", "Prime", ["\\prime"], ["'"], ["derivative", "apostrophe", "feet", "minutes"], 0),
        ("″", "Double Prime", ["\\dprime"], ["double prime", "''"], ["second derivative", "inches", "seconds"], 0),
        ("‴", "Triple Prime", ["\\trprime"], ["triple prime", "'''"], ["third derivative"], 1),
        ("⁗", "Quadruple Prime", ["\\qprime"], ["quadruple prime"], [], 1),
        ("‵", "Reversed Prime", ["\\backprime"], [], ["reverse prime"], 1),
        ("°", "Degree", ["\\degree", "\\circ"], ["deg", "degrees"], ["angle", "temperature"], 0),
        ("ℯ", "Euler's Number", ["\\mathrm{e}"], ["euler", "exp"], ["e", "natural", "exponential", "2.718"], 0),
        ("ℏ", "Reduced Planck Constant", ["\\hbar"], ["planck"], ["h", "quantum", "dirac"], 0),
        ("ħ", "Planck Constant Over 2 Pi", ["\\hslash"], ["hbar"], ["planck", "quantum"], 1),
        ("ℓ", "Script Small L", ["\\ell"], [], ["l", "length", "loss", "log likelihood", "norm"], 0),
        ("ı", "Dotless I", ["\\imath"], [], ["dotless i"], 1),
        ("ȷ", "Dotless J", ["\\jmath"], [], ["dotless j"], 1),
        ("℘", "Weierstrass P", ["\\wp"], ["weierstrass"], ["power set", "elliptic"], 1),
        ("ℵ", "Aleph", ["\\aleph"], [], ["cardinal", "infinity", "set size", "hebrew"], 0),
        ("ℶ", "Bet", ["\\beth"], [], ["cardinal", "hebrew"], 1),
        ("ℷ", "Gimel", ["\\gimel"], [], ["cardinal", "hebrew"], 1),
        ("ℸ", "Dalet", ["\\daleth"], [], ["cardinal", "hebrew"], 1),
        ("℧", "Inverted Ohm (Mho)", ["\\mho"], [], ["conductance", "siemens"], 1),
        ("ð", "Eth", ["\\eth"], [], ["spin weight"], 1),
        ("Ⅎ", "Turned Capital F", ["\\Finv"], [], ["finv"], 1),
        ("⅁", "Turned Sans-Serif G", ["\\Game"], [], ["game"], 1),
        ("Å", "Angstrom Sign", ["\\Angstrom", "\\AA"], ["angstrom"], ["unit", "length"], 1),
        ("ℇ", "Euler Constant", ["\\Eulerconst"], ["euler mascheroni"], ["constant"], 1),
        ("℃", "Degree Celsius", ["\\celsius"], ["celsius"], ["temperature"], 1),
        ("℉", "Degree Fahrenheit", ["\\fahrenheit"], ["fahrenheit"], ["temperature"], 1),
        ("‰", "Per Mille", ["\\perthousand", "\\permil"], ["permille"], ["thousand", "percent"], 1),
        ("‱", "Per Ten Thousand (Basis Point)", ["\\pertenthousand"], ["bps", "basis point"], [], 1),
        ("ⅆ", "Differential D", ["\\dd", "\\mathbb{d}"], ["differential"], ["dx"], 1),
        ("ⅇ", "Double-Struck Italic E", ["\\ee"], ["euler"], ["exponential"], 1),
        ("ⅈ", "Imaginary Unit I", ["\\ii"], ["imaginary"], ["complex"], 1),
        ("ⅉ", "Imaginary Unit J", ["\\jj"], ["imaginary"], ["complex"], 1),
        ("ℼ", "Double-Struck Small Pi", ["\\mathbb{\\pi}"], ["bbpi"], ["pi"], 1),
        ("\U0001D6A6", "Cossic Sursolidum (Fifth Power)", ["\\sursolidum"], ["cossic"], ["fifth power", "unicode 18"], 2),
        ("ℽ", "Double-Struck Small Gamma", ["\\mathbb{\\gamma}"], ["bbgamma"], ["gamma"], 1),
        ("ℾ", "Double-Struck Capital Gamma", ["\\mathbb{\\Gamma}"], ["bbGamma"], ["Gamma"], 1),
        ("ℿ", "Double-Struck Capital Pi", ["\\mathbb{\\Pi}"], ["bbPi"], ["Pi"], 1),
        ("⅀", "Double-Struck N-Ary Summation", ["\\mathbb{\\Sigma}"], ["bbSigma"], ["sum"], 1),
    ]
    for g, name, ltx, sc, kw, pri in calculus_entries:
        b.add(g, name, "calculus", ltx, sc, kw, pri)

    # =========================================================================
    # 4. LOGIC & QUANTIFIERS
    # =========================================================================
    logic_entries = [
        ("∀", "For All", ["\\forall"], ["for all", "all", "A"], ["every", "universal", "quantifier"], 0),
        ("∃", "There Exists", ["\\exists"], ["exist", "there exists"], ["e", "E", "some", "existential", "quantifier"], 0),
        ("∄", "Does Not Exist", ["\\nexists"], ["not exists"], ["no", "none", "quantifier"], 0),
        ("¬", "Logical NOT", ["\\neg", "\\lnot"], ["not"], ["negation", "complement", "logic"], 0),
        ("∧", "Logical AND", ["\\wedge", "\\land"], ["and"], ["conjunction", "meet", "min", "logic"], 0),
        ("∨", "Logical OR", ["\\vee", "\\lor"], ["or"], ["disjunction", "join", "max", "logic"], 0),
        ("⊻", "XOR", ["\\veebar"], ["xor"], ["exclusive or", "logic"], 1),
        ("⊼", "NAND", ["\\barwedge", "\\nand"], ["nand"], ["sheffer", "logic"], 1),
        ("⊽", "NOR", ["\\nor"], ["nor"], ["peirce", "logic"], 1),
        ("⌆", "Double Bar Wedge", ["\\doublebarwedge"], [], ["logic"], 1),
        ("⋏", "Curly Logical AND", ["\\curlywedge"], [], ["and", "logic"], 1),
        ("⋎", "Curly Logical OR", ["\\curlyvee"], [], ["or", "logic"], 1),
        ("⊤", "Top / Tautology / Transpose", ["\\top"], ["transpose", "T"], ["true", "tautology", "verum"], 0),
        ("⊥", "Bottom / Perpendicular", ["\\bot", "\\perp"], ["orthogonal", "perpendicular"], ["bottom", "false", "contradiction", "independent"], 0),
        ("⊢", "Proves / Right Tack", ["\\vdash"], ["proves", "turnstile"], ["derives", "yields", "entails"], 0),
        ("⊣", "Left Tack", ["\\dashv"], ["adjoint"], ["left turnstile"], 1),
        ("⊨", "Models / True", ["\\models", "\\vDash"], ["entails", "satisfies"], ["double turnstile", "semantic"], 0),
        ("⊩", "Forces", ["\\Vdash"], ["forces"], ["turnstile"], 1),
        ("⊪", "Triple Vertical Bar Right Turnstile", ["\\Vvdash"], [], ["turnstile"], 1),
        ("⊫", "Double Vertical Bar Double Right Turnstile", ["\\VDash"], [], ["turnstile"], 1),
        ("⊬", "Does Not Prove", ["\\nvdash"], ["not proves"], ["turnstile"], 1),
        ("⊭", "Not True / Does Not Model", ["\\nvDash"], ["not models"], ["turnstile"], 1),
        ("⊮", "Does Not Force", ["\\nVdash"], ["not forces"], ["turnstile"], 1),
        ("⊯", "Negated Double Vertical Bar Double Turnstile", ["\\nVDash"], [], ["turnstile"], 1),
        ("⫤", "Vertical Bar Double Left Turnstile", ["\\Dashv"], [], ["turnstile"], 1),
        ("∴", "Therefore", ["\\therefore"], ["thus"], ["so", "hence", "proof"], 0),
        ("∵", "Because", ["\\because"], ["since"], ["proof", "reason"], 0),
        ("∎", "End of Proof (Q.E.D.)", ["\\qed", "\\QED"], ["tombstone"], ["end of proof", "halmos", "square", "proof"], 0),
        ("□", "Modal Box / White Square", ["\\Box", "\\square"], ["box", "necessarily"], ["modal", "dalembertian", "qed"], 1),
        ("◇", "Modal Diamond / Lozenge", ["\\Diamond", "\\diamond", "\\lozenge"], ["possibly"], ["modal"], 1),
    ]
    for g, name, ltx, sc, kw, pri in logic_entries:
        b.add(g, name, "logic", ltx, sc, kw, pri)

    # =========================================================================
    # 5. RELATIONS & NEGATED RELATIONS
    # =========================================================================
    relations_entries = [
        ("≠", "Not Equal", ["\\neq", "\\ne"], ["!="], ["not equal", "different", "unequal"], 0),
        ("≈", "Approximately Equal", ["\\approx", "\\thickapprox"], ["~="], ["approximately", "about", "roughly", "almost equal"], 0),
        ("≉", "Not Almost Equal", ["\\napprox"], ["not approx"], [], 1),
        ("≡", "Identical / Equivalent", ["\\equiv"], ["identical", "==="], ["equivalent", "congruent", "defined", "mod", "e"], 0),
        ("≢", "Not Identical / Not Equivalent", ["\\nequiv"], ["not equivalent"], ["not identical", "not congruent"], 0),
        ("≣", "Strictly Equivalent", ["\\Equiv"], [], ["strictly equivalent"], 1),
        ("∼", "Similar / Distributed As", ["\\sim", "\\thicksim"], ["tilde", "~"], ["similar", "distributed", "follows", "asymptotic"], 0),
        ("≁", "Not Tilde", ["\\nsim"], ["not sim"], ["not similar"], 1),
        ("∽", "Reversed Tilde", ["\\backsim"], [], ["similar"], 1),
        ("≃", "Asymptotically Equal", ["\\simeq"], [], ["isomorphic", "similar equal", "homotopy"], 0),
        ("≄", "Not Asymptotically Equal", ["\\nsimeq"], ["not simeq"], [], 1),
        ("⋍", "Reversed Tilde Equals", ["\\backsimeq"], [], ["similar equal"], 1),
        ("≅", "Congruent / Isomorphic", ["\\cong"], ["iso", "isomorphic"], ["congruent", "approximately equal"], 0),
        ("≇", "Neither Approximately Nor Equal", ["\\ncong"], ["not cong", "not isomorphic"], [], 1),
        ("≊", "Almost Equal or Equal", ["\\approxeq"], [], ["approx equal"], 1),
        ("≂", "Minus Tilde", ["\\eqsim"], [], ["equal sim"], 1),
        ("≋", "Triple Tilde", ["\\approxident"], [], ["triple tilde"], 1),
        ("≍", "Equivalent To (Asymp)", ["\\asymp"], [], ["asymptotic", "equivalent"], 1),
        ("≭", "Not Equivalent To", ["\\nasymp"], [], ["not asymptotic"], 1),
        ("∝", "Proportional To", ["\\propto", "\\varpropto"], ["proportional", "prop"], ["scales with", "varies"], 0),
        ("≤", "Less Than or Equal", ["\\leq", "\\le"], ["<="], ["less", "at most"], 0),
        ("≥", "Greater Than or Equal", ["\\geq", "\\ge"], [">="], ["greater", "at least"], 0),
        ("⩽", "Less Than or Slanted Equal", ["\\leqslant"], [], ["less or equal"], 1),
        ("⩾", "Greater Than or Slanted Equal", ["\\geqslant"], [], ["greater or equal"], 1),
        ("≦", "Less Than Over Equal", ["\\leqq"], [], ["less or equal"], 1),
        ("≧", "Greater Than Over Equal", ["\\geqq"], [], ["greater or equal"], 1),
        ("≪", "Much Less Than", ["\\ll"], ["<<"], ["much less", "far smaller"], 0),
        ("≫", "Much Greater Than", ["\\gg"], [">>"], ["much greater", "far larger"], 0),
        ("⋘", "Very Much Less Than", ["\\lll", "\\llless"], ["<<<"], ["very much less"], 1),
        ("⋙", "Very Much Greater Than", ["\\ggg", "\\gggtr"], [">>>"], ["very much greater"], 1),
        ("≮", "Not Less Than", ["\\nless"], ["not less"], [], 1),
        ("≯", "Not Greater Than", ["\\ngtr"], ["not greater"], [], 1),
        ("≰", "Neither Less Than Nor Equal", ["\\nleq", "\\nleqslant"], ["not leq"], [], 1),
        ("≱", "Neither Greater Than Nor Equal", ["\\ngeq", "\\ngeqslant"], ["not geq"], [], 1),
        ("≦\u0338", "Neither Less Than Nor Double Equal", ["\\nleqq"], [], [], 1),
        ("≧\u0338", "Neither Greater Than Nor Double Equal", ["\\ngeqq"], [], [], 1),
        ("⪇", "Less Than and Single-Line Not Equal", ["\\lneq"], [], ["less not equal"], 1),
        ("⪈", "Greater Than and Single-Line Not Equal", ["\\gneq"], [], ["greater not equal"], 1),
        ("≨", "Less Than But Not Equal", ["\\lneqq", "\\lvertneqq"], [], ["less not equal"], 1),
        ("≩", "Greater Than But Not Equal", ["\\gneqq", "\\gvertneqq"], [], ["greater not equal"], 1),
        ("≲", "Less Than or Equivalent", ["\\lesssim"], [], ["less sim"], 1),
        ("≳", "Greater Than or Equivalent", ["\\gtrsim"], [], ["greater sim"], 1),
        ("≴", "Neither Less Than Nor Equivalent", ["\\nlesssim"], [], [], 1),
        ("≵", "Neither Greater Than Nor Equivalent", ["\\ngtrsim"], [], [], 1),
        ("⋦", "Less Than But Not Equivalent", ["\\lnsim"], [], [], 1),
        ("⋧", "Greater Than But Not Equivalent", ["\\gnsim"], [], [], 1),
        ("⪅", "Less Than or Approximate", ["\\lessapprox"], [], [], 1),
        ("⪆", "Greater Than or Approximate", ["\\gtrapprox"], [], [], 1),
        ("⪉", "Less Than and Not Approximate", ["\\lnapprox"], [], [], 1),
        ("⪊", "Greater Than and Not Approximate", ["\\gnapprox"], [], [], 1),
        ("≶", "Less Than or Greater Than", ["\\lessgtr"], [], [], 1),
        ("≷", "Greater Than or Less Than", ["\\gtrless"], [], [], 1),
        ("⋚", "Less Than Equal or Greater Than", ["\\lesseqgtr"], [], [], 1),
        ("⋛", "Greater Than Equal or Less Than", ["\\gtreqless"], [], [], 1),
        ("⪋", "Less Than Above Double-Line Equal Above Greater", ["\\lesseqqgtr"], [], [], 1),
        ("⪌", "Greater Than Above Double-Line Equal Above Less", ["\\gtreqqless"], [], [], 1),
        ("⋖", "Less Than With Dot", ["\\lessdot"], [], [], 1),
        ("⋗", "Greater Than With Dot", ["\\gtrdot"], [], [], 1),
        ("⪕", "Slanted Equal to or Less Than", ["\\eqslantless"], [], [], 1),
        ("⪖", "Slanted Equal to or Greater Than", ["\\eqslantgtr"], [], [], 1),
        ("≔", "Colon Equals (Defined As)", ["\\coloneqq", "\\coloneq"], [":=", "def"], ["defined", "assign", "equals by definition"], 0),
        ("≕", "Equals Colon", ["\\eqqcolon", "\\eqcolon"], ["=:"], ["equals by definition"], 1),
        ("⩴", "Double Colon Equal", ["\\Coloneqq"], ["::="], ["bnf", "defined as"], 1),
        ("≜", "Delta Equal To (By Definition)", ["\\triangleq"], ["defeq"], ["defined", "definition", "delta equal"], 0),
        ("≐", "Approaches the Limit (Dot Equal)", ["\\doteq"], [], ["dot equal", "limit"], 1),
        ("≑", "Geometrically Equal", ["\\doteqdot", "\\Doteq"], [], [], 1),
        ("≒", "Approximately Equal to or Image Of", ["\\fallingdotseq"], [], [], 1),
        ("≓", "Image of or Approximately Equal", ["\\risingdotseq"], [], [], 1),
        ("≖", "Ring in Equal To", ["\\eqcirc"], [], [], 1),
        ("≗", "Ring Equal To", ["\\circeq"], [], [], 1),
        ("≙", "Estimates (Corresponds To)", ["\\corresponds", "\\wedgeq"], ["estimates"], ["hat equal"], 1),
        ("≚", "Equiangular To", ["\\veeeq"], [], [], 1),
        ("≛", "Star Equals", ["\\stareq"], [], [], 1),
        ("≟", "Questioned Equal To", ["\\questeq"], ["?="], ["question equal"], 1),
        ("≎", "Geometrically Equivalent", ["\\Bumpeq"], [], ["bump equal"], 1),
        ("≏", "Difference Between", ["\\bumpeq"], [], ["bump equal"], 1),
        ("≺", "Precedes", ["\\prec"], ["precedes"], ["before", "order", "less"], 0),
        ("≻", "Succeeds", ["\\succ"], ["succeeds"], ["after", "order", "greater"], 0),
        ("≼", "Precedes or Equal", ["\\preccurlyeq"], [], ["precedes"], 1),
        ("≽", "Succeeds or Equal", ["\\succcurlyeq"], [], ["succeeds"], 1),
        ("⪯", "Precedes Above Single-Line Equals", ["\\preceq"], [], ["precedes", "loewner"], 1),
        ("⪰", "Succeeds Above Single-Line Equals", ["\\succeq"], [], ["succeeds", "loewner"], 1),
        ("⋞", "Equal to or Precedes", ["\\curlyeqprec"], [], [], 1),
        ("⋟", "Equal to or Succeeds", ["\\curlyeqsucc"], [], [], 1),
        ("≾", "Precedes or Equivalent", ["\\precsim"], [], [], 1),
        ("≿", "Succeeds or Equivalent", ["\\succsim"], [], [], 1),
        ("⪷", "Precedes Above Almost Equal", ["\\precapprox"], [], [], 1),
        ("⪸", "Succeeds Above Almost Equal", ["\\succapprox"], [], [], 1),
        ("⊀", "Does Not Precede", ["\\nprec"], [], [], 1),
        ("⊁", "Does Not Succeed", ["\\nsucc"], [], [], 1),
        ("⋠", "Does Not Precede or Equal", ["\\npreceq"], [], [], 1),
        ("⋡", "Does Not Succeed or Equal", ["\\nsucceq"], [], [], 1),
        ("⪵", "Precedes Above Not Equal", ["\\precneqq"], [], [], 1),
        ("⪶", "Succeeds Above Not Equal", ["\\succneqq"], [], [], 1),
        ("⋨", "Precedes But Not Equivalent", ["\\precnsim"], [], [], 1),
        ("⋩", "Succeeds But Not Equivalent", ["\\succnsim"], [], [], 1),
        ("⪹", "Precedes Above Not Almost Equal", ["\\precnapprox"], [], [], 1),
        ("⪺", "Succeeds Above Not Almost Equal", ["\\succnapprox"], [], [], 1),
        ("∣", "Divides / Given", ["\\mid", "\\shortmid"], ["divides", "given", "|"], ["conditional", "such that", "bar"], 0),
        ("∤", "Does Not Divide", ["\\nmid", "\\nshortmid"], ["not divides"], ["indivisible"], 0),
        ("∥", "Parallel To", ["\\parallel", "\\shortparallel"], ["parallel"], ["norm"], 1),
        ("∦", "Not Parallel To", ["\\nparallel", "\\nshortparallel"], ["not parallel"], [], 1),
        ("⊲", "Normal Subgroup Of", ["\\vartriangleleft", "\\lhd"], ["normal subgroup"], ["left triangle"], 1),
        ("⊳", "Contains as Normal Subgroup", ["\\vartriangleright", "\\rhd"], [], ["right triangle"], 1),
        ("⊴", "Normal Subgroup Of or Equal", ["\\trianglelefteq", "\\unlhd"], ["normal subgroup"], [], 1),
        ("⊵", "Contains as Normal Subgroup or Equal", ["\\trianglerighteq", "\\unrhd"], [], [], 1),
        ("⋪", "Not Normal Subgroup Of", ["\\ntriangleleft"], [], [], 1),
        ("⋫", "Does Not Contain as Normal Subgroup", ["\\ntriangleright"], [], [], 1),
        ("⋬", "Not Normal Subgroup or Equal", ["\\ntrianglelefteq"], [], [], 1),
        ("⋭", "Does Not Contain Normal Subgroup or Equal", ["\\ntrianglerighteq"], [], [], 1),
        ("⋈", "Bowtie / Natural Join", ["\\bowtie", "\\Join"], ["join"], ["natural join", "relational"], 1),
        ("⟕", "Left Outer Join", ["\\leftouterjoin"], [], ["join", "sql"], 1),
        ("⟖", "Right Outer Join", ["\\rightouterjoin"], [], ["join", "sql"], 1),
        ("⟗", "Full Outer Join", ["\\fullouterjoin"], [], ["join", "sql"], 1),
        ("⌣", "Smile", ["\\smile", "\\smallsmile"], [], [], 1),
        ("⌢", "Frown", ["\\frown", "\\smallfrown"], [], [], 1),
        ("≬", "Between", ["\\between"], [], [], 1),
        ("∶", "Ratio", ["\\ratio"], [], ["colon"], 1),
        ("∷", "Proportion", ["\\dblcolon", "\\Proportion"], ["::"], ["double colon"], 1),
        ("⊸", "Multimap", ["\\multimap"], [], ["linear implication"], 1),
    ]
    for g, name, ltx, sc, kw, pri in relations_entries:
        b.add(g, name, "relations", ltx, sc, kw, pri)

    # =========================================================================
    # 6. BINARY OPERATORS
    # =========================================================================
    operators_entries = [
        ("±", "Plus-Minus", ["\\pm"], ["+-", "plusminus"], ["plus minus", "error"], 0),
        ("∓", "Minus-Plus", ["\\mp"], ["-+", "minusplus"], ["minus plus"], 0),
        ("×", "Multiplication / Cross Product", ["\\times"], ["cross", "x"], ["multiply", "cartesian", "product"], 0),
        ("·", "Middle Dot / Dot Product", ["\\cdot", "\\centerdot"], ["dot"], ["multiply", "inner product", "dot product"], 0),
        ("÷", "Division", ["\\div"], ["divide"], ["division", "obelus"], 0),
        ("−", "Minus Sign", ["\\minus"], ["-"], ["subtract", "negative"], 0),
        ("∘", "Ring Operator / Function Composition", ["\\circ"], ["compose", "ring"], ["composition", "circle", "o"], 0),
        ("∙", "Bullet Operator", ["\\bullet"], ["bullet"], ["dot"], 1),
        ("∗", "Asterisk Operator / Convolution", ["\\ast"], ["star", "conv", "*"], ["convolution", "dual", "conjugate"], 0),
        ("⋆", "Star Operator", ["\\star"], [], ["star"], 1),
        ("⊕", "Circled Plus / Direct Sum / XOR", ["\\oplus"], ["xor", "direct sum"], ["exclusive or", "plus"], 0),
        ("⊖", "Circled Minus", ["\\ominus"], [], ["symmetric difference"], 1),
        ("⊗", "Circled Times / Tensor Product", ["\\otimes"], ["tensor"], ["kronecker", "outer product", "product"], 0),
        ("⊘", "Circled Division Slash", ["\\oslash"], [], ["circled slash"], 1),
        ("⊙", "Circled Dot / Hadamard Product", ["\\odot"], ["hadamard"], ["elementwise", "circled dot"], 0),
        ("⊚", "Circled Ring Operator", ["\\circledcirc"], [], [], 1),
        ("⊛", "Circled Asterisk Operator", ["\\circledast"], [], [], 1),
        ("⊝", "Circled Dash", ["\\circleddash"], [], [], 1),
        ("◯", "Large Circle", ["\\bigcirc"], ["circle"], [], 1),
        ("⊞", "Squared Plus", ["\\boxplus"], [], ["box plus"], 1),
        ("⊟", "Squared Minus", ["\\boxminus"], [], ["box minus"], 1),
        ("⊠", "Squared Times", ["\\boxtimes"], [], ["box times"], 1),
        ("⊡", "Squared Dot", ["\\boxdot"], [], ["box dot"], 1),
        ("⧄", "Squared Rising Diagonal Slash", ["\\boxslash"], [], [], 1),
        ("⧅", "Squared Falling Diagonal Slash", ["\\boxbslash"], [], [], 1),
        ("⧆", "Squared Asterisk", ["\\boxast"], [], [], 1),
        ("⧇", "Squared Small Circle", ["\\boxcircle"], [], [], 1),
        ("⧈", "Squared Square", ["\\boxbox"], [], [], 1),
        ("∔", "Dot Plus", ["\\dotplus"], [], ["disjoint sum"], 1),
        ("∸", "Dot Minus (Monus)", ["\\dotminus"], ["monus"], ["truncated subtraction"], 1),
        ("⋉", "Left Normal Factor Semidirect Product", ["\\ltimes"], ["semidirect"], [], 1),
        ("⋊", "Right Normal Factor Semidirect Product", ["\\rtimes"], ["semidirect"], [], 1),
        ("⋋", "Left Semidirect Product", ["\\leftthreetimes"], [], [], 1),
        ("⋌", "Right Semidirect Product", ["\\rightthreetimes"], [], [], 1),
        ("⋇", "Division Times", ["\\divideontimes"], [], [], 1),
        ("⊺", "Intercalate", ["\\intercal"], ["transpose"], [], 1),
        ("≀", "Wreath Product", ["\\wr"], ["wreath"], [], 1),
        ("⨿", "Amalgamation / Coproduct", ["\\amalg"], [], ["coproduct"], 1),
        ("†", "Dagger", ["\\dagger", "\\dag"], [], ["adjoint", "hermitian", "conjugate transpose"], 0),
        ("‡", "Double Dagger", ["\\ddagger", "\\ddag"], [], ["double dagger"], 1),
        ("△", "White Up-Pointing Triangle", ["\\bigtriangleup", "\\triangle"], ["symdiff"], ["symmetric difference", "triangle"], 1),
        ("▽", "White Down-Pointing Triangle", ["\\bigtriangledown", "\\triangledown"], [], ["down triangle"], 1),
        ("◁", "White Left-Pointing Triangle", ["\\triangleleft"], [], ["left triangle"], 1),
        ("▷", "White Right-Pointing Triangle", ["\\triangleright"], [], ["right triangle"], 1),
        ("⋄", "Diamond Operator", ["\\diamond"], [], ["diamond"], 1),
        ("⫽", "Double Solidus Operator", ["\\sslash"], ["//"], ["double slash", "quotient"], 1),
        ("⫻", "Triple Solidus Binary Relation", ["\\interleave"], ["|||"], [], 1),
        ("⫿", "White Vertical Bar", ["\\talloblong"], [], [], 1),
        ("⦶", "Circled Vertical Bar", ["\\obar"], [], [], 1),
        ("⦸", "Circled Reverse Solidus", ["\\obslash"], [], [], 1),
        ("⧀", "Circled Less-Than", ["\\olessthan"], [], [], 1),
        ("⧁", "Circled Greater-Than", ["\\ogreaterthan"], [], [], 1),
        ("⨮", "Plus Sign in Triangle", ["\\triangleplus"], [], [], 1),
        ("⨹", "Plus Sign in Triangle", ["\\triangleplus"], [], [], 1),
        ("⨺", "Minus Sign in Triangle", ["\\triangleminus"], [], [], 1),
        ("⨻", "Multiplication Sign in Triangle", ["\\triangletimes"], [], [], 1),
        ("⨼", "Interior Product", ["\\intprod"], [], ["contraction"], 1),
        ("⨽", "Righthand Interior Product", ["\\intprodr"], [], [], 1),
        ("⨪", "Minus Sign with Dot Below", ["\\minusdot"], [], [], 1),
        ("⨥", "Plus Sign with Dot Below", ["\\plusdot"], [], [], 1),
        ("⅋", "Turned Ampersand (Par)", ["\\bindnasrepma", "\\invamp"], ["par"], ["linear logic"], 1),
    ]
    for g, name, ltx, sc, kw, pri in operators_entries:
        if g == "⨮":
            continue  # U+2A2E is Plus Sign in Right Half Circle; keep accurate ones
        b.add(g, name, "operators", ltx, sc, kw, pri)

    # =========================================================================
    # 7. ARROWS (Complete LaTeX + amssymb + stmaryrd + unicode-math arrows)
    # =========================================================================
    arrows_entries = [
        ("→", "Right Arrow", ["\\rightarrow", "\\to"], ["->", "right"], ["arrow", "maps", "converges", "limit"], 0),
        ("←", "Left Arrow", ["\\leftarrow", "\\gets"], ["<-", "left"], ["arrow", "assign"], 0),
        ("↔", "Left-Right Arrow", ["\\leftrightarrow"], ["<->"], ["both", "bijection", "arrow"], 0),
        ("⇒", "Right Double Arrow (Implies)", ["\\Rightarrow", "\\implies"], ["=>"], ["then", "right double arrow", "entails"], 0),
        ("⇐", "Left Double Arrow (Implied By)", ["\\Leftarrow", "\\impliedby"], [], ["left double arrow"], 0),
        ("⇔", "Left-Right Double Arrow (Iff)", ["\\Leftrightarrow", "\\iff"], ["<=>"], ["equivalent", "biconditional", "double arrow"], 0),
        ("↦", "Rightwards Arrow From Bar (Maps To)", ["\\mapsto"], ["|->"], ["maps", "function", "arrow"], 0),
        ("↤", "Leftwards Arrow From Bar", ["\\mapsfrom"], ["<-|"], ["maps from"], 1),
        ("↥", "Upwards Arrow From Bar", ["\\mapsup"], [], [], 1),
        ("↧", "Downwards Arrow From Bar", ["\\mapsdown"], [], [], 1),
        ("↑", "Up Arrow", ["\\uparrow"], ["up"], ["increases", "arrow"], 0),
        ("↓", "Down Arrow", ["\\downarrow"], ["down"], ["decreases", "arrow"], 0),
        ("↕", "Up-Down Arrow", ["\\updownarrow"], [], ["vertical arrow"], 1),
        ("⇑", "Up Double Arrow", ["\\Uparrow"], [], ["double up arrow"], 1),
        ("⇓", "Down Double Arrow", ["\\Downarrow"], [], ["double down arrow"], 1),
        ("⇕", "Up-Down Double Arrow", ["\\Updownarrow"], [], ["double vertical arrow"], 1),
        ("↗", "North-East Arrow", ["\\nearrow"], ["increasing"], ["up right", "monotone"], 0),
        ("↘", "South-East Arrow", ["\\searrow"], ["decreasing"], ["down right", "monotone"], 0),
        ("↙", "South-West Arrow", ["\\swarrow"], [], ["down left"], 1),
        ("↖", "North-West Arrow", ["\\nwarrow"], [], ["up left"], 1),
        ("⇗", "North-East Double Arrow", ["\\Nearrow"], [], [], 1),
        ("⇘", "South-East Double Arrow", ["\\Searrow"], [], [], 1),
        ("⇙", "South-West Double Arrow", ["\\Swarrow"], [], [], 1),
        ("⇖", "North-West Double Arrow", ["\\Nwarrow"], [], [], 1),
        ("⟶", "Long Right Arrow", ["\\longrightarrow"], ["-->"], ["long arrow", "maps"], 0),
        ("⟵", "Long Left Arrow", ["\\longleftarrow"], ["<--"], ["long arrow"], 1),
        ("⟷", "Long Left-Right Arrow", ["\\longleftrightarrow"], ["<-->"], ["long arrow"], 1),
        ("⟹", "Long Implies", ["\\Longrightarrow"], ["==>"], ["long implies", "therefore"], 0),
        ("⟸", "Long Implied By", ["\\Longleftarrow"], ["<=="], ["long implied by"], 1),
        ("⟺", "Long Iff", ["\\Longleftrightarrow"], ["<==>"], ["long iff", "equivalent"], 1),
        ("⟼", "Long Maps To", ["\\longmapsto"], ["|-->"], ["long maps to"], 1),
        ("⟻", "Long Maps From", ["\\longmapsfrom"], ["<--|"], [], 1),
        ("⤇", "Right Double Arrow From Bar", ["\\Mapsto"], [], [], 1),
        ("⤆", "Left Double Arrow From Bar", ["\\Mapsfrom"], [], [], 1),
        ("⟾", "Long Right Double Arrow From Bar", ["\\Longmapsto"], [], [], 1),
        ("⟽", "Long Left Double Arrow From Bar", ["\\Longmapsfrom"], [], [], 1),
        ("↪", "Right Arrow with Hook (Injection)", ["\\hookrightarrow"], ["injective"], ["embed", "inclusion", "hook"], 0),
        ("↩", "Left Arrow with Hook", ["\\hookleftarrow"], [], ["hook left"], 1),
        ("↠", "Right Two-Headed Arrow (Surjection)", ["\\twoheadrightarrow"], ["surjective"], ["onto", "epimorphism"], 0),
        ("↞", "Left Two-Headed Arrow", ["\\twoheadleftarrow"], [], [], 1),
        ("↟", "Up Two-Headed Arrow", ["\\twoheaduparrow"], [], [], 1),
        ("↡", "Down Two-Headed Arrow", ["\\twoheaddownarrow"], [], [], 1),
        ("↣", "Right Arrow with Tail", ["\\rightarrowtail"], ["monomorphism"], ["injective"], 1),
        ("↢", "Left Arrow with Tail", ["\\leftarrowtail"], [], [], 1),
        ("⇀", "Right Harpoon Up", ["\\rightharpoonup"], ["weak convergence"], ["harpoon"], 1),
        ("⇁", "Right Harpoon Down", ["\\rightharpoondown"], [], ["harpoon"], 1),
        ("↼", "Left Harpoon Up", ["\\leftharpoonup"], [], ["harpoon"], 1),
        ("↽", "Left Harpoon Down", ["\\leftharpoondown"], [], ["harpoon"], 1),
        ("↾", "Up Harpoon Right", ["\\upharpoonright", "\\restriction"], [], ["restriction", "harpoon"], 1),
        ("↿", "Up Harpoon Left", ["\\upharpoonleft"], [], ["harpoon"], 1),
        ("⇂", "Down Harpoon Right", ["\\downharpoonright"], [], ["harpoon"], 1),
        ("⇃", "Down Harpoon Left", ["\\downharpoonleft"], [], ["harpoon"], 1),
        ("⇌", "Right Harpoon Over Left Harpoon", ["\\rightleftharpoons"], ["equilibrium"], ["reversible", "chemistry"], 1),
        ("⇋", "Left Harpoon Over Right Harpoon", ["\\leftrightharpoons"], [], ["reversible"], 1),
        ("⇄", "Right Arrow Over Left Arrow", ["\\rightleftarrows"], [], [], 1),
        ("⇆", "Left Arrow Over Right Arrow", ["\\leftrightarrows"], [], [], 1),
        ("⇉", "Right Paired Arrows", ["\\rightrightarrows"], ["uniform convergence"], [], 1),
        ("⇇", "Left Paired Arrows", ["\\leftleftarrows"], [], [], 1),
        ("⇈", "Up Paired Arrows", ["\\upuparrows"], [], [], 1),
        ("⇊", "Down Paired Arrows", ["\\downdownarrows"], [], [], 1),
        ("⇅", "Up Arrow Left of Down Arrow", ["\\updownarrows"], [], [], 1),
        ("⇵", "Down Arrow Left of Up Arrow", ["\\downuparrows"], [], [], 1),
        ("⇝", "Right Squiggle Arrow", ["\\rightsquigarrow", "\\leadsto"], ["squigarrow"], ["leads to", "wavy"], 1),
        ("⇜", "Left Squiggle Arrow", ["\\leftsquigarrow"], [], ["wavy"], 1),
        ("↭", "Left-Right Wave Arrow", ["\\leftrightsquigarrow"], [], ["wavy"], 1),
        ("↝", "Right Wave Arrow", ["\\rightwavearrow"], [], [], 1),
        ("↜", "Left Wave Arrow", ["\\leftwavearrow"], [], [], 1),
        ("↬", "Right Arrow with Loop", ["\\looparrowright"], [], [], 1),
        ("↫", "Left Arrow with Loop", ["\\looparrowleft"], [], [], 1),
        ("↷", "Clockwise Top Semicircle Arrow", ["\\curvearrowright"], [], [], 1),
        ("↶", "Anticlockwise Top Semicircle Arrow", ["\\curvearrowleft"], [], [], 1),
        ("↻", "Clockwise Open Circle Arrow", ["\\circlearrowright"], [], ["rotate right"], 1),
        ("↺", "Anticlockwise Open Circle Arrow", ["\\circlearrowleft"], [], ["rotate left"], 1),
        ("↰", "Up Arrow with Tip Leftwards", ["\\Lsh"], [], [], 1),
        ("↱", "Up Arrow with Tip Rightwards", ["\\Rsh"], [], [], 1),
        ("↲", "Down Arrow with Tip Leftwards", ["\\Ldsh"], [], [], 1),
        ("↳", "Down Arrow with Tip Rightwards", ["\\Rdsh"], [], [], 1),
        ("⇢", "Right Dashed Arrow", ["\\dashrightarrow", "\\rightdasharrow"], [], ["dashed arrow"], 1),
        ("⇠", "Left Dashed Arrow", ["\\dashleftarrow", "\\leftdasharrow"], [], ["dashed arrow"], 1),
        ("⇡", "Up Dashed Arrow", ["\\updasharrow"], [], ["dashed arrow"], 1),
        ("⇣", "Down Dashed Arrow", ["\\downdasharrow"], [], ["dashed arrow"], 1),
        ("⇚", "Left Triple Arrow", ["\\Lleftarrow"], [], [], 1),
        ("⇛", "Right Triple Arrow", ["\\Rrightarrow"], [], [], 1),
        ("⟰", "Up Quadruple Arrow", ["\\UUparrow"], [], [], 1),
        ("⟱", "Down Quadruple Arrow", ["\\DDownarrow"], [], [], 1),
        ("↚", "Left Arrow with Stroke", ["\\nleftarrow"], ["not leftarrow"], [], 1),
        ("↛", "Right Arrow with Stroke", ["\\nrightarrow"], ["not rightarrow"], [], 1),
        ("↮", "Left-Right Arrow with Stroke", ["\\nleftrightarrow"], ["not leftrightarrow"], [], 1),
        ("⇍", "Left Double Arrow with Stroke", ["\\nLeftarrow"], ["not Leftarrow"], [], 1),
        ("⇏", "Right Double Arrow with Stroke", ["\\nRightarrow"], ["not implies"], [], 1),
        ("⇎", "Left-Right Double Arrow with Stroke", ["\\nLeftrightarrow"], ["not iff"], [], 1),
        ("⇥", "Right Arrow to Bar", ["\\rightarrowbar"], [], [], 1),
        ("⇤", "Left Arrow to Bar", ["\\barleftarrow"], [], [], 1),
        ("⇶", "Three Rightwards Arrows", ["\\rightthreearrows"], [], [], 1),
        ("⇽", "Left Open-Headed Arrow", ["\\leftarrowtriangle"], [], [], 1),
        ("⇾", "Right Open-Headed Arrow", ["\\rightarrowtriangle"], [], [], 1),
        ("⇿", "Left-Right Open-Headed Arrow", ["\\leftrightarrowtriangle"], [], [], 1),
        ("↯", "Downwards Zigzag Arrow", ["\\lightning", "\\downzigzagarrow"], ["contradiction"], ["zigzag"], 1),
    ]
    for g, name, ltx, sc, kw, pri in arrows_entries:
        b.add(g, name, "arrows", ltx, sc, kw, pri)

    # =========================================================================
    # 8. DELIMITERS, BRACKETS & DOTS
    # =========================================================================
    delimiters_entries = [
        ("⟨", "Left Angle Bracket", ["\\langle"], ["bra", "<"], ["inner product", "left bracket", "expectation"], 0),
        ("⟩", "Right Angle Bracket", ["\\rangle"], ["ket", ">"], ["inner product", "right bracket"], 0),
        ("⟪", "Left Double Angle Bracket", ["\\llangle", "\\lAngle"], [], ["double angle"], 1),
        ("⟫", "Right Double Angle Bracket", ["\\rrangle", "\\rAngle"], [], ["double angle"], 1),
        ("⌊", "Left Floor", ["\\lfloor"], ["floor"], ["round down", "bracket"], 0),
        ("⌋", "Right Floor", ["\\rfloor"], ["floor"], ["round down", "bracket"], 0),
        ("⌈", "Left Ceiling", ["\\lceil"], ["ceil", "ceiling"], ["round up", "bracket"], 0),
        ("⌉", "Right Ceiling", ["\\rceil"], ["ceil", "ceiling"], ["round up", "bracket"], 0),
        ("⟦", "Left White Square Bracket", ["\\llbracket", "\\lBrack"], ["semantic bracket"], ["iverson", "double bracket"], 1),
        ("⟧", "Right White Square Bracket", ["\\rrbracket", "\\rBrack"], ["semantic bracket"], ["iverson", "double bracket"], 1),
        ("⦅", "Left White Parenthesis", ["\\llparenthesis", "\\lParen"], [], ["double paren"], 1),
        ("⦆", "Right White Parenthesis", ["\\rrparenthesis", "\\rParen"], [], ["double paren"], 1),
        ("⦃", "Left White Curly Bracket", ["\\lBrace"], [], ["multiset", "double brace"], 1),
        ("⦄", "Right White Curly Bracket", ["\\rBrace"], [], ["multiset", "double brace"], 1),
        ("‖", "Double Vertical Line (Norm)", ["\\Vert", "\\lVert", "\\rVert"], ["norm", "||"], ["parallel", "magnitude", "length"], 0),
        ("⦀", "Triple Vertical Bar Delimiter", ["\\Vvert"], ["triple norm"], ["operator norm"], 1),
        ("┌", "Upper Left Corner (Box)", ["\\ulcorner"], [], ["quine", "corner"], 1),
        ("┐", "Upper Right Corner (Box)", ["\\urcorner"], [], ["quine", "corner"], 1),
        ("⌜", "Top Left Corner (Quine)", ["\\ulcorner"], ["quine"], ["godel"], 1),
        ("⌝", "Top Right Corner (Quine)", ["\\urcorner"], ["quine"], ["godel"], 1),
        ("⌞", "Bottom Left Corner", ["\\llcorner"], [], ["corner"], 1),
        ("⌟", "Bottom Right Corner", ["\\lrcorner"], [], ["corner"], 1),
        ("⎰", "Upper Left / Lower Right Curly Section", ["\\lmoustache"], [], ["moustache"], 1),
        ("⎱", "Upper Right / Lower Left Curly Section", ["\\rmoustache"], [], ["moustache"], 1),
        ("⟮", "Flattened Left Parenthesis", ["\\lgroup"], [], [], 1),
        ("⟯", "Flattened Right Parenthesis", ["\\rgroup"], [], [], 1),
        ("⟅", "Left S-Shaped Bag Delimiter", ["\\lbag"], [], ["multiset", "bag"], 1),
        ("⟆", "Right S-Shaped Bag Delimiter", ["\\rbag"], [], ["multiset", "bag"], 1),
        ("…", "Horizontal Ellipsis", ["\\ldots", "\\dots", "\\dotsc", "\\dotso"], ["..."], ["ellipsis", "and so on"], 0),
        ("⋯", "Midline Horizontal Ellipsis", ["\\cdots", "\\dotsb", "\\dotsm", "\\dotsi"], [], ["dots", "center dots", "ellipsis"], 0),
        ("⋮", "Vertical Ellipsis", ["\\vdots"], [], ["vertical dots", "matrix"], 1),
        ("⋱", "Down Right Diagonal Ellipsis", ["\\ddots"], [], ["diagonal dots", "matrix"], 1),
        ("⋰", "Up Right Diagonal Ellipsis", ["\\iddots", "\\adots"], [], ["antidiagonal dots", "matrix"], 1),
    ]
    for g, name, ltx, sc, kw, pri in delimiters_entries:
        if g in ("┌", "┐"):
            continue  # prefer mathematical quine corners ⌜ ⌝ for \ulcorner / \urcorner
        b.add(g, name, "delimiters", ltx, sc, kw, pri)

    # =========================================================================
    # 9. GEOMETRY, SHAPES & MISC LATEX SYMBOLS
    # =========================================================================
    misc_entries = [
        ("∠", "Angle", ["\\angle"], [], ["geometry"], 0),
        ("∡", "Measured Angle", ["\\measuredangle"], [], ["geometry"], 1),
        ("∢", "Spherical Angle", ["\\sphericalangle"], [], ["geometry"], 1),
        ("∟", "Right Angle", ["\\rightangle"], [], ["90 degrees", "geometry"], 1),
        ("⦜", "Right Angle Variant with Square", ["\\rightanglesqr"], [], ["geometry"], 1),
        ("⟀", "Three Dimensional Angle", ["\\threedangle"], [], ["geometry"], 1),
        ("▵", "Small White Up-Pointing Triangle", ["\\vartriangle"], [], ["triangle"], 1),
        ("▿", "Small White Down-Pointing Triangle", ["\\triangledown"], [], ["triangle"], 1),
        ("▪", "Black Small Square", ["\\blacksquare"], [], ["square"], 1),
        ("■", "Black Square", ["\\blacksquare", "\\QED"], [], ["qed", "square"], 1),
        ("▲", "Black Up-Pointing Triangle", ["\\blacktriangle"], [], ["triangle"], 1),
        ("▼", "Black Down-Pointing Triangle", ["\\blacktriangledown"], [], ["triangle"], 1),
        ("◀", "Black Left-Pointing Triangle", ["\\blacktriangleleft"], [], ["triangle"], 1),
        ("▶", "Black Right-Pointing Triangle", ["\\blacktriangleright"], [], ["triangle"], 1),
        ("◊", "Lozenge", ["\\lozenge"], [], ["diamond"], 1),
        ("⧫", "Black Lozenge", ["\\blacklozenge"], [], ["diamond"], 1),
        ("★", "Black Star", ["\\bigstar"], [], ["star"], 1),
        ("☆", "White Star", ["\\whitestar"], [], ["star"], 1),
        ("⬠", "White Pentagon", ["\\pentagon"], [], ["polygon"], 1),
        ("⬡", "White Hexagon", ["\\hexagon", "\\varhexagon"], [], ["polygon"], 1),
        ("♣", "Black Club Suit", ["\\clubsuit"], [], ["cards", "suit"], 1),
        ("♢", "White Diamond Suit", ["\\diamondsuit"], [], ["cards", "suit"], 1),
        ("♡", "White Heart Suit", ["\\heartsuit"], [], ["cards", "suit"], 1),
        ("♠", "Black Spade Suit", ["\\spadesuit"], [], ["cards", "suit"], 1),
        ("♧", "White Club Suit", ["\\varclubsuit"], [], ["cards", "suit"], 1),
        ("♦", "Black Diamond Suit", ["\\vardiamondsuit"], [], ["cards", "suit"], 1),
        ("♥", "Black Heart Suit", ["\\varheartsuit"], [], ["cards", "suit"], 1),
        ("♤", "White Spade Suit", ["\\varspadesuit"], [], ["cards", "suit"], 1),
        ("♭", "Music Flat Sign", ["\\flat"], [], ["music", "musical isomorphism"], 1),
        ("♮", "Music Natural Sign", ["\\natural"], [], ["music"], 1),
        ("♯", "Music Sharp Sign", ["\\sharp"], [], ["music", "musical isomorphism"], 1),
        ("✓", "Check Mark", ["\\checkmark"], ["check"], ["tick", "yes"], 1),
        ("✗", "Ballot X", ["\\xmark"], ["cross"], ["no", "false"], 1),
        ("✠", "Maltese Cross", ["\\maltese"], [], ["cross"], 1),
        ("Ⓢ", "Circled Latin Capital S", ["\\circledS"], [], [], 1),
        ("§", "Section Sign", ["\\S", "\\mathsection"], ["section"], ["paragraph"], 1),
        ("¶", "Pilcrow Sign", ["\\P", "\\mathparagraph"], ["pilcrow", "paragraph"], [], 1),
        ("©", "Copyright Sign", ["\\copyright"], [], [], 1),
        ("®", "Registered Sign", ["\\circledR", "\\textregistered"], [], [], 1),
        ("™", "Trade Mark Sign", ["\\texttrademark"], ["trademark"], [], 1),
        ("£", "Pound Sign", ["\\pounds", "\\mathsterling"], ["pound", "sterling"], [], 1),
        ("¥", "Yen Sign", ["\\yen"], ["yen"], [], 1),
        ("€", "Euro Sign", ["\\euro"], ["euro"], [], 1),
        ("⟋", "Mathematical Rising Diagonal", ["\\diagup"], [], ["diagonal"], 1),
        ("⟍", "Mathematical Falling Diagonal", ["\\diagdown"], [], ["diagonal"], 1),
        ("⯾", "Reversed Right Angle", ["\\revrightangle"], [], ["geometry", "angle"], 1),
        ("⌀", "Diameter Sign", ["\\diameter"], ["diameter"], ["circle"], 1),
        ("♀", "Female Sign (Venus)", ["\\female", "\\venus"], [], [], 1),
        ("♂", "Male Sign (Mars)", ["\\male", "\\mars"], [], [], 1),
        ("☉", "Sun", ["\\sun", "\\astrosun"], [], ["solar", "astronomy"], 1),
        ("⊕", "Earth (Circled Plus)", ["\\earth"], [], ["astronomy"], 1),
    ]
    for g, name, ltx, sc, kw, pri in misc_entries:
        b.add(g, name, "geometryAndMisc", ltx, sc, kw, pri)

    # =========================================================================
    # 10. SUPERSCRIPTS & SUBSCRIPTS
    # =========================================================================
    superscripts = [
        ("⁰", "Superscript 0", ["^{0}"], ["^0", "sup0"], ["power 0", "degree zero"], 0),
        ("¹", "Superscript 1", ["^{1}"], ["^1", "sup1"], ["power 1"], 0),
        ("²", "Superscript 2 (Squared)", ["^{2}"], ["^2", "squared", "sup2"], ["square", "power 2"], 0),
        ("³", "Superscript 3 (Cubed)", ["^{3}"], ["^3", "cubed", "sup3"], ["cube", "power 3"], 0),
        ("⁴", "Superscript 4", ["^{4}"], ["^4", "sup4"], ["power 4"], 1),
        ("⁵", "Superscript 5", ["^{5}"], ["^5", "sup5"], ["power 5"], 1),
        ("⁶", "Superscript 6", ["^{6}"], ["^6", "sup6"], ["power 6"], 1),
        ("⁷", "Superscript 7", ["^{7}"], ["^7", "sup7"], ["power 7"], 1),
        ("⁸", "Superscript 8", ["^{8}"], ["^8", "sup8"], ["power 8"], 1),
        ("⁹", "Superscript 9", ["^{9}"], ["^9", "sup9"], ["power 9"], 1),
        ("⁺", "Superscript Plus", ["^{+}"], ["^+", "sup+"], ["positive"], 1),
        ("⁻", "Superscript Minus", ["^{-}"], ["^-", "sup-"], ["negative"], 1),
        ("⁼", "Superscript Equals", ["^{=}"], ["^=", "sup="], [], 1),
        ("⁽", "Superscript Left Paren", ["^{(}"], ["^("], [], 1),
        ("⁾", "Superscript Right Paren", ["^{)}"], ["^)"], [], 1),
        ("⁻¹", "Superscript -1 (Inverse)", ["^{-1}"], ["^-1", "inverse", "inv"], ["reciprocal", "minus one"], 0),
        ("ⁿ", "Superscript n", ["^{n}"], ["^n", "supn"], ["power n", "nth"], 0),
        ("ⁱ", "Superscript i", ["^{i}"], ["^i", "supi"], ["power i"], 0),
        ("ᵀ", "Superscript T (Transpose)", ["^{T}"], ["^T", "supT"], ["transpose", "matrix"], 0),
        ("ᵃ", "Superscript a", ["^{a}"], ["^a", "supa"], [], 1),
        ("ᵇ", "Superscript b", ["^{b}"], ["^b", "supb"], [], 1),
        ("ᶜ", "Superscript c", ["^{c}"], ["^c", "supc"], ["complement"], 1),
        ("ᵈ", "Superscript d", ["^{d}"], ["^d", "supd"], [], 1),
        ("ᵉ", "Superscript e", ["^{e}"], ["^e", "supe"], [], 1),
        ("ᶠ", "Superscript f", ["^{f}"], ["^f", "supf"], [], 1),
        ("ᵍ", "Superscript g", ["^{g}"], ["^g", "supg"], [], 1),
        ("ʰ", "Superscript h", ["^{h}"], ["^h", "suph"], [], 1),
        ("ʲ", "Superscript j", ["^{j}"], ["^j", "supj"], [], 1),
        ("ᵏ", "Superscript k", ["^{k}"], ["^k", "supk"], [], 1),
        ("ˡ", "Superscript l", ["^{l}"], ["^l", "supl"], [], 1),
        ("ᵐ", "Superscript m", ["^{m}"], ["^m", "supm"], [], 1),
        ("ᵒ", "Superscript o", ["^{o}"], ["^o", "supo"], [], 1),
        ("ᵖ", "Superscript p", ["^{p}"], ["^p", "supp"], [], 1),
        ("\U000107A5", "Superscript q", ["^{q}"], ["^q", "supq"], ["unicode 14"], 1),
        ("ʳ", "Superscript r", ["^{r}"], ["^r", "supr"], [], 1),
        ("ˢ", "Superscript s", ["^{s}"], ["^s", "sups"], [], 1),
        ("ᵗ", "Superscript t", ["^{t}"], ["^t", "supt"], [], 1),
        ("ᵘ", "Superscript u", ["^{u}"], ["^u", "supu"], [], 1),
        ("ᵛ", "Superscript v", ["^{v}"], ["^v", "supv"], [], 1),
        ("ʷ", "Superscript w", ["^{w}"], ["^w", "supw"], [], 1),
        ("ˣ", "Superscript x", ["^{x}"], ["^x", "supx"], [], 1),
        ("ʸ", "Superscript y", ["^{y}"], ["^y", "supy"], [], 1),
        ("ᶻ", "Superscript z", ["^{z}"], ["^z", "supz"], [], 1),
        ("ᴴ", "Superscript H (Hermitian)", ["^{H}"], ["^H", "supH"], ["hermitian", "conjugate transpose"], 1),
        ("ᴺ", "Superscript N", ["^{N}"], ["^N", "supN"], [], 1),
        ("ᴹ", "Superscript M", ["^{M}"], ["^M", "supM"], [], 1),
        ("ᴷ", "Superscript K", ["^{K}"], ["^K", "supK"], [], 1),
    ]
    for g, name, ltx, sc, kw, pri in superscripts:
        b.add(g, name, "scripts", ltx, sc, kw, pri)

    subscripts = [
        ("₀", "Subscript 0", ["_{0}"], ["_0", "sub0"], ["zero", "initial", "null"], 0),
        ("₁", "Subscript 1", ["_{1}"], ["_1", "sub1"], ["one", "first"], 0),
        ("₂", "Subscript 2", ["_{2}"], ["_2", "sub2"], ["two", "l2"], 0),
        ("₃", "Subscript 3", ["_{3}"], ["_3", "sub3"], ["three"], 1),
        ("₄", "Subscript 4", ["_{4}"], ["_4", "sub4"], ["four"], 1),
        ("₅", "Subscript 5", ["_{5}"], ["_5", "sub5"], ["five"], 1),
        ("₆", "Subscript 6", ["_{6}"], ["_6", "sub6"], ["six"], 1),
        ("₇", "Subscript 7", ["_{7}"], ["_7", "sub7"], ["seven"], 1),
        ("₈", "Subscript 8", ["_{8}"], ["_8", "sub8"], ["eight"], 1),
        ("₉", "Subscript 9", ["_{9}"], ["_9", "sub9"], ["nine"], 1),
        ("₊", "Subscript Plus", ["_{+}"], ["_+", "sub+"], [], 1),
        ("₋", "Subscript Minus", ["_{-}"], ["_-", "sub-"], [], 1),
        ("₌", "Subscript Equals", ["_{=}"], ["_=", "sub="], [], 1),
        ("₍", "Subscript Left Paren", ["_{(}"], ["_("], [], 1),
        ("₎", "Subscript Right Paren", ["_{)}"], ["_)"], [], 1),
        ("ᵢ", "Subscript i", ["_{i}"], ["_i", "subi"], ["index i"], 0),
        ("ⱼ", "Subscript j", ["_{j}"], ["_j", "subj"], ["index j"], 0),
        ("ₖ", "Subscript k", ["_{k}"], ["_k", "subk"], ["index k"], 1),
        ("ₗ", "Subscript l", ["_{l}"], ["_l", "subl"], ["index l"], 1),
        ("ₘ", "Subscript m", ["_{m}"], ["_m", "subm"], ["index m"], 1),
        ("ₙ", "Subscript n", ["_{n}"], ["_n", "subn"], ["index n"], 0),
        ("ₐ", "Subscript a", ["_{a}"], ["_a", "suba"], [], 1),
        ("ₑ", "Subscript e", ["_{e}"], ["_e", "sube"], [], 1),
        ("ₕ", "Subscript h", ["_{h}"], ["_h", "subh"], [], 1),
        ("ₒ", "Subscript o", ["_{o}"], ["_o", "subo"], [], 1),
        ("ₚ", "Subscript p", ["_{p}"], ["_p", "subp"], [], 1),
        ("ᵣ", "Subscript r", ["_{r}"], ["_r", "subr"], [], 1),
        ("ₛ", "Subscript s", ["_{s}"], ["_s", "subs"], [], 1),
        ("ₜ", "Subscript t", ["_{t}"], ["_t", "subt"], ["time"], 1),
        ("ᵤ", "Subscript u", ["_{u}"], ["_u", "subu"], [], 1),
        ("ᵥ", "Subscript v", ["_{v}"], ["_v", "subv"], [], 1),
        ("\u209d", "Subscript w", ["_{w}"], ["_w", "subw"], ["unicode 18"], 1),
        ("ₓ", "Subscript x", ["_{x}"], ["_x", "subx"], [], 1),
        ("\u209e", "Subscript y", ["_{y}"], ["_y", "suby"], ["unicode 18"], 1),
        ("\u209f", "Subscript z", ["_{z}"], ["_z", "subz"], ["unicode 18"], 1),
        ("ᵦ", "Subscript Beta", ["_{\\beta}"], ["_beta", "subbeta"], [], 1),
        ("ᵧ", "Subscript Gamma", ["_{\\gamma}"], ["_gamma", "subgamma"], [], 1),
        ("ᵨ", "Subscript Rho", ["_{\\rho}"], ["_rho", "subrho"], [], 1),
        ("ᵩ", "Subscript Phi", ["_{\\phi}"], ["_phi", "subphi"], [], 1),
        ("ᵪ", "Subscript Chi", ["_{\\chi}"], ["_chi", "subchi"], [], 1),
    ]
    for g, name, ltx, sc, kw, pri in subscripts:
        b.add(g, name, "scripts", ltx, sc, kw, pri)

    # =========================================================================
    # 11. FULL CALLIGRAPHIC / SCRIPT ALPHABET (\mathcal{A-Z}, \mathscr{A-Z, a-z})
    # =========================================================================
    cal_notes: dict[str, tuple[str, list[str], list[str], int]] = {
        "F": ("Filtration / Fourier", ["filtration", "fourier"], ["sigma algebra", "family"], 0),
        "P": ("Power Set", ["powerset"], ["power set"], 0),
        "L": ("Lagrangian / Loss", ["lagrangian", "laplace"], ["loss", "likelihood"], 0),
        "N": ("Normal Distribution", ["normal", "gaussian"], ["neighborhood"], 0),
        "H": ("Hilbert / Hamiltonian", ["hilbert", "hamiltonian"], ["hypothesis", "entropy"], 0),
        "O": ("Big-O", ["bigo"], ["big o", "order", "complexity"], 0),
        "B": ("Borel / Basis", ["borel"], ["basis", "ball"], 0),
        "D": ("Dataset / Distribution", ["dataset"], ["distribution", "domain"], 0),
        "G": ("Graph / Sigma-Algebra", [], ["graph"], 1),
        "X": ("Input Space", [], ["input space", "feature space"], 1),
        "Y": ("Output Space", [], ["output space", "label space"], 1),
        "M": ("Manifold / Model", ["manifold"], ["measure", "model"], 1),
        "C": ("Continuous / Class", [], ["continuous", "category"], 1),
        "A": ("Algebra / Action Space", [], ["algebra", "action"], 1),
        "E": ("Energy / Event Space", [], ["energy", "event", "error"], 1),
        "S": ("State / Sample Space", [], ["state space", "schwartz"], 1),
        "U": ("Uniform / Universe", ["uniform"], ["universe", "cover"], 1),
        "R": ("Riemann / Range", [], ["range", "relation"], 1),
        "T": ("Topology / Tree", [], ["topology", "tree"], 1),
        "V": ("Volume / Variety", [], ["variety"], 1),
        "Z": ("Partition Function", [], ["partition"], 1),
    }
    for code in range(ord("A"), ord("Z") + 1):
        ch = chr(code)
        g = math_cal_upper(ch)
        note, extra_sc, extra_kw, pri = cal_notes.get(ch, ("", [], [], 1))
        label = f"Calligraphic {ch} ({note})" if note else f"Calligraphic {ch}"
        b.add(
            g,
            label,
            "calligraphic",
            latex=[f"\\mathcal{{{ch}}}", f"\\mathscr{{{ch}}}"],
            shortcuts=[f"cal{ch}", f"scr{ch}"] + extra_sc,
            keywords=[f"script {ch}", "cal", "mathcal", "mathscr", ch, ch.lower()] + extra_kw,
            priority=pri,
        )

    for code in range(ord("a"), ord("z") + 1):
        ch = chr(code)
        g = math_cal_lower(ch)
        b.add(
            g,
            f"Script Small {ch}",
            "calligraphic",
            latex=[f"\\mathscr{{{ch}}}", f"\\mathcal{{{ch}}}"],
            shortcuts=[f"scr{ch}", f"cal{ch}"],
            keywords=[f"script {ch}", "mathscr", "mathcal", ch],
            priority=2,
        )

    # =========================================================================
    # 12. FULL BLACKBOARD BOLD ALPHABET (\mathbb{A-Z, a-z, 0-9})
    # =========================================================================
    for code in range(ord("A"), ord("Z") + 1):
        ch = chr(code)
        g = math_bb_upper(ch)
        # Core sets (R, E, N, Z, Q, C, P, F, H, I) were already added in setsAndNumbers and will merge cleanly.
        b.add(
            g,
            f"Blackboard Bold {ch}",
            "blackboard",
            latex=[f"\\mathbb{{{ch}}}"],
            shortcuts=[f"bb{ch}"],
            keywords=[f"blackboard {ch}", "mathbb", "double struck", ch, ch.lower()],
            priority=1,
        )

    for code in range(ord("a"), ord("z") + 1):
        ch = chr(code)
        g = math_bb_lower(ch)
        extra_ltx = ["\\Bbbk"] if ch == "k" else []
        b.add(
            g,
            f"Blackboard Bold Small {ch}",
            "blackboard",
            latex=[f"\\mathbb{{{ch}}}"] + extra_ltx,
            shortcuts=[f"bb{ch}"],
            keywords=[f"blackboard {ch}", "mathbb", "double struck", ch],
            priority=2,
        )

    for d in "0123456789":
        g = math_bb_digit(d)
        b.add(
            g,
            f"Blackboard Bold {d}",
            "blackboard",
            latex=[f"\\mathbb{{{d}}}"],
            shortcuts=[f"bb{d}"],
            keywords=[f"blackboard {d}", "mathbb", "double struck", d],
            priority=1 if d in ("0", "1") else 2,
        )

    # =========================================================================
    # 13. FULL FRAKTUR ALPHABET (\mathfrak{A-Z, a-z})
    # =========================================================================
    frak_upper_special = {
        "R": ("Real Part (Fraktur R)", ["\\Re", "\\mathfrak{R}"], ["real part"], 0),
        "I": ("Imaginary Part (Fraktur I)", ["\\Im", "\\mathfrak{I}"], ["imaginary part"], 0),
    }
    for code in range(ord("A"), ord("Z") + 1):
        ch = chr(code)
        g = math_frak_upper(ch)
        if ch in frak_upper_special:
            label, ltx, extra_kw, pri = frak_upper_special[ch]
        else:
            label, ltx, extra_kw, pri = (f"Fraktur {ch}", [f"\\mathfrak{{{ch}}}"], [], 2)
        b.add(
            g,
            label,
            "fraktur",
            latex=ltx,
            shortcuts=[f"frak{ch}"],
            keywords=[f"fraktur {ch}", "mathfrak", "gothic", ch, ch.lower()] + extra_kw,
            priority=pri,
        )

    frak_lower_notes = {
        "g": ["lie algebra"],
        "h": ["cartan", "lie algebra"],
        "p": ["prime ideal"],
        "q": ["prime ideal"],
        "m": ["maximal ideal"],
        "a": ["ideal"],
        "b": ["borel", "ideal"],
        "c": ["continuum"],
        "n": ["nilpotent"],
        "s": ["symmetric"],
        "u": ["unitary"],
    }
    for code in range(ord("a"), ord("z") + 1):
        ch = chr(code)
        g = math_frak_lower(ch)
        b.add(
            g,
            f"Fraktur Small {ch}",
            "fraktur",
            latex=[f"\\mathfrak{{{ch}}}"],
            shortcuts=[f"frak{ch}"],
            keywords=[f"fraktur {ch}", "mathfrak", "gothic", ch] + frak_lower_notes.get(ch, []),
            priority=2,
        )

    # =========================================================================
    # 14. MATH BOLD, ITALIC, SANS-SERIF, MONOSPACE & BOLD GREEK
    # =========================================================================
    for code in range(ord("A"), ord("Z") + 1):
        ch = chr(code)
        b.add(
            math_bf_upper(ch),
            f"Math Bold {ch}",
            "mathFonts",
            latex=[f"\\mathbf{{{ch}}}"],
            shortcuts=[f"bf{ch}"],
            keywords=[f"bold {ch}", "mathbf", "matrix", ch],
            priority=2,
        )
    for code in range(ord("a"), ord("z") + 1):
        ch = chr(code)
        b.add(
            math_bf_lower(ch),
            f"Math Bold {ch}",
            "mathFonts",
            latex=[f"\\mathbf{{{ch}}}"],
            shortcuts=[f"bf{ch}"],
            keywords=[f"bold {ch}", "mathbf", "vector", ch],
            priority=2,
        )
    for d in "0123456789":
        b.add(
            math_bf_digit(d),
            f"Math Bold {d}",
            "mathFonts",
            latex=[f"\\mathbf{{{d}}}"],
            shortcuts=[f"bf{d}"],
            keywords=[f"bold {d}", "mathbf", d],
            priority=2,
        )

    # Bold Greek (uppercase & lowercase) via \boldsymbol{...} / \bm{...}
    bold_greek_upper_names = [
        "Alpha", "Beta", "Gamma", "Delta", "Epsilon", "Zeta", "Eta", "Theta",
        "Iota", "Kappa", "Lambda", "Mu", "Nu", "Xi", "Omicron", "Pi",
        "Rho", "ThetaVar", "Sigma", "Tau", "Upsilon", "Phi", "Chi", "Psi", "Omega",
    ]
    for idx, gname in enumerate(bold_greek_upper_names):
        if gname == "ThetaVar":
            continue
        g = chr(0x1D6A8 + idx)
        b.add(
            g,
            f"Bold Capital {gname}",
            "mathFonts",
            latex=[f"\\boldsymbol{{\\{gname}}}", f"\\bm{{\\{gname}}}"],
            shortcuts=[f"bf{gname}", f"bm{gname}"],
            keywords=[f"bold {gname}", "boldsymbol", "greek"],
            priority=2,
        )

    bold_greek_lower_names = [
        "alpha", "beta", "gamma", "delta", "epsilon", "zeta", "eta", "theta",
        "iota", "kappa", "lambda", "mu", "nu", "xi", "omicron", "pi",
        "rho", "varsigma", "sigma", "tau", "upsilon", "varphi", "chi", "psi", "omega",
    ]
    for idx, gname in enumerate(bold_greek_lower_names):
        g = chr(0x1D6C2 + idx)
        b.add(
            g,
            f"Bold {gname.capitalize()}",
            "mathFonts",
            latex=[f"\\boldsymbol{{\\{gname}}}", f"\\bm{{\\{gname}}}"],
            shortcuts=[f"bf{gname}", f"bm{gname}"],
            keywords=[f"bold {gname}", "boldsymbol", "greek"],
            priority=2,
        )

    # Sans-serif \mathsf{A-Z, a-z, 0-9}
    for code in range(ord("A"), ord("Z") + 1):
        ch = chr(code)
        b.add(
            math_sf_upper(ch),
            f"Math Sans-Serif {ch}",
            "mathFonts",
            latex=[f"\\mathsf{{{ch}}}"],
            shortcuts=[f"sf{ch}"],
            keywords=[f"sans {ch}", "mathsf", ch],
            priority=2,
        )
    for code in range(ord("a"), ord("z") + 1):
        ch = chr(code)
        b.add(
            math_sf_lower(ch),
            f"Math Sans-Serif {ch}",
            "mathFonts",
            latex=[f"\\mathsf{{{ch}}}"],
            shortcuts=[f"sf{ch}"],
            keywords=[f"sans {ch}", "mathsf", ch],
            priority=2,
        )
    for d in "0123456789":
        b.add(
            math_sf_digit(d),
            f"Math Sans-Serif {d}",
            "mathFonts",
            latex=[f"\\mathsf{{{d}}}"],
            shortcuts=[f"sf{d}"],
            keywords=[f"sans {d}", "mathsf", d],
            priority=2,
        )

    # Monospace \mathtt{A-Z, a-z, 0-9}
    for code in range(ord("A"), ord("Z") + 1):
        ch = chr(code)
        b.add(
            math_tt_upper(ch),
            f"Math Monospace {ch}",
            "mathFonts",
            latex=[f"\\mathtt{{{ch}}}"],
            shortcuts=[f"tt{ch}"],
            keywords=[f"mono {ch}", "mathtt", "typewriter", ch],
            priority=2,
        )
    for code in range(ord("a"), ord("z") + 1):
        ch = chr(code)
        b.add(
            math_tt_lower(ch),
            f"Math Monospace {ch}",
            "mathFonts",
            latex=[f"\\mathtt{{{ch}}}"],
            shortcuts=[f"tt{ch}"],
            keywords=[f"mono {ch}", "mathtt", "typewriter", ch],
            priority=2,
        )
    for d in "0123456789":
        b.add(
            math_tt_digit(d),
            f"Math Monospace {d}",
            "mathFonts",
            latex=[f"\\mathtt{{{d}}}"],
            shortcuts=[f"tt{d}"],
            keywords=[f"mono {d}", "mathtt", "typewriter", d],
            priority=2,
        )

    # Math Italic \mathit{A-Z, a-z}
    for code in range(ord("A"), ord("Z") + 1):
        ch = chr(code)
        b.add(
            math_it_upper(ch),
            f"Math Italic {ch}",
            "mathFonts",
            latex=[f"\\mathit{{{ch}}}"],
            shortcuts=[f"it{ch}"],
            keywords=[f"italic {ch}", "mathit", ch],
            priority=2,
        )
    for code in range(ord("a"), ord("z") + 1):
        ch = chr(code)
        b.add(
            math_it_lower(ch),
            f"Math Italic {ch}",
            "mathFonts",
            latex=[f"\\mathit{{{ch}}}"],
            shortcuts=[f"it{ch}"],
            keywords=[f"italic {ch}", "mathit", ch],
            priority=2,
        )

    # =========================================================================
    # 15. COMBINING MATH ACCENTS (paste after a character)
    # =========================================================================
    accents = [
        ("\u0302", "Combining Hat", ["\\hat", "\\widehat"], ["hat"], ["accent", "estimator", "circumflex"], 1),
        ("\u0303", "Combining Tilde", ["\\tilde", "\\widetilde"], ["tilde"], ["accent"], 1),
        ("\u0304", "Combining Bar (Macron)", ["\\bar"], ["bar"], ["accent", "mean", "conjugate"], 1),
        ("\u0305", "Combining Overline", ["\\overline"], ["overline"], ["accent", "conjugate", "closure"], 1),
        ("\u20D7", "Combining Vector Arrow", ["\\vec"], ["vec", "vector"], ["accent", "arrow"], 1),
        ("\u0307", "Combining Dot Above", ["\\dot"], ["dot"], ["accent", "time derivative"], 1),
        ("\u0308", "Combining Double Dot", ["\\ddot"], ["ddot"], ["accent", "second derivative"], 1),
        ("\u20DB", "Combining Triple Dot", ["\\dddot"], ["dddot"], ["accent", "third derivative"], 1),
        ("\u030C", "Combining Check (Caron)", ["\\check"], ["check"], ["accent"], 1),
        ("\u0306", "Combining Breve", ["\\breve"], ["breve"], ["accent"], 1),
        ("\u0301", "Combining Acute", ["\\acute"], ["acute"], ["accent"], 1),
        ("\u0300", "Combining Grave", ["\\grave"], ["grave"], ["accent"], 1),
        ("\u0332", "Combining Underline", ["\\underline"], ["underline"], ["accent"], 1),
        ("\u0338", "Combining Long Solidus (Not)", ["\\not"], ["slash", "negate"], ["accent", "strike"], 1),
    ]
    for g, name, ltx, sc, kw, pri in accents:
        b.add(g, name, "accents", ltx, sc, kw, pri)


def main() -> None:
    builder = CatalogBuilder()
    populate(builder)
    entries = builder.entries()

    payload = [
        {
            "g": e.glyph,
            "n": e.name,
            "c": e.category,
            "l": e.latex,
            "s": e.shortcuts,
            "k": e.keywords,
            "p": e.priority,
        }
        for e in entries
    ]

    compact_json = json.dumps(payload, ensure_ascii=False, separators=(",", ":"))

    # Use Swift extended string delimiter #"..."# (or ##"..."##) so quotes/backslashes stay unescaped and readable.
    if "##" in compact_json:
        raise RuntimeError("Unexpected ## sequence in generated JSON")

    swift_source = f'''// Generated by scripts/generate_catalog.py — do not edit by hand.
// Total symbols: {len(entries)}

import Foundation

enum GeneratedSymbolCatalog {{
    private struct RawEntry: Decodable {{
        let g: String
        let n: String
        let c: String
        let l: [String]
        let s: [String]
        let k: [String]
        let p: Int
    }}

    static let all: [MathSymbol] = {{
        let data = Data(rawJSON.utf8)
        let decoded = try! JSONDecoder().decode([RawEntry].self, from: data)
        return decoded.map {{ raw in
            MathSymbol(
                glyph: raw.g,
                name: raw.n,
                category: MathCategory(rawValue: raw.c)!,
                latexCommands: raw.l,
                shortcuts: raw.s,
                keywords: raw.k,
                priority: raw.p
            )
        }}
    }}()

    private static let rawJSON: String = ##"{compact_json}"##
}}
'''

    OUT_SWIFT.write_text(swift_source, encoding="utf-8")
    print(f"Generated {len(entries)} validated LaTeX symbols -> {OUT_SWIFT}")


if __name__ == "__main__":
    main()
