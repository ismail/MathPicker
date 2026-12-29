#!/usr/bin/env swift
import AppKit
import CoreGraphics
import CoreText
import Foundation

guard CommandLine.arguments.count == 3 else {
    fputs("Usage: generate_dmg_background.swift <output_dir> <version>\n", stderr)
    exit(1)
}

let outputDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let version = CommandLine.arguments[2]

let canvasWidth: CGFloat = 660
let canvasHeight: CGFloat = 420

// Icon centers in Finder content-area coordinates (origin top-left):
// Left:  MathPicker.app at (176, 204)
// Right: Applications   at (484, 204)
let leftCenterX: CGFloat = 176
let rightCenterX: CGFloat = 484
let iconCenterYTopDown: CGFloat = 204

func loadMathFont(size: CGFloat) -> NSFont {
    if let font = NSFont(name: "STIXTwoMath-Regular", size: size) {
        return font
    }
    if let fontURL = URL(string: "file:///System/Library/Fonts/Supplemental/STIXTwoMath.otf"),
       let descriptors = CTFontManagerCreateFontDescriptorsFromURL(fontURL as CFURL) as? [CTFontDescriptor],
       let first = descriptors.first {
        return CTFontCreateWithFontDescriptor(first, size, nil) as NSFont
    }
    return NSFont.systemFont(ofSize: size, weight: .regular)
}

func drawCenteredText(
    _ text: String,
    font: NSFont,
    color: NSColor,
    centerX: CGFloat,
    centerYTopDown: CGFloat,
    kern: CGFloat = 0,
    in ctx: CGContext
) {
    var attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
    ]
    if kern != 0 {
        attrs[.kern] = kern
    }
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
    var ascent: CGFloat = 0
    var descent: CGFloat = 0
    var leading: CGFloat = 0
    let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
    let centerYBottomUp = canvasHeight - centerYTopDown

    ctx.saveGState()
    ctx.textMatrix = .identity
    ctx.textPosition = CGPoint(
        x: centerX - width / 2,
        y: centerYBottomUp - (ascent - descent) / 2
    )
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

