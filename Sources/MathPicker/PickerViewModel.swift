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

    private var navigationState = GridNavigationState()

    var selectedIndex: Int {
        get { navigationState.selectedIndex }
        set {
            if navigationState.selectedIndex != newValue {
                navigationState.selectedIndex = newValue
                updateSelectedEntry()
            }
        }
    }

    var hasKeyboardSelection: Bool {
        get { navigationState.hasSelection }
        set {
            if navigationState.hasSelection != newValue {
                navigationState.hasSelection = newValue
                updateSelectedEntry()
            }
        }
    }

    private(set) var isNavigatingGrid: Bool = false

    var gridColumnsCount: Int = 6
    private(set) var renderedExpressionSymbol: MathSymbol? = nil
    private(set) var searchResults: [MathSymbol] = SymbolCatalog.available
    private(set) var recentSymbols: [MathSymbol] = []
    private(set) var visibleEntries: [BrowseTileEntry] = []
    private(set) var selectedEntryID: String? = nil
    private(set) var focusRequestID: Int = 0
    var onSymbolChosen: ((MathSymbol, SelectionAction) -> Void)?

    private let engine: SymbolSearchEngine
    private let recentsStore: RecentsStore

    /// Precomputed browse entries for the available catalog (built once; never reallocated during scroll).
    private static let staticCatalogBrowseEntries: [BrowseTileEntry] = {
        var entries: [BrowseTileEntry] = []
        entries.reserveCapacity(SymbolCatalog.available.count)
        for category in MathCategory.allCases {
            let sectionID = category.rawValue
            for symbol in SymbolCatalog.availableSymbols(in: category) {
                entries.append(BrowseTileEntry(sectionID: sectionID, symbol: symbol))
            }
        }
        return entries
    }()

    init(
        engine: SymbolSearchEngine = SymbolSearchEngine(symbols: SymbolCatalog.available),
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

    var selectedSymbol: MathSymbol? {
        guard !visibleEntries.isEmpty else { return nil }
        guard isSearching || hasKeyboardSelection else { return nil }
        let clamped = min(max(0, selectedIndex), visibleEntries.count - 1)
        return visibleEntries[clamped].symbol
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
            if !isSearching {
                rebuildVisibleEntries()
            }
        }
        onSymbolChosen?(symbol, action)
    }

    @discardableResult
    func chooseSelected(action: SelectionAction) -> Bool {
        guard let symbol = selectedSymbol ?? visibleEntries.first?.symbol else { return false }
        choose(symbol, action: action)
        return true
    }

    @discardableResult
    func handleNavigationKey(
        _ key: GridNavigationKey,
        isCaretAtEnd: Bool,
        isRepeat: Bool
    ) -> Bool {
        let context = GridNavigationContext(
            itemCount: visibleEntries.count,
            columnsCount: gridColumnsCount,
            isSearching: isSearching,
            hasTopBanner: isSearching && renderedExpressionSymbol != nil,
            isCaretAtEnd: isCaretAtEnd,
            isRepeat: isRepeat
        )
        let consumed = navigationState.handle(key, context: context)
        syncNavigationState()
        return consumed
    }

    func exitGridNavigation() {
        guard navigationState.isNavigatingGrid else { return }
        navigationState.exitGridNavigation(isSearching: isSearching)
        syncNavigationState()
    }

    func clearQuery() {
        query = ""
        navigationState.resetForQueryChange(isSearching: false)
        syncNavigationState()
    }

    func clearRecents() {
        recentsStore.clear()
        recentSymbols = []
        if !isSearching {
            rebuildVisibleEntries()
        }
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

        rebuildVisibleEntries()
        navigationState.resetForQueryChange(isSearching: isSearching)
        syncNavigationState()
    }

    private func syncNavigationState() {
        if isNavigatingGrid != navigationState.isNavigatingGrid {
            isNavigatingGrid = navigationState.isNavigatingGrid
        }
        updateSelectedEntry()
    }

    private func rebuildVisibleEntries() {
        if isSearching {
            var entries: [BrowseTileEntry] = []
            entries.reserveCapacity(searchResults.count + (renderedExpressionSymbol == nil ? 0 : 1))
            if let renderedExpressionSymbol {
                entries.append(BrowseTileEntry(sectionID: "expression", symbol: renderedExpressionSymbol))
            }
            for symbol in searchResults {
                entries.append(BrowseTileEntry(sectionID: "search", symbol: symbol))
            }
            visibleEntries = entries
        } else if recentSymbols.isEmpty {
            visibleEntries = Self.staticCatalogBrowseEntries
        } else {
            var entries: [BrowseTileEntry] = []
            entries.reserveCapacity(recentSymbols.count + Self.staticCatalogBrowseEntries.count)
            for symbol in recentSymbols {
                entries.append(BrowseTileEntry(sectionID: "recent", symbol: symbol))
            }
            entries.append(contentsOf: Self.staticCatalogBrowseEntries)
            visibleEntries = entries
        }
    }

    private func updateSelectedEntry() {
        guard !visibleEntries.isEmpty, isSearching || hasKeyboardSelection else {
            selectedEntryID = nil
            return
        }
        let clamped = min(max(0, selectedIndex), visibleEntries.count - 1)
        selectedEntryID = visibleEntries[clamped].id
    }
}
