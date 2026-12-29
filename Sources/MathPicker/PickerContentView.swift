import AppKit
import MathPickerCore
import Observation
import SwiftUI

/// Isolated hover tooltip state so moving the pointer across tiles only re-renders the tiny tooltip overlay,
/// never the main picker view or the symbol grid.
@MainActor
@Observable
final class HoverTooltipModel {
    struct TooltipItem: Equatable {
        let entryID: String
        let symbol: MathSymbol
        let pointerInPanel: CGPoint
        let panelSize: CGSize
    }

    var current: TooltipItem? = nil

    func show(entryID: String, symbol: MathSymbol, pointerInPanel: CGPoint, panelSize: CGSize) {
        current = TooltipItem(
            entryID: entryID,
            symbol: symbol,
            pointerInPanel: pointerInPanel,
            panelSize: panelSize
        )
    }

    func hide(ifMatching entryID: String) {
        if current?.entryID == entryID {
            current = nil
        }
    }

    func hideAll() {
        if current != nil {
            current = nil
        }
    }
}

private enum MathTypography {
    static let expressionFont: Font = {
        if NSFont(name: "STIXTwoMath-Regular", size: 24) != nil {
            return .custom("STIXTwoMath-Regular", size: 24)
        }
        return .system(size: 24, weight: .regular, design: .serif)
    }()
}

struct PickerContentView: View {
    @Bindable var viewModel: PickerViewModel
    let tooltipModel: HoverTooltipModel
    let onRequestKeyFocus: () -> Void

    @FocusState private var searchFocused: Bool

    private static let horizontalPadding: CGFloat = 12

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                searchBar
                    .padding(.top, 28)
                    .padding(.horizontal, Self.horizontalPadding)
                    .padding(.bottom, 10)

                Divider()
                    .opacity(0.45)

                if viewModel.isSearching, let expression = viewModel.renderedExpressionSymbol {
                    let entryID = "expression:\(expression.id)"
                    ExpressionCardView(
                        symbol: expression,
                        isSelected: viewModel.selectedEntryID == entryID,
                        isGridFocusActive: viewModel.isNavigatingGrid,
                        onSelect: { action in
                            tooltipModel.hideAll()
                            viewModel.selectedIndex = 0
                            viewModel.choose(expression, action: action)
                        }
                    )
                    .padding(.horizontal, Self.horizontalPadding)
                    .padding(.top, 10)
                    .padding(.bottom, viewModel.searchResults.isEmpty ? 10 : 2)
                }

                if viewModel.isSearching && viewModel.renderedExpressionSymbol == nil && viewModel.searchResults.isEmpty {
                    emptySearchState
                } else if !viewModel.isSearching || !viewModel.searchResults.isEmpty {
                    SymbolGridScrollView(
                        sections: currentGridSections,
                        selectedEntryID: viewModel.selectedEntryID,
                        isGridFocusActive: viewModel.isNavigatingGrid,
                        tooltipModel: tooltipModel,
                        onColumnsChanged: { cols in
                            if viewModel.gridColumnsCount != cols {
                                viewModel.gridColumnsCount = cols
                            }
                        },
                        onSelect: { symbol, entryID, action in
                            tooltipModel.hideAll()
                            if let idx = viewModel.visibleEntries.firstIndex(where: { $0.id == entryID }) {
                                viewModel.selectedIndex = idx
                            }
                            viewModel.choose(symbol, action: action)
                        }
                    )
                } else {
                    Spacer(minLength: 0)
                }
            }

            HoverTooltipOverlay(model: tooltipModel)
        }
        .frame(minWidth: 320, minHeight: 340)
        .onAppear {
            searchFocused = true
        }
        .onChange(of: viewModel.focusRequestID) {
            tooltipModel.hideAll()
            searchFocused = true
        }
        .onChange(of: viewModel.query) {
            tooltipModel.hideAll()
        }
    }

    private var currentGridSections: [SymbolGridSection] {
        if viewModel.isSearching {
            let count = viewModel.searchResults.count
            let title = count == 1 ? "1 Match" : "\(count) Matches"
            let hint = viewModel.renderedExpressionSymbol == nil ? "↵ insert · ⌥-click / ⌘C copy" : nil
            return [SymbolGridSection(id: "search", title: title, trailingHint: hint, symbols: viewModel.searchResults)]
        }

        var sections: [SymbolGridSection] = []
        sections.reserveCapacity(MathCategory.allCases.count + 1)
        if !viewModel.recentSymbols.isEmpty {
            sections.append(SymbolGridSection(
                id: "recent",
                title: "Recently Used",
                trailingHint: nil,
                symbols: viewModel.recentSymbols
            ))
        }
        for category in MathCategory.allCases {
            let symbols = SymbolCatalog.availableSymbols(in: category)
            guard !symbols.isEmpty else { continue }
            sections.append(SymbolGridSection(
                id: category.rawValue,
                title: category.displayTitle,
                trailingHint: nil,
                symbols: symbols
            ))
        }
        return sections
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)

            TextField("Search symbols or type x^2, \\mathcal{F}_t…", text: $viewModel.query)
                .textFieldStyle(.plain)
                .font(.system(size: 13.5))
                .focused($searchFocused)
                .onSubmit {
                    viewModel.chooseSelected(action: .insertDirectly)
                }

            if !viewModel.query.isEmpty {
                Button {
                    viewModel.clearQuery()
                    searchFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Clear search (Esc)")
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .contentShape(Capsule())
        .onTapGesture {
            viewModel.exitGridNavigation()
            onRequestKeyFocus()
            searchFocused = true
        }
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private var emptySearchState: some View {
        VStack(spacing: 8) {
            Image(systemName: "function")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.secondary)
            Text("No matching symbols")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary.opacity(0.85))
            Text("Try “infinite”, “x^2 x^3”, “\\mathcal{F}_t”, or “\\hat{x}”")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 16)
    }
}

