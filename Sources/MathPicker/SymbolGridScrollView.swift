import AppKit
import CoreGraphics
import CoreText
import MathPickerCore
import SwiftUI

struct SymbolGridSection: Equatable {
    let id: String
    let title: String
    let trailingHint: String?
    let symbols: [MathSymbol]
}

struct SymbolGridScrollView: NSViewRepresentable {
    let sections: [SymbolGridSection]
    let selectedEntryID: String?
    let isGridFocusActive: Bool
    let tooltipModel: HoverTooltipModel
    let onColumnsChanged: (Int) -> Void
    let onSelect: (MathSymbol, String, SelectionAction) -> Void

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.scrollerStyle = .overlay
        scrollView.contentView.postsBoundsChangedNotifications = true
        scrollView.contentView.postsFrameChangedNotifications = true

        let canvas = SymbolGridCanvasView(frame: .zero)
        canvas.autoresizingMask = [.width]
        canvas.tooltipModel = tooltipModel
        canvas.onColumnsChanged = onColumnsChanged
        canvas.onSelect = onSelect
        scrollView.documentView = canvas

        context.coordinator.observeScroll(of: scrollView, canvas: canvas)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let canvas = scrollView.documentView as? SymbolGridCanvasView else { return }
        canvas.tooltipModel = tooltipModel
        canvas.onColumnsChanged = onColumnsChanged
        canvas.onSelect = onSelect
        canvas.update(
            sections: sections,
            selectedEntryID: selectedEntryID,
            isGridFocusActive: isGridFocusActive
        )
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    @MainActor
    final class Coordinator {
        private var boundsObserver: NSObjectProtocol?
        private var frameObserver: NSObjectProtocol?

        fileprivate func observeScroll(of scrollView: NSScrollView, canvas: SymbolGridCanvasView) {
            boundsObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: scrollView.contentView,
                queue: .main
            ) { [weak canvas] _ in
                Task { @MainActor [weak canvas] in
                    canvas?.handleScrollDidChange()
                }
            }
            frameObserver = NotificationCenter.default.addObserver(
                forName: NSView.frameDidChangeNotification,
                object: scrollView.contentView,
                queue: .main
            ) { [weak canvas] _ in
                Task { @MainActor [weak canvas] in
                    canvas?.handleViewportWidthDidChange()
                }
            }
        }

        isolated deinit {
            if let boundsObserver {
                NotificationCenter.default.removeObserver(boundsObserver)
            }
            if let frameObserver {
                NotificationCenter.default.removeObserver(frameObserver)
            }
        }
    }
}

// MARK: - Native High-FPS Grid Canvas

@MainActor
private final class GlyphLineCache {
    static let shared = GlyphLineCache()

    struct CachedGlyph {
        let line: CTLine
        let ascent: CGFloat
        let descent: CGFloat
        let width: CGFloat
    }

    private let font: CTFont
    private var cache: [String: CachedGlyph] = [:]
    private var hasStartedWarmup = false

    private init() {
        let nsFont = NSFont(name: "STIXTwoMath-Regular", size: 22)
            ?? NSFont.systemFont(ofSize: 22, weight: .regular)
        self.font = nsFont as CTFont
        self.cache.reserveCapacity(SymbolCatalog.all.count)
    }

    func glyph(for text: String) -> CachedGlyph {
        if let hit = cache[text] {
            return hit
        }
        let attrs: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorFromContextAttributeName: kCFBooleanTrue as Any,
        ]
        let attrStr = CFAttributedStringCreate(nil, text as CFString, attrs as CFDictionary)!
        let line = CTLineCreateWithAttributedString(attrStr)
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
        let entry = CachedGlyph(line: line, ascent: ascent, descent: descent, width: width)
        cache[text] = entry
        return entry
    }

    /// Incrementally pre-warms all 1,111 CoreText glyph lines in tiny idle slices so even the
    /// very first cold scroll across math alphabets has zero font-fallback stalls.
    func startIncrementalWarmupIfNeeded() {
        guard !hasStartedWarmup else { return }
        hasStartedWarmup = true
        let allTexts = SymbolCatalog.available.map(\.displayGlyph)
        Task { @MainActor in
            let batchSize = 60
            var idx = 0
            while idx < allTexts.count {
                let end = min(idx + batchSize, allTexts.count)
                for i in idx..<end {
                    _ = self.glyph(for: allTexts[i])
                }
                idx = end
                await Task.yield()
            }
        }
    }
}

