# MathPicker

A lightweight, native Swift floating mathematical symbol picker and inline LaTeX-to-Unicode converter for **macOS 27.0+**, modeled after the macOS Emoji Picker. No TeX installation required.

![MathPicker Demo](docs/demo.gif)

## Highlights

- **Menu-bar-only floating panel** (`LSUIElement`, no Dock icon): opens right beside your active text cursor (via Accessibility, falling back to the mouse cursor) across Spaces and full-screen apps.
- **Full LaTeX Unicode catalog (1,117 symbols, up to Unicode 18.0)**: covers standard LaTeX, `amsmath`, `amssymb`, `stmaryrd`, and `unicode-math` — Greek & variants, big operators, binary operators, relations & negated relations, arrows, delimiters, geometry/misc, combining accents, superscripts/subscripts (including Unicode 18.0 `_w`/`_y`/`_z` gated automatically on installed font glyph support so no `LastResort` boxes ever appear), and complete math alphabets (`\mathbb`, `\mathcal`/`\mathscr`, `\mathfrak`, `\mathbf`, `\mathsf`, `\mathtt`, `\mathit`, `\boldsymbol`).
- **Inline expression rendering**: converts inline math and LaTeX into properly spaced Unicode rendered with macOS's built-in `STIXTwoMath-Regular`.
- **Direct insertion without touching your clipboard**: clicking a symbol or pressing `Return` hides the picker and inserts directly into the active window via synthetic Unicode key events. Use `⌥`-click, `⌥↩`, or `⌘C` when you explicitly want it on the clipboard.
- **Fast frecency-ranked search**: zero-allocation UTF-8 byte matching across 1,111 symbols (~0.2 ms/query) with recency + frequency boosts and a persisted **Recently Used** section.
- **Native macOS 27 integration**: Liquid Glass search capsule, global shortcut (`⌃⌥Space`), **Open Near Cursor** toggle, and **Launch at Login** (`SMAppService`).

## Search & Expression Examples

| Input | Result |
|---|---|
| `infinite`, `\infty` | `∞` |
| `e`, `\mathbb{E}` | `𝔼` (followed by `∈`, `ε`, `∃`, `ℯ`) |
| `R`, `\mathbb{R}` | `ℝ` |
| `omega` / `Omega` | `ω` / `Ω` |
| `\mathcal{F}`, `calF`, `fourier` | `ℱ` |
| `x^2 x^3` | `x² x³` |
| `x^2-y^2+x_3+\mathbb{R}^n` | `x² − y² + x₃ + ℝⁿ` |
| `$\mathbb{E}_P[X] = \int_\Omega X(\omega)\,P(d\omega)$` | `𝔼_P[X] = ∫_Ω X(ω) P(dω)` |
| `\lim_{n\to\infty} x_n` | `lim_{n → ∞} xₙ` |
| `\sum_{i=1}^n x_i` | `∑ᵢ₌₁ⁿ xᵢ` |
| `\hat{\theta}`, `\vec{v}`, `\frac{1}{2}` | `θ̂`, `v⃗`, `½` |

## Controls & Shortcuts

| Action | Shortcut / Gesture |
|---|---|
| Toggle floating picker | `⌃⌥Space` or click `∂` in the menu bar |
| Insert symbol / expression directly | Click or `Return` |
| Copy to clipboard instead | `⌥`-click, `⌥↩`, or `⌘C` |
| Navigate symbol grid | `↓` (or `→` at end of query) enters grid mode for full `↑` `↓` `←` `→` navigation; `↑` from top row or typing returns to search |
| Cycle across tiles | `Tab` / `⇧Tab` |
| Clear search / hide picker | `Esc` |
| Menu bar options (Open Near Cursor, Launch at Login, Clear Recents, Quit) | Right-click `∂` in the menu bar |

## Build, Sign & Install

Requires **macOS 27.0+** and **Xcode 27 / Swift 6.4+** (no TeX installation needed).

```bash
# Run unit tests
swift test -c release

# One-time: create a trusted local code-signing certificate so macOS preserves
# Accessibility permission across future rebuilds
./scripts/setup-signing.sh

# Build and install MathPicker.app into ~/Applications
./scripts/build-app.sh --install
open ~/Applications/MathPicker.app

# Build a drag-and-drop DMG release locally (outputs build/MathPicker-1.0.dmg)
./scripts/build-dmg.sh 1.0
```

Pushing a version tag (e.g. `git tag v1.0 && git push origin v1.0`) triggers [release.yml](.github/workflows/release.yml) on GitHub Actions to run tests, package `MathPicker-<version>.dmg` with its SHA-256 checksum, and publish a GitHub Release (with optional Developer ID signing and notarization via repository secrets).

On first use, grant Accessibility access in **System Settings → Privacy & Security → Accessibility** when prompted so MathPicker can position at your text caret and insert symbols directly into the active window.

## Project Structure

- `Sources/MathPickerCore/` — symbol catalog (`GeneratedSymbolCatalog.swift`), byte-level search engine (`SymbolSearchEngine.swift`), inline LaTeX-to-Unicode renderer (`MathExpressionRenderer.swift`), and frecency store (`RecentsStore.swift`).
- `Sources/MathPicker/` — floating `NSPanel` (`FloatingPickerPanel.swift`), SwiftUI picker view (`PickerContentView.swift`), caret positioning (`CaretPositioner.swift`), direct Unicode inserter (`AutoPaster.swift`), global hotkey (`GlobalHotKey.swift`), and menu bar app delegate (`AppDelegate.swift`).
- `Tests/MathPickerCoreTests/` — Swift Testing suite covering catalog integrity, search ranking, frecency, and expression rendering.
- `scripts/` — `generate_catalog.py` (regenerates the validated 1,111-symbol catalog using Python's `unicodedata`), `generate_icon.swift` (renders `AppIcon.icns`), `generate_dmg_background.swift` (renders HiDPI DMG installer artwork), `setup-signing.sh`, `build-app.sh`, and `build-dmg.sh`.

## License

MIT — see [LICENSE](LICENSE).
