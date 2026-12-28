import AppKit
import MathPickerCore
import SwiftUI

private struct HoveredTileInfo: Equatable {
    let id: String
    let symbol: MathSymbol
    let frame: CGRect
}

struct PickerContentView: View {
    @Bindable var viewModel: PickerViewModel
    let onRequestKeyFocus: () -> Void

    @FocusState private var searchFocused: Bool
    @State private var hoveredTile: HoveredTileInfo? = nil
    @State private var gridAreaSize: CGSize = .zero
    @State private var tooltipSize: CGSize = .zero

    private static let tileMinWidth: CGFloat = 46
    private static let tileSpacing: CGFloat = 6
    private static let horizontalPadding: CGFloat = 12

    private let gridColumns = [
        GridItem(.adaptive(minimum: tileMinWidth, maximum: 54), spacing: tileSpacing)
    ]

    var body: some View {
        VStack(spacing: 0) {
            searchBar
                .padding(.top, 28)
                .padding(.horizontal, Self.horizontalPadding)
                .padding(.bottom, 10)

            Divider()
                .opacity(0.45)

            symbolScrollArea
        }
        .frame(minWidth: 320, minHeight: 340)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            let available = max(Self.tileMinWidth, width - Self.horizontalPadding * 2)
            let cols = max(1, Int(floor((available + Self.tileSpacing) / (Self.tileMinWidth + Self.tileSpacing))))
            if viewModel.gridColumnsCount != cols {
                viewModel.gridColumnsCount = cols
            }
        }
        .onAppear {
            searchFocused = true
        }
        .onChange(of: viewModel.focusRequestID) {
            hoveredTile = nil
            searchFocused = true
        }
        .onChange(of: viewModel.query) {
            hoveredTile = nil
        }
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
            onRequestKeyFocus()
            searchFocused = true
        }
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    // MARK: - Symbol Grid

    private var symbolScrollArea: some View {
        ZStack(alignment: .topLeading) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if viewModel.isSearching {
                            searchResultsContent
                        } else {
                            browseContent
                        }
                    }
                    .padding(.horizontal, Self.horizontalPadding)
                    .padding(.vertical, 10)
                }
                .onScrollPhaseChange { _, newPhase in
                    if newPhase != .idle {
                        hoveredTile = nil
                    }
                }
                .onChange(of: viewModel.selectedEntry?.id) { _, newID in
                    guard let newID else { return }
                    proxy.scrollTo(newID, anchor: .center)
                }
            }

            if let hovered = hoveredTile {
                symbolTooltip(for: hovered)
            }
        }
        .coordinateSpace(name: "gridArea")
        .onGeometryChange(for: CGSize.self) { proxy in
            proxy.size
        } action: { newSize in
            gridAreaSize = newSize
        }
    }

    private func symbolTooltip(for hovered: HoveredTileInfo) -> some View {
        let padding: CGFloat = 8
        let gap: CGFloat = 6
        let halfW = tooltipSize.width / 2
        let halfH = tooltipSize.height / 2

        let rawX = hovered.frame.midX
        let minX = padding + halfW
        let maxX = max(minX, gridAreaSize.width - padding - halfW)
        let centerX = min(max(rawX, minX), maxX)

        let fitsAbove = hovered.frame.minY >= (tooltipSize.height + gap + 6)
        let centerY = fitsAbove
            ? (hovered.frame.minY - gap - halfH)
            : (hovered.frame.maxY + gap + halfH)

        return HStack(spacing: 6) {
            Text(hovered.symbol.name)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)

            if let latex = hovered.symbol.primaryLatex {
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
        .frame(maxWidth: max(120, gridAreaSize.width - padding * 2))
        .onGeometryChange(for: CGSize.self) { proxy in
            proxy.size
        } action: { size in
            tooltipSize = size
        }
        .position(x: centerX, y: centerY)
        .opacity(tooltipSize.width > 0 ? 1 : 0)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var searchResultsContent: some View {
        let results = viewModel.searchResults
        let expression = viewModel.renderedExpressionSymbol

        if expression == nil && results.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "function")
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(.tertiary)
                Text("No matching symbols")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                Text("Try “infinite”, “x^2 x^3”, “\\mathcal{F}_t”, or “\\hat{x}”")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 52)
        } else {
            if let expression {
                let entryID = "expression:\(expression.id)"
                ExpressionCardView(
                    symbol: expression,
                    isSelected: viewModel.selectedEntry?.id == entryID,
                    onSelect: { action in
                        hoveredTile = nil
                        viewModel.selectedIndex = 0
                        viewModel.choose(expression, action: action)
                    }
                )
                .id(entryID)
            }

            if !results.isEmpty {
                let indexOffset = expression == nil ? 0 : 1
                HStack {
                    Text(results.count == 1 ? "1 MATCH" : "\(results.count) MATCHES")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.tertiary)
                    Spacer()
                    if expression == nil {
                        Text("↵ insert · ⌥-click / ⌘C copy")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                    }
                }

                LazyVGrid(columns: gridColumns, spacing: Self.tileSpacing) {
                    ForEach(Array(results.enumerated()), id: \.element.id) { index, symbol in
                        let entryID = "search:\(symbol.id)"
                        SymbolTileView(
                            entryID: entryID,
                            symbol: symbol,
                            isSelected: viewModel.selectedEntry?.id == entryID,
                            onSelect: { action in
                                hoveredTile = nil
                                viewModel.selectedIndex = index + indexOffset
                                viewModel.choose(symbol, action: action)
                            },
                            onHoverChange: { info in
                                if let info {
                                    hoveredTile = info
                                } else if hoveredTile?.id == entryID {
                                    hoveredTile = nil
                                }
                            }
                        )
                        .id(entryID)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var browseContent: some View {
        if !viewModel.recentSymbols.isEmpty {
            sectionBlock(sectionID: "recent", title: "Recently Used", symbols: viewModel.recentSymbols)
        }
        ForEach(MathCategory.allCases) { category in
            sectionBlock(
                sectionID: category.rawValue,
                title: category.displayTitle,
                symbols: SymbolCatalog.symbols(in: category)
            )
        }
    }

    private func sectionBlock(sectionID: String, title: String, symbols: [MathSymbol]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(0.4)
                .foregroundStyle(.tertiary)
                .padding(.leading, 2)

            LazyVGrid(columns: gridColumns, spacing: Self.tileSpacing) {
                ForEach(symbols) { symbol in
                    let entryID = "\(sectionID):\(symbol.id)"
                    SymbolTileView(
                        entryID: entryID,
                        symbol: symbol,
                        isSelected: viewModel.selectedEntry?.id == entryID,
                        onSelect: { action in
                            hoveredTile = nil
                            viewModel.choose(symbol, action: action)
                        },
                        onHoverChange: { info in
                            if let info {
                                hoveredTile = info
                            } else if hoveredTile?.id == entryID {
                                hoveredTile = nil
                            }
                        }
                    )
                    .id(entryID)
                }
            }
        }
    }
}

private enum MathTypography {
    static func mathFont(size: CGFloat) -> Font {
        if NSFont(name: "STIXTwoMath-Regular", size: size) != nil {
            return .custom("STIXTwoMath-Regular", size: size)
        }
        return .system(size: size, weight: .regular, design: .serif)
    }
}

private struct ExpressionCardView: View {
    let symbol: MathSymbol
    let isSelected: Bool
    let onSelect: (SelectionAction) -> Void

    @State private var isHovering = false

    var body: some View {
        Button {
            let copyOnly = NSEvent.modifierFlags.contains(.option)
            onSelect(copyOnly ? .copyToClipboard : .insertDirectly)
        } label: {
            HStack(spacing: 10) {
                Text(symbol.glyph)
                    .font(MathTypography.mathFont(size: 24))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                Spacer(minLength: 8)

                Text("↵ insert · ⌥ copy")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isHovering ? Color.accentColor.opacity(0.16) : (isSelected ? Color.accentColor.opacity(0.11) : Color.primary.opacity(0.05)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                isSelected ? Color.accentColor.opacity(0.75) : (isHovering ? Color.accentColor.opacity(0.35) : Color.primary.opacity(0.08)),
                                lineWidth: isSelected ? 1.5 : 0.75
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

private struct SymbolTileView: View {
    let entryID: String
    let symbol: MathSymbol
    let isSelected: Bool
    let onSelect: (SelectionAction) -> Void
    let onHoverChange: (HoveredTileInfo?) -> Void

    @State private var isHovering = false
    @State private var tileFrame: CGRect = .zero

    var body: some View {
        Button {
            let copyOnly = NSEvent.modifierFlags.contains(.option)
            onSelect(copyOnly ? .copyToClipboard : .insertDirectly)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(backgroundColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(borderColor, lineWidth: isSelected ? 1.5 : 0.75)
                    )

                Text(symbol.displayGlyph)
                    .font(MathTypography.mathFont(size: 22))
                    .foregroundStyle(.primary)
            }
            .frame(height: 44)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .named("gridArea"))
        } action: { newFrame in
            tileFrame = newFrame
            if isHovering {
                onHoverChange(HoveredTileInfo(id: entryID, symbol: symbol, frame: newFrame))
            }
        }
        .onHover { hovering in
            isHovering = hovering
            if hovering {
                onHoverChange(HoveredTileInfo(id: entryID, symbol: symbol, frame: tileFrame))
            } else {
                onHoverChange(nil)
            }
        }
        .accessibilityLabel("\(symbol.name), \(symbol.glyph)")
        .accessibilityHint("Inserts \(symbol.glyph), or Option-click to copy to clipboard")
    }

    private var backgroundColor: Color {
        if isHovering {
            return Color.accentColor.opacity(0.16)
        }
        if isSelected {
            return Color.accentColor.opacity(0.11)
        }
        return Color.primary.opacity(0.045)
    }

    private var borderColor: Color {
        if isSelected {
            return Color.accentColor.opacity(0.75)
        }
        if isHovering {
            return Color.accentColor.opacity(0.35)
        }
        return Color.primary.opacity(0.07)
    }
}