private struct HoverTooltipOverlay: View {
    let model: HoverTooltipModel
    @State private var tooltipSize: CGSize = .zero

    var body: some View {
        if let item = model.current {
            let padding: CGFloat = 8
            let halfW = tooltipSize.width / 2
            let halfH = tooltipSize.height / 2

            let minX = padding + halfW
            let maxX = max(minX, item.panelSize.width - padding - halfW)
            let centerX = min(max(item.pointerInPanel.x, minX), maxX)

            let minTopY: CGFloat = 80
            let aboveY = item.pointerInPanel.y - 28 - halfH
            let belowY = item.pointerInPanel.y + 28 + halfH
            let centerY = aboveY - halfH >= minTopY ? aboveY : belowY

            HStack(spacing: 6) {
                Text(item.symbol.name)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if let latex = item.symbol.primaryLatex {
                    Text(latex)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75)
            )
            .shadow(color: .black.opacity(0.22), radius: 6, y: 2)
            .frame(maxWidth: max(120, item.panelSize.width - padding * 2))
            .onGeometryChange(for: CGSize.self) { proxy in
                proxy.size
            } action: { size in
                tooltipSize = size
            }
            .position(x: centerX, y: centerY)
            .opacity(tooltipSize.width > 0 ? 1 : 0)
            .allowsHitTesting(false)
        }
    }
}

private struct ExpressionCardView: View {
    let symbol: MathSymbol
    let isSelected: Bool
    let isGridFocusActive: Bool
    let onSelect: (SelectionAction) -> Void

    @State private var isHovering = false

    var body: some View {
        Button {
            let copyOnly = NSEvent.modifierFlags.contains(.option)
            onSelect(copyOnly ? .copyToClipboard : .insertDirectly)
        } label: {
            HStack(spacing: 10) {
                Text(symbol.glyph)
                    .font(MathTypography.expressionFont)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                Spacer(minLength: 8)

                Text("↵ insert · ⌥ copy")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isHovering ? Color.accentColor.opacity(0.16) : (isSelected ? Color.accentColor.opacity(isGridFocusActive ? 0.15 : 0.10) : Color.primary.opacity(0.05)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                isSelected ? Color.accentColor.opacity(isGridFocusActive ? 0.90 : 0.60) : (isHovering ? Color.accentColor.opacity(0.35) : Color.primary.opacity(0.08)),
                                lineWidth: isSelected ? (isGridFocusActive ? 1.75 : 1.25) : 0.75
                            )
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
    }
}