@MainActor
private final class SymbolGridCanvasView: NSView {
    private struct LayoutSection {
        let section: SymbolGridSection
        let headerY: CGFloat
        let gridStartY: CGFloat
        let rowCount: Int
        let endY: CGFloat
    }

    private let horizontalPadding: CGFloat = 12
    private let topPadding: CGFloat = 10
    private let bottomPadding: CGFloat = 12
    private let tileMinWidth: CGFloat = 46
    private let tileHeight: CGFloat = 44
    private let tileSpacing: CGFloat = 6
    private let headerHeight: CGFloat = 20
    private let sectionGap: CGFloat = 12

    var tooltipModel: HoverTooltipModel?
    var onColumnsChanged: ((Int) -> Void)?
    var onSelect: ((MathSymbol, String, SelectionAction) -> Void)?

    private var sections: [SymbolGridSection] = []
    private var selectedEntryID: String? = nil
    private var isGridFocusActive: Bool = false
    private var hoveredEntryID: String? = nil

    private var layoutSections: [LayoutSection] = []
    private var columnsCount: Int = 6
    private var tileWidth: CGFloat = 50
    private var lastLayoutWidth: CGFloat = 0
    private var trackingArea: NSTrackingArea?

    private static let headerFont = NSFont.systemFont(ofSize: 11, weight: .semibold)
    private static let hintFont = NSFont.systemFont(ofSize: 10.5, weight: .medium)

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        GlyphLineCache.shared.startIncrementalWarmupIfNeeded()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        recomputeLayout(forceWidth: enclosingScrollView?.contentView.bounds.width ?? bounds.width)
    }

    override func resize(withOldSuperviewSize oldSize: NSSize) {
        super.resize(withOldSuperviewSize: oldSize)
        if let clipWidth = enclosingScrollView?.contentView.bounds.width, clipWidth > 0 {
            recomputeLayout(forceWidth: clipWidth)
        }
    }

    func update(sections newSections: [SymbolGridSection], selectedEntryID newSelectedID: String?, isGridFocusActive newGridFocusActive: Bool) {
        let sectionsChanged = (sections != newSections)
        let selectionChanged = (selectedEntryID != newSelectedID)
        let focusChanged = (isGridFocusActive != newGridFocusActive)
        let oldSelectedID = selectedEntryID

        sections = newSections
        selectedEntryID = newSelectedID
        isGridFocusActive = newGridFocusActive

        let width = enclosingScrollView?.contentView.bounds.width ?? bounds.width
        if sectionsChanged || abs(width - lastLayoutWidth) > 0.5 {
            hoveredEntryID = nil
            tooltipModel?.hideAll()
            recomputeLayout(forceWidth: width)
            if sectionsChanged, let scrollView = enclosingScrollView {
                scrollView.contentView.scroll(to: .zero)
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }
            needsDisplay = true
        } else if selectionChanged || focusChanged {
            if let oldSelectedID, let rect = tileRect(forEntryID: oldSelectedID) {
                setNeedsDisplay(rect.insetBy(dx: -2, dy: -2))
            }
            if let newSelectedID, let rect = tileRect(forEntryID: newSelectedID) {
                setNeedsDisplay(rect.insetBy(dx: -2, dy: -2))
                if selectionChanged {
                    scrollToVisible(rect.insetBy(dx: 0, dy: -24))
                }
            }
        }
    }

    func handleViewportWidthDidChange() {
        guard let clipWidth = enclosingScrollView?.contentView.bounds.width,
              clipWidth > 0,
              abs(clipWidth - lastLayoutWidth) > 0.5
        else { return }
        recomputeLayout(forceWidth: clipWidth)
        needsDisplay = true
    }

    func handleScrollDidChange() {
        if let oldHover = hoveredEntryID {
            hoveredEntryID = nil
            if let rect = tileRect(forEntryID: oldHover) {
                setNeedsDisplay(rect.insetBy(dx: -2, dy: -2))
            }
        }
        tooltipModel?.hideAll()
    }

    // MARK: - Layout Calculation

    private func recomputeLayout(forceWidth width: CGFloat) {
        let effectiveWidth = max(200, width)
        lastLayoutWidth = effectiveWidth

        let available = max(tileMinWidth, effectiveWidth - horizontalPadding * 2)
        let cols = max(1, Int(floor((available + tileSpacing) / (tileMinWidth + tileSpacing))))
        let computedTileWidth = (available - CGFloat(cols - 1) * tileSpacing) / CGFloat(cols)

        if columnsCount != cols {
            columnsCount = cols
            onColumnsChanged?(cols)
        }
        tileWidth = computedTileWidth

        var result: [LayoutSection] = []
        result.reserveCapacity(sections.count)
        var y = topPadding

        for (idx, section) in sections.enumerated() {
            if idx > 0 {
                y += sectionGap
            }
            let headerY = y
            let gridStartY = headerY + headerHeight + 4
            let rows = section.symbols.isEmpty ? 0 : (section.symbols.count + cols - 1) / cols
            let gridHeight = rows > 0
                ? CGFloat(rows) * tileHeight + CGFloat(rows - 1) * tileSpacing
                : 0
            let endY = gridStartY + gridHeight
            result.append(LayoutSection(
                section: section,
                headerY: headerY,
                gridStartY: gridStartY,
                rowCount: rows,
                endY: endY
            ))
            y = endY
        }

        layoutSections = result
        let totalHeight = max(enclosingScrollView?.contentView.bounds.height ?? 0, y + bottomPadding)
        if abs(frame.width - effectiveWidth) > 0.5 || abs(frame.height - totalHeight) > 0.5 {
            setFrameSize(NSSize(width: effectiveWidth, height: totalHeight))
        }
    }

    // MARK: - Fast O(1) Geometry & Hit Testing

    private func tileFrame(in layoutSec: LayoutSection, index: Int) -> CGRect {
        let row = index / columnsCount
        let col = index % columnsCount
        let x = horizontalPadding + CGFloat(col) * (tileWidth + tileSpacing)
        let y = layoutSec.gridStartY + CGFloat(row) * (tileHeight + tileSpacing)
        return CGRect(x: x, y: y, width: tileWidth, height: tileHeight)
    }

    private func tileRect(forEntryID entryID: String) -> CGRect? {
        guard let colon = entryID.firstIndex(of: ":") else { return nil }
        let secID = String(entryID[..<colon])
        let symID = String(entryID[entryID.index(after: colon)...])
        for layoutSec in layoutSections where layoutSec.section.id == secID {
            if let idx = layoutSec.section.symbols.firstIndex(where: { $0.id == symID }) {
                return tileFrame(in: layoutSec, index: idx)
            }
        }
        return nil
    }

    private func hitTest(point: CGPoint) -> (symbol: MathSymbol, entryID: String, rect: CGRect)? {
        guard !layoutSections.isEmpty else { return nil }

        // Binary search for the section containing point.y
        var lo = 0
        var hi = layoutSections.count - 1
        var matchedIndex = -1
        while lo <= hi {
            let mid = (lo + hi) >> 1
            let sec = layoutSections[mid]
            if point.y < sec.gridStartY {
                hi = mid - 1
            } else if point.y > sec.endY {
                lo = mid + 1
            } else {
                matchedIndex = mid
                break
            }
        }
        guard matchedIndex >= 0 else { return nil }

        let sec = layoutSections[matchedIndex]
        let relX = point.x - horizontalPadding
        let relY = point.y - sec.gridStartY
        guard relX >= 0, relY >= 0 else { return nil }

        let cellW = tileWidth + tileSpacing
        let cellH = tileHeight + tileSpacing
        let col = Int(relX / cellW)
        let row = Int(relY / cellH)
        guard col >= 0, col < columnsCount, row >= 0, row < sec.rowCount else { return nil }

        // Ensure click/hover isn't inside the 6pt gutter between tiles.
        let inTileX = relX - CGFloat(col) * cellW
        let inTileY = relY - CGFloat(row) * cellH
        guard inTileX <= tileWidth, inTileY <= tileHeight else { return nil }

        let idx = row * columnsCount + col
        guard idx < sec.section.symbols.count else { return nil }
        let sym = sec.section.symbols[idx]
        let entryID = "\(sec.section.id):\(sym.id)"
        let rect = tileFrame(in: sec, index: idx)
        return (sym, entryID, rect)
    }

    // MARK: - Mouse Events

    override func mouseMoved(with event: NSEvent) {
        let localPoint = convert(event.locationInWindow, from: nil)
        if let hit = hitTest(point: localPoint) {
            if hoveredEntryID != hit.entryID {
                let prev = hoveredEntryID
                hoveredEntryID = hit.entryID
                if let prev, let prevRect = tileRect(forEntryID: prev) {
                    setNeedsDisplay(prevRect.insetBy(dx: -2, dy: -2))
                }
                setNeedsDisplay(hit.rect.insetBy(dx: -2, dy: -2))

                if let window {
                    let tileCenterInWindow = convert(CGPoint(x: hit.rect.midX, y: hit.rect.midY), to: nil)
                    let size = window.frame.size
                    let topLeftAnchor = CGPoint(x: tileCenterInWindow.x, y: size.height - tileCenterInWindow.y)
                    tooltipModel?.show(
                        entryID: hit.entryID,
                        symbol: hit.symbol,
                        pointerInPanel: topLeftAnchor,
                        panelSize: size
                    )
                }
            }
        } else {
            clearHover()
        }
    }

    override func mouseExited(with event: NSEvent) {
        clearHover()
    }

    override func mouseDown(with event: NSEvent) {
        let localPoint = convert(event.locationInWindow, from: nil)
        guard let hit = hitTest(point: localPoint) else { return }
        clearHover()
        let action: SelectionAction = event.modifierFlags.contains(.option) ? .copyToClipboard : .insertDirectly
        onSelect?(hit.symbol, hit.entryID, action)
    }

    private func clearHover() {
        if let prev = hoveredEntryID {
            hoveredEntryID = nil
            if let prevRect = tileRect(forEntryID: prev) {
                setNeedsDisplay(prevRect.insetBy(dx: -2, dy: -2))
            }
        }
        tooltipModel?.hideAll()
    }

    // MARK: - Direct CoreGraphics / CoreText Rendering

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        // Resolve semantic colors once for the current Light/Dark appearance.
        let idleFill = NSColor.labelColor.withAlphaComponent(0.055).cgColor
        let hoverFill = NSColor.controlAccentColor.withAlphaComponent(0.18).cgColor
        let selectedFill = NSColor.controlAccentColor.withAlphaComponent(isGridFocusActive ? 0.16 : 0.10).cgColor
        let hoverStroke = NSColor.controlAccentColor.withAlphaComponent(0.40).cgColor
        let selectedStroke = NSColor.controlAccentColor.withAlphaComponent(isGridFocusActive ? 0.92 : 0.58).cgColor
        let glyphColor = NSColor.labelColor.cgColor

        let headerAttrs: [NSAttributedString.Key: Any] = [
            .font: Self.headerFont,
            .foregroundColor: NSColor.labelColor.withAlphaComponent(0.76),
            .kern: 0.4,
        ]
        let hintAttrs: [NSAttributedString.Key: Any] = [
            .font: Self.hintFont,
            .foregroundColor: NSColor.labelColor.withAlphaComponent(0.60),
        ]

        let minY = dirtyRect.minY
        let maxY = dirtyRect.maxY
        let glyphCache = GlyphLineCache.shared

        for layoutSec in layoutSections {
            if layoutSec.endY < minY { continue }
            if layoutSec.headerY > maxY { break }

            // Draw section header if visible
            if layoutSec.headerY + headerHeight >= minY && layoutSec.headerY <= maxY {
                let title = layoutSec.section.title.uppercased() as NSString
                title.draw(at: NSPoint(x: horizontalPadding + 2, y: layoutSec.headerY + 2), withAttributes: headerAttrs)

                if let hint = layoutSec.section.trailingHint {
                    let nsHint = hint as NSString
                    let hintSize = nsHint.size(withAttributes: hintAttrs)
                    let hintX = bounds.width - horizontalPadding - hintSize.width
                    nsHint.draw(at: NSPoint(x: hintX, y: layoutSec.headerY + 2), withAttributes: hintAttrs)
                }
            }

            // Compute exact visible row range within this section
            guard layoutSec.rowCount > 0 else { continue }
            let rowPitch = tileHeight + tileSpacing
            let firstRow = max(0, Int(floor((minY - layoutSec.gridStartY) / rowPitch)))
            let lastRow = min(layoutSec.rowCount - 1, Int(floor((maxY - layoutSec.gridStartY) / rowPitch)))
            guard firstRow <= lastRow else { continue }

            let symbols = layoutSec.section.symbols
            let secID = layoutSec.section.id

            for row in firstRow...lastRow {
                let rowStart = row * columnsCount
                let rowEnd = min(rowStart + columnsCount, symbols.count)
                let y = layoutSec.gridStartY + CGFloat(row) * rowPitch

                for idx in rowStart..<rowEnd {
                    let col = idx - rowStart
                    let x = horizontalPadding + CGFloat(col) * (tileWidth + tileSpacing)
                    let rect = CGRect(x: x, y: y, width: tileWidth, height: tileHeight)
                    if !rect.intersects(dirtyRect) { continue }

                    let symbol = symbols[idx]
                    let entryID = "\(secID):\(symbol.id)"
                    let isSelected = (entryID == selectedEntryID)
                    let isHovered = (entryID == hoveredEntryID)

                    // Rounded tile background
                    let path = CGPath(roundedRect: rect, cornerWidth: 10, cornerHeight: 10, transform: nil)
                    ctx.addPath(path)
                    ctx.setFillColor(isHovered ? hoverFill : (isSelected ? selectedFill : idleFill))
                    ctx.fillPath()

                    if isSelected || isHovered {
                        let lineW: CGFloat = isSelected ? (isGridFocusActive ? 1.75 : 1.25) : 0.75
                        let insetRect = rect.insetBy(dx: lineW / 2, dy: lineW / 2)
                        let strokePath = CGPath(roundedRect: insetRect, cornerWidth: 10, cornerHeight: 10, transform: nil)
                        ctx.addPath(strokePath)
                        ctx.setStrokeColor(isSelected ? selectedStroke : hoverStroke)
                        ctx.setLineWidth(lineW)
                        ctx.strokePath()
                    }

                    // Draw cached CoreText math glyph centered in tile (flip textMatrix for flipped NSView)
                    let cached = glyphCache.glyph(for: symbol.displayGlyph)
                    let drawX = rect.midX - cached.width / 2
                    let baselineY = rect.midY + (cached.ascent - cached.descent) / 2

                    ctx.saveGState()
                    ctx.setFillColor(glyphColor)
                    ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
                    ctx.textPosition = CGPoint(x: drawX, y: baselineY)
                    CTLineDraw(cached.line, ctx)
                    ctx.restoreGState()
                }
            }
        }
    }
}