func renderBackground(scale: Int) -> Data {
    let pxW = Int(canvasWidth) * scale
    let pxH = Int(canvasHeight) * scale
    let cs = CGColorSpaceCreateDeviceRGB()

    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pxW,
        pixelsHigh: pxH,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        fatalError("Failed to create bitmap rep")
    }
    rep.size = NSSize(width: canvasWidth, height: canvasHeight)

    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
        fatalError("Failed to create NSGraphicsContext")
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.interpolationQuality = .high
    ctx.setShouldAntialias(true)
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldSmoothFonts(true)

    let fullRect = CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight)

    // 1. Refined airy cool-alabaster gradient (matches deep-indigo icon, crisp Finder icon labels)
    let bgColors = [
        CGColor(red: 0.968, green: 0.976, blue: 0.992, alpha: 1.0), // top: airy cool white
        CGColor(red: 0.916, green: 0.935, blue: 0.968, alpha: 1.0), // bottom: soft slate tint
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            bgGrad,
            start: CGPoint(x: canvasWidth / 2, y: canvasHeight),
            end: CGPoint(x: canvasWidth / 2, y: 0),
            options: []
        )
    }

    // Subtle luminous indigo-blue ambient glow behind the hero area
    let glowColors = [
        CGColor(red: 0.25, green: 0.42, blue: 0.85, alpha: 0.085),
        CGColor(red: 0.25, green: 0.42, blue: 0.85, alpha: 0.0),
    ] as CFArray
    if let glow = CGGradient(colorsSpace: cs, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: canvasWidth / 2, y: canvasHeight - 196),
            startRadius: 0,
            endCenter: CGPoint(x: canvasWidth / 2, y: canvasHeight - 196),
            endRadius: 320,
            options: []
        )
    }

    // 2. Subtle mathematical coordinate grid (editorial graph-paper feel, softly vignetted)
    ctx.saveGState()
    let gridStep: CGFloat = 24
    ctx.setStrokeColor(CGColor(red: 0.16, green: 0.24, blue: 0.48, alpha: 0.042))
    ctx.setLineWidth(0.75)
    var gx: CGFloat = gridStep
    while gx < canvasWidth {
        ctx.move(to: CGPoint(x: gx, y: 0))
        ctx.addLine(to: CGPoint(x: gx, y: canvasHeight))
        gx += gridStep
    }
    var gy: CGFloat = gridStep
    while gy < canvasHeight {
        ctx.move(to: CGPoint(x: 0, y: gy))
        ctx.addLine(to: CGPoint(x: canvasWidth, y: gy))
        gy += gridStep
    }
    ctx.strokePath()
    ctx.restoreGState()

    // 3. Atmospheric STIX Two Math symbol watermarks around the perimeter (never colliding with icons/labels/text)
    let watermarks: [(glyph: String, x: CGFloat, yTop: CGFloat, size: CGFloat, angleDeg: CGFloat, alpha: CGFloat)] = [
        ("∞", 54, 58, 34, -10, 0.09),
        ("ℝ", 122, 42, 24, 8, 0.075),
        ("∑", 44, 158, 28, -6, 0.075),
        ("λ", 58, 256, 22, -7, 0.065),
        ("∇", 54, 346, 26, 12, 0.08),
        ("∀", 118, 376, 22, -8, 0.07),
        ("𝔼", 534, 42, 26, -7, 0.08),
        ("ℱ", 608, 64, 32, 9, 0.085),
        ("∫", 616, 168, 34, 6, 0.075),
        ("π", 604, 262, 23, 8, 0.065),
        ("ω", 604, 344, 27, -9, 0.08),
        ("∈", 546, 376, 22, 8, 0.07),
        ("⊗", 330, 316, 21, 0, 0.06),
    ]

    for wm in watermarks {
        let font = loadMathFont(size: wm.size)
        let color = NSColor(calibratedRed: 0.14, green: 0.22, blue: 0.46, alpha: wm.alpha)
        let attr = NSAttributedString(string: wm.glyph, attributes: [.font: font, .foregroundColor: color])
        let line = CTLineCreateWithAttributedString(attr)
        let bounds = CTLineGetImageBounds(line, ctx)

        ctx.saveGState()
        ctx.translateBy(x: wm.x, y: canvasHeight - wm.yTop)
        ctx.rotate(by: wm.angleDeg * .pi / 180)
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: -bounds.midX, y: -bounds.midY)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    // 4. Header: "MathPicker" + "1.0" pill badge + subtitle
    let titleFont = NSFont.systemFont(ofSize: 23, weight: .semibold)
    let titleColor = NSColor(calibratedRed: 0.09, green: 0.13, blue: 0.25, alpha: 0.96)
    let badgeFont = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
    let badgeText = "v\(version)"

    let titleLine = CTLineCreateWithAttributedString(
        NSAttributedString(string: "MathPicker", attributes: [.font: titleFont, .foregroundColor: titleColor, .kern: -0.3])
    )
    let badgeLine = CTLineCreateWithAttributedString(
        NSAttributedString(
            string: badgeText,
            attributes: [
                .font: badgeFont,
                .foregroundColor: NSColor(calibratedRed: 0.17, green: 0.27, blue: 0.56, alpha: 0.95),
            ]
        )
    )

    var tAsc: CGFloat = 0, tDesc: CGFloat = 0, tLead: CGFloat = 0
    let titleW = CGFloat(CTLineGetTypographicBounds(titleLine, &tAsc, &tDesc, &tLead))
    var bAsc: CGFloat = 0, bDesc: CGFloat = 0, bLead: CGFloat = 0
    let badgeTextW = CGFloat(CTLineGetTypographicBounds(badgeLine, &bAsc, &bDesc, &bLead))

    let badgePadX: CGFloat = 8
    let badgeW = badgeTextW + badgePadX * 2
    let badgeH: CGFloat = 20
    let titleGap: CGFloat = 9
    let totalHeaderW = titleW + titleGap + badgeW
    let headerStartX = (canvasWidth - totalHeaderW) / 2
    let headerCenterYTop: CGFloat = 46
    let headerCenterYBottom = canvasHeight - headerCenterYTop

    // Draw title
    ctx.saveGState()
    ctx.textMatrix = .identity
    ctx.textPosition = CGPoint(x: headerStartX, y: headerCenterYBottom - (tAsc - tDesc) / 2)
    CTLineDraw(titleLine, ctx)
    ctx.restoreGState()

    // Draw version pill badge
    let badgeRect = CGRect(
        x: headerStartX + titleW + titleGap,
        y: headerCenterYBottom - badgeH / 2 - 1,
        width: badgeW,
        height: badgeH
    )
    let badgePath = CGPath(roundedRect: badgeRect, cornerWidth: badgeH / 2, cornerHeight: badgeH / 2, transform: nil)
    ctx.saveGState()
    ctx.addPath(badgePath)
    ctx.setFillColor(CGColor(red: 0.18, green: 0.30, blue: 0.62, alpha: 0.11))
    ctx.fillPath()
    ctx.addPath(badgePath)
    ctx.setStrokeColor(CGColor(red: 0.18, green: 0.30, blue: 0.62, alpha: 0.24))
    ctx.setLineWidth(1.0)
    ctx.strokePath()
    ctx.textMatrix = .identity
    ctx.textPosition = CGPoint(
        x: badgeRect.midX - badgeTextW / 2,
        y: badgeRect.midY - (bAsc - bDesc) / 2
    )
    CTLineDraw(badgeLine, ctx)
    ctx.restoreGState()

    // Subtitle
    drawCenteredText(
        "Mathematical symbols & inline LaTeX for macOS",
        font: NSFont.systemFont(ofSize: 12.5, weight: .regular),
        color: NSColor(calibratedRed: 0.27, green: 0.33, blue: 0.46, alpha: 0.88),
        centerX: canvasWidth / 2,
        centerYTopDown: 76,
        in: ctx
    )

    // 5. Subtle landing zones behind the two Finder icons (leaving clean space below for labels)
    let iconCenterYBottom = canvasHeight - iconCenterYTopDown
    let padSize: CGFloat = 134
    let padRadius: CGFloat = 26

    // Left soft card behind MathPicker.app
    let leftPad = CGRect(
        x: leftCenterX - padSize / 2,
        y: iconCenterYBottom - padSize / 2,
        width: padSize,
        height: padSize
    )
    let leftPath = CGPath(roundedRect: leftPad, cornerWidth: padRadius, cornerHeight: padRadius, transform: nil)
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -4),
        blur: 16,
        color: CGColor(red: 0.10, green: 0.15, blue: 0.32, alpha: 0.08)
    )
    ctx.addPath(leftPath)
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.66))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(leftPath)
    ctx.setStrokeColor(CGColor(red: 0.16, green: 0.26, blue: 0.56, alpha: 0.14))
    ctx.setLineWidth(1.0)
    ctx.strokePath()
    ctx.restoreGState()

    // Right dashed drop-target behind Applications
    let rightPad = CGRect(
        x: rightCenterX - padSize / 2,
        y: iconCenterYBottom - padSize / 2,
        width: padSize,
        height: padSize
    )
    let rightPath = CGPath(roundedRect: rightPad, cornerWidth: padRadius, cornerHeight: padRadius, transform: nil)
    ctx.saveGState()
    ctx.addPath(rightPath)
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.44))
    ctx.fillPath()
    ctx.addPath(rightPath)
    ctx.setStrokeColor(CGColor(red: 0.18, green: 0.30, blue: 0.62, alpha: 0.28))
    ctx.setLineWidth(1.5)
    ctx.setLineDash(phase: 0, lengths: [6, 5])
    ctx.strokePath()
    ctx.restoreGState()

    // 6. Clean modern directional drag-arrow in the center between the two pads
    let arrowStartX: CGFloat = 276
    let arrowEndX: CGFloat = 382
    let arrowY = iconCenterYBottom
    let headSize: CGFloat = 11

    // Gradient shaft
    ctx.saveGState()
    let shaftRect = CGRect(x: arrowStartX, y: arrowY - 1.5, width: arrowEndX - arrowStartX - 3, height: 3.0)
    let shaftPath = CGPath(roundedRect: shaftRect, cornerWidth: 1.5, cornerHeight: 1.5, transform: nil)
    ctx.addPath(shaftPath)
    ctx.clip()
    let arrowColors = [
        CGColor(red: 0.18, green: 0.30, blue: 0.62, alpha: 0.20),
        CGColor(red: 0.16, green: 0.27, blue: 0.58, alpha: 0.78),
    ] as CFArray
    if let arrowGrad = CGGradient(colorsSpace: cs, colors: arrowColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            arrowGrad,
            start: CGPoint(x: arrowStartX, y: arrowY),
            end: CGPoint(x: arrowEndX, y: arrowY),
            options: []
        )
    }
    ctx.restoreGState()

    // Crisp rounded chevron arrowhead
    ctx.saveGState()
    ctx.setStrokeColor(CGColor(red: 0.16, green: 0.27, blue: 0.58, alpha: 0.82))
    ctx.setLineWidth(3.0)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.move(to: CGPoint(x: arrowEndX - headSize, y: arrowY + headSize * 0.82))
    ctx.addLine(to: CGPoint(x: arrowEndX, y: arrowY))
    ctx.addLine(to: CGPoint(x: arrowEndX - headSize, y: arrowY - headSize * 0.82))
    ctx.strokePath()
    ctx.restoreGState()

    // 7. Bottom instruction footer
    drawCenteredText(
        "Drag MathPicker to Applications to install",
        font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
        color: NSColor(calibratedRed: 0.24, green: 0.30, blue: 0.44, alpha: 0.86),
        centerX: canvasWidth / 2,
        centerYTopDown: 378,
        in: ctx
    )

    // Subtle hairline top/bottom edge polish
    ctx.saveGState()
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.65))
    ctx.setLineWidth(1.0)
    ctx.move(to: CGPoint(x: 0, y: canvasHeight - 0.5))
    ctx.addLine(to: CGPoint(x: canvasWidth, y: canvasHeight - 0.5))
    ctx.strokePath()
    ctx.restoreGState()

    _ = fullRect
    NSGraphicsContext.restoreGraphicsState()

    guard let png = rep.representation(using: .png, properties: [:]) else {
        fatalError("Failed to encode PNG")
    }
    return png
}

try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
try renderBackground(scale: 1).write(to: outputDir.appendingPathComponent("background_1x.png"), options: .atomic)
try renderBackground(scale: 2).write(to: outputDir.appendingPathComponent("background_2x.png"), options: .atomic)
print("Generated 1x (660x420) and 2x (1320x840) DMG backgrounds in \(outputDir.path)")
