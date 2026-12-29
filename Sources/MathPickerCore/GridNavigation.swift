import Foundation

public enum GridNavigationKey: Equatable, Sendable {
    case left
    case right
    case up
    case down
    case tabForward
    case tabBackward
}

public struct GridNavigationContext: Equatable, Sendable {
    public let itemCount: Int
    public let columnsCount: Int
    public let isSearching: Bool
    /// True when index 0 is the full-width rendered expression banner above the tile grid.
    public let hasTopBanner: Bool
    /// True when the search text caret is at the very end with no active selection.
    public let isCaretAtEnd: Bool
    /// True when this key event came from OS key auto-repeat.
    public let isRepeat: Bool

    public init(
        itemCount: Int,
        columnsCount: Int,
        isSearching: Bool,
        hasTopBanner: Bool,
        isCaretAtEnd: Bool,
        isRepeat: Bool = false
    ) {
        self.itemCount = itemCount
        self.columnsCount = columnsCount
        self.isSearching = isSearching
        self.hasTopBanner = hasTopBanner
        self.isCaretAtEnd = isCaretAtEnd
        self.isRepeat = isRepeat
    }
}

/// Pure state machine coordinating search-box caret editing and 2D symbol-grid navigation.
///
/// Behavior:
/// - While typing in the search bar, `←`/`→` edit the query text normally.
/// - Pressing `↓` (or a fresh non-repeating `→` when the caret is already at the end of the query)
///   enters grid navigation mode (`isNavigatingGrid = true`), where `←`/`→`/`↑`/`↓` all move freely
///   across the 2D grid.
/// - Pressing `↑` from the top row (or top banner), pressing a fresh `←` at index 0 while searching,
///   typing/deleting text, or clicking the search bar returns cleanly to search-box editing.
public struct GridNavigationState: Equatable, Sendable {
    public var selectedIndex: Int = 0
    public var hasSelection: Bool = false
    public var isNavigatingGrid: Bool = false

    public init(
        selectedIndex: Int = 0,
        hasSelection: Bool = false,
        isNavigatingGrid: Bool = false
    ) {
        self.selectedIndex = selectedIndex
        self.hasSelection = hasSelection
        self.isNavigatingGrid = isNavigatingGrid
    }

    public mutating func resetForQueryChange(isSearching: Bool) {
        selectedIndex = 0
        hasSelection = isSearching
        isNavigatingGrid = false
    }

    public mutating func exitGridNavigation(isSearching: Bool) {
        isNavigatingGrid = false
        if !isSearching {
            hasSelection = false
            selectedIndex = 0
        }
    }

    /// Handles a navigation key. Returns `true` if the grid consumed the key event,
    /// or `false` if the search text field should process it instead.
    @discardableResult
    public mutating func handle(_ key: GridNavigationKey, context: GridNavigationContext) -> Bool {
        let count = context.itemCount
        guard count > 0 else {
            isNavigatingGrid = false
            return false
        }

        let cols = max(1, context.columnsCount)
        if selectedIndex >= count {
            selectedIndex = count - 1
        } else if selectedIndex < 0 {
            selectedIndex = 0
        }

        switch key {
        case .down:
            return handleDown(count: count, cols: cols, context: context)
        case .up:
            return handleUp(count: count, cols: cols, context: context)
        case .right:
            return handleRight(count: count, context: context)
        case .left:
            return handleLeft(count: count, context: context)
        case .tabForward:
            isNavigatingGrid = true
            if !context.isSearching && !hasSelection {
                hasSelection = true
                selectedIndex = 0
            } else {
                selectedIndex = (selectedIndex + 1) % count
            }
            return true
        case .tabBackward:
            isNavigatingGrid = true
            if !context.isSearching && !hasSelection {
                hasSelection = true
                selectedIndex = count - 1
            } else {
                selectedIndex = (selectedIndex - 1 + count) % count
            }
            return true
        }
    }

    private mutating func handleDown(count: Int, cols: Int, context: GridNavigationContext) -> Bool {
        isNavigatingGrid = true

        if !context.isSearching && !hasSelection {
            hasSelection = true
            selectedIndex = 0
            return true
        }

        hasSelection = true

        if context.hasTopBanner {
            if selectedIndex == 0 {
                if count > 1 {
                    selectedIndex = 1
                }
                return true
            }
            let gridIndex = selectedIndex - 1
            let gridCount = count - 1
            let targetGridIndex = gridIndex + cols
            if targetGridIndex < gridCount {
                selectedIndex = targetGridIndex + 1
            } else if gridIndex / cols < (gridCount - 1) / cols {
                selectedIndex = count - 1
            }
            return true
        }

        let target = selectedIndex + cols
        if target < count {
            selectedIndex = target
        } else if selectedIndex / cols < (count - 1) / cols {
            selectedIndex = count - 1
        }
        return true
    }

    private mutating func handleUp(count: Int, cols: Int, context: GridNavigationContext) -> Bool {
        if context.isSearching && !isNavigatingGrid {
            // Still editing search text; let the text field handle Up normally.
            return false
        }

        if !context.isSearching && !hasSelection {
            return true
        }

        if context.hasTopBanner {
            if selectedIndex == 0 {
                exitGridNavigation(isSearching: context.isSearching)
                return true
            }
            let gridIndex = selectedIndex - 1
            if gridIndex < cols {
                selectedIndex = 0
            } else {
                selectedIndex = (gridIndex - cols) + 1
            }
            isNavigatingGrid = true
            return true
        }

        if selectedIndex < cols {
            exitGridNavigation(isSearching: context.isSearching)
            return true
        }

        selectedIndex -= cols
        isNavigatingGrid = true
        return true
    }

    private mutating func handleRight(count: Int, context: GridNavigationContext) -> Bool {
        if !context.isSearching {
            isNavigatingGrid = true
            if !hasSelection {
                hasSelection = true
                selectedIndex = 0
            } else {
                selectedIndex = min(selectedIndex + 1, count - 1)
            }
            return true
        }

        if isNavigatingGrid {
            selectedIndex = min(selectedIndex + 1, count - 1)
            return true
        }

        // In search-editing mode: a fresh tap of Right at the end of the query steps into the grid.
        if context.isCaretAtEnd && !context.isRepeat && count > 1 {
            isNavigatingGrid = true
            hasSelection = true
            selectedIndex = min(selectedIndex + 1, count - 1)
            return true
        }

        return false
    }

    private mutating func handleLeft(count: Int, context: GridNavigationContext) -> Bool {
        if !context.isSearching {
            isNavigatingGrid = true
            if !hasSelection {
                hasSelection = true
                selectedIndex = 0
            } else {
                selectedIndex = max(0, selectedIndex - 1)
            }
            return true
        }

        if isNavigatingGrid {
            if selectedIndex > 0 {
                selectedIndex -= 1
                return true
            }
            if context.isRepeat {
                // Stop cleanly at index 0 while holding Left so auto-repeat doesn't overshoot into the query.
                return true
            }
            // Fresh tap of Left at index 0 steps back out into search-text editing.
            isNavigatingGrid = false
            return false
        }

        return false
    }
}
