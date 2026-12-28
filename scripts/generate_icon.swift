#!/usr/bin/env swift
import AppKit
import CoreGraphics
import CoreText
import Foundation

guard CommandLine.arguments.count == 2 else {
    fputs("Usage: generate_icon.swift <output.icns>\n", stderr)
    exit(1)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])

func renderIcon(pixelSize: Int) -> Data {
    let size = CGFloat(pixelSize)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Failed to create CGContext")
    }

    ctx.interpolationQuality = .high
    ctx.setShouldAntialias(true)
    ctx.setAllowsAntialiasing(true)

    // macOS icon inset & continuous rounded rect (squircle-like radius ~22.5% of icon body)
    let inset = size * 0.085
    let bodyRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let cornerRadius = bodyRect.width * 0.225
    let bodyPath = CGPath(roundedRect: bodyRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Soft outer drop shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.018),
        blur: size * 0.045,
        color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.35)
    )
    ctx.addPath(bodyPath)
    ctx.setFillColor(CGColor(red: 0.11, green: 0.15, blue: 0.28, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    // Rich deep-indigo to slate gradient inside icon body
    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()

    let bgColors = [
        CGColor(red: 0.19, green: 0.29, blue: 0.58, alpha: 1.0),
        CGColor(red: 0.09, green: 0.13, blue: 0.27, alpha: 1.0),
    ] as CFArray
    if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            bgGradient,
            start: CGPoint(x: bodyRect.midX, y: bodyRect.maxY),
            end: CGPoint(x: bodyRect.midX, y: bodyRect.minY),
            options: []
        )
    }

    // Subtle top-left glass sheen
    let sheenColors = [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.24),
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.0),
    ] as CFArray
    if let sheen = CGGradient(colorsSpace: colorSpace, colors: sheenColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            sheen,
            startCenter: CGPoint(x: bodyRect.minX + bodyRect.width * 0.28, y: bodyRect.maxY - bodyRect.height * 0.18),
            startRadius: 0,
            endCenter: CGPoint(x: bodyRect.minX + bodyRect.width * 0.35, y: bodyRect.maxY - bodyRect.height * 0.35),
            endRadius: bodyRect.width * 0.78,
            options: []
        )
    }

    // Subtle inner rim highlight
    ctx.addPath(bodyPath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.22))
    ctx.setLineWidth(max(1.0, size * 0.014))
    ctx.strokePath()
    ctx.restoreGState()

    // Render crisp optically centered mathematical italic partial derivative "𝜕"
    let glyph = "\u{1D715}" // MATHEMATICAL ITALIC PARTIAL DIFFERENTIAL (LaTeX \partial)
    let fontSize = bodyRect.width * 0.72
    let baseFont: NSFont
    if let mathFont = NSFont(name: "STIXTwoMath-Regular", size: fontSize) {
        baseFont = mathFont
    } else if let fontURL = URL(string: "file:///System/Library/Fonts/Supplemental/STIXTwoMath.otf"),
              let descriptors = CTFontManagerCreateFontDescriptorsFromURL(fontURL as CFURL) as? [CTFontDescriptor],
              let firstDesc = descriptors.first {
        baseFont = CTFontCreateWithFontDescriptor(firstDesc, fontSize, nil) as NSFont
    } else {
        baseFont = NSFont(name: "TimesNewRomanPS-ItalicMT", size: fontSize)
            ?? NSFont.systemFont(ofSize: fontSize, weight: .regular)
    }

    let attrString = NSAttributedString(
        string: glyph,
        attributes: [
            .font: baseFont,
            .foregroundColor: NSColor.white,
        ]
    )
    let line = CTLineCreateWithAttributedString(attrString)
    let inkBounds = CTLineGetImageBounds(line, ctx)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.015),
        blur: size * 0.03,
        color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.34)
    )
    ctx.textMatrix = .identity
    ctx.textPosition = CGPoint(
        x: bodyRect.midX - inkBounds.midX,
        y: bodyRect.midY - inkBounds.midY
    )
    CTLineDraw(line, ctx)
    ctx.restoreGState()

    guard let cgImage = ctx.makeImage() else {
        fatalError("Failed to make CGImage")
    }
    let bitmap = NSBitmapImageRep(cgImage: cgImage)
    guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
        fatalError("Failed to encode PNG")
    }
    return pngData
}

// Standard Apple ICNS PNG chunk types covering 1x and 2x resolutions from 16px to 1024px.
let specs: [(String, Int)] = [
    ("icp4", 16),   // 16x16 @1x
    ("ic11", 32),   // 16x16 @2x
    ("icp5", 32),   // 32x32 @1x
    ("ic12", 64),   // 32x32 @2x
    ("ic07", 128),  // 128x128 @1x
    ("ic13", 256),  // 128x128 @2x
    ("ic08", 256),  // 256x256 @1x
    ("ic14", 512),  // 256x256 @2x
    ("ic09", 512),  // 512x512 @1x
    ("ic10", 1024), // 512x512 @2x
]

var renderedBySize: [Int: Data] = [:]
var body = Data()

for (chunkType, px) in specs {
    let png = renderedBySize[px] ?? {
        let data = renderIcon(pixelSize: px)
        renderedBySize[px] = data
        return data
    }()

    let typeBytes = Array(chunkType.utf8)
    precondition(typeBytes.count == 4)
    body.append(contentsOf: typeBytes)
    var chunkLength = UInt32(8 + png.count).bigEndian
    withUnsafeBytes(of: &chunkLength) { body.append(contentsOf: $0) }
    body.append(png)
}

var icns = Data("icns".utf8)
var totalLength = UInt32(8 + body.count).bigEndian
withUnsafeBytes(of: &totalLength) { icns.append(contentsOf: $0) }
icns.append(body)

try FileManager.default.createDirectory(
    at: outputURL.deletingLastPathComponent(),
    withIntermediateDirectories: true
)
try icns.write(to: outputURL, options: .atomic)
