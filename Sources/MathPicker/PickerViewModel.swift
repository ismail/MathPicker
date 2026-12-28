import AppKit
import Foundation
import MathPickerCore
import Observation

struct BrowseTileEntry: Identifiable, Hashable {
    let sectionID: String
    let symbol: MathSymbol

    var id: String { "\(sectionID):\(symbol.id)" }
}

enum SelectionAction {
    case insertDirectly
    case copyToClipboard
}

@MainActor
@Observable
final class PickerViewModel {
    var query: String = "" {
        didSet {
            if oldValue != query {
                recomputeResults()
            }
        }
    }

    var selectedIndex: Int = 0
    var hasKeyboardSelection: Bool = false
    var gridColumnsCount: Int = 6
    private(set) var renderedExpressionSymbol: MathSymbol? = nil
    private(set) var searchResults: [MathSymbol] = SymbolCatalog.all
    private(set) var recentSymbols: [MathSymbol] = []
    private(set) var focusRequestID: Int = 0
    var onSymbolChosen: ((MathSymbol, SelectionAction) -> Void)?

    private let engine: SymbolSearchEngine
    private let recentsStore: RecentsStore

    init(
        engine: SymbolSearchEngine = SymbolSearchEngine(),
        recentsStore: RecentsStore = RecentsStore()
    ) {
        self.engine = engine
        self.recentsStore = recentsStore
        self.recentSymbols = recentsStore.recentSymbols
        recomputeResults()
    }

    var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Flat list of visible entries matching visual order (expression card first if present, then grid tiles).
    var visibleEntries: [BrowseTileEntry] {
        if isSearching {
            var entries: [BrowseTileEntry] = []
            if let renderedExpressionSymbol {
                entries.append(BrowseTileEntry(sectionID: "expression", symbol: renderedExpressionSymbol))
            }
            entries.append(contentsOf: searchResults.map { BrowseTileEntry(sectionID: "search", symbol: $0) })
            return entries
        }
        var entries: [BrowseTileEntry] = []
        if !recentSymbols.isEmpty {
            entries.append(contentsOf: recentSymbols.map { BrowseTileEntry(sectionID: "recent", symbol: $0) })
        }
        for category in MathCategory.allCases {
            let sectionID = category.rawValue
            entries.append(contentsOf: SymbolCatalog.symbols(in: category).map {
                BrowseTileEntry(sectionID: sectionID, symbol: $0)
            })
        }
        return entries
    }

    var selectedEntry: BrowseTileEntry? {
        let entries = visibleEntries
        guard !entries.isEmpty else { return nil }
        guard isSearching || hasKeyboardSelection else { return nil }
        let clamped = min(max(0, selectedIndex), entries.count - 1)
        return entries[clamped]
    }

    var selectedSymbol: MathSymbol? {
        selectedEntry?.symbol
    }

    func choose(_ symbol: MathSymbol, action: SelectionAction) {
        if action == .copyToClipboard {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(symbol.glyph, forType: .string)
        }
        if SymbolCatalog.byID[symbol.id] != nil {
            recentsStore.record(symbol)
            recentSymbols = recentsStore.recentSymbols
        }
        onSymbolChosen?(symbol, action)
    }

    @discardableResult
    func chooseSelected(action: SelectionAction) -> Bool {
        guard let symbol = selectedSymbol ?? visibleEntries.first?.symbol else { return false }
        choose(symbol, action: action)
        return true
    }

    func moveSelectionHorizontal(by delta: Int) {
        let count = visibleEntries.count
        guard count > 0 else { return }
        if !isSearching && !hasKeyboardSelection {
            hasKeyboardSelection = true
            selectedIndex = delta >= 0 ? 0 : count - 1
            return
        }
        let next = (selectedIndex + delta) % count
        selectedIndex = next < 0 ? next + count : next
    }

    func moveSelectionVertical(rows: Int) {
        let count = visibleEntries.count
        guard count > 0 else { return }
        let cols = max(1, gridColumnsCount)

        if !isSearching && !hasKeyboardSelection {
            hasKeyboardSelection = true
            selectedIndex = rows >= 0 ? 0 : count - 1
            return
        }

        // Handle full-width rendered expression banner at index 0 cleanly.
        if isSearching && renderedExpressionSymbol != nil {
            if selectedIndex == 0 {
                if count == 1 { return }
                selectedIndex = rows > 0 ? 1 : (count - 1)
                return
            }
            let gridIndex = selectedIndex - 1
            let gridCount = count - 1
            let targetGridIndex = gridIndex + rows * cols
            if targetGridIndex < 0 {
                selectedIndex = 0
                return
            }
            if targetGridIndex < gridCount {
                selectedIndex = targetGridIndex + 1
                return
            }
            let currentRow = gridIndex / cols
            let lastRow = (gridCount - 1) / cols
            if currentRow < lastRow {
                selectedIndex = count - 1
            } else {
                selectedIndex = 0
            }
            return
        }

        let target = selectedIndex + rows * cols
        if target >= 0 && target < count {
            selectedIndex = target
        } else if rows > 0 {
            let currentRow = selectedIndex / cols
            let lastRow = (count - 1) / cols
            if currentRow < lastRow {
                selectedIndex = count - 1
            } else {
                selectedIndex = min(selectedIndex % cols, count - 1)
            }
        } else {
            let col = selectedIndex % cols
            let lastRowStart = ((count - 1) / cols) * cols
            selectedIndex = min(lastRowStart + col, count - 1)
        }
    }

    func clearQuery() {
        query = ""
        hasKeyboardSelection = false
        selectedIndex = 0
    }

    func clearRecents() {
        recentsStore.clear()
        recentSymbols = []
    }

    func requestSearchFocus() {
        focusRequestID &+= 1
    }

    private func recomputeResults() {
        searchResults = engine.search(
            query,
            in: nil,
            recentIDs: recentsStore.recentIDs,
            frecencyBoosts: recentsStore.frecencyBoosts()
        )

        if isSearching,
           let rendered = MathExpressionRenderer.render(query),
           rendered != searchResults.first?.glyph {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            renderedExpressionSymbol = MathSymbol(
                glyph: rendered,
                name: "Rendered Expression",
                category: .scripts,
                latexCommands: [trimmed],
                shortcuts: [],
                keywords: [],
                priority: 0
            )
        } else {
            renderedExpressionSymbol = nil
        }

        selectedIndex = 0
        hasKeyboardSelection = isSearching
    }
}
