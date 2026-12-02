#!/usr/bin/env swift
import AppKit
import CoreGraphics

let outputDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let iconsetURL = URL(fileURLWithPath: outputDir).appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconsetURL)
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

func renderIcon(size: Int) -> Data? {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    guard let ctx = NSGraphicsContext.current?.cgContext else { return nil }

    let s = CGFloat(size)
    let rect = CGRect(x: 0, y: 0, width: s, height: s)
    let inset = s * 0.08
    let cardRect = rect.insetBy(dx: inset, dy: inset)
    let radius = s * 0.22

    // Rounded squircle background with deep PlayStation night gradient
    let path = CGPath(roundedRect: cardRect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()

    let colors = [
        NSColor(red: 0.05, green: 0.09, blue: 0.20, alpha: 1.0).cgColor,
        NSColor(red: 0.04, green: 0.22, blue: 0.56, alpha: 1.0).cgColor,
        NSColor(red: 0.00, green: 0.45, blue: 0.95, alpha: 1.0).cgColor
    ] as CFArray
    let space = CGColorSpaceCreateDeviceRGB()
    if let grad = CGGradient(colorsSpace: space, colors: colors, locations: [0.0, 0.58, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: 0, y: s),
            end: CGPoint(x: s, y: 0),
            options: []
        )
    }

    // Subtle glowing lightbar accent at top
    let glowColors = [
        NSColor(red: 0.15, green: 0.85, blue: 1.0, alpha: 0.45).cgColor,
        NSColor(red: 0.15, green: 0.85, blue: 1.0, alpha: 0.0).cgColor
    ] as CFArray
    if let glow = CGGradient(colorsSpace: space, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: s * 0.5, y: s * 0.72),
            startRadius: 0,
            endCenter: CGPoint(x: s * 0.5, y: s * 0.72),
            endRadius: s * 0.42,
            options: []
        )
    }

    // Draw SF Symbol gamecontroller.fill centered
    let symConfig = NSImage.SymbolConfiguration(pointSize: s * 0.44, weight: .semibold)
    if let sym = NSImage(systemSymbolName: "gamecontroller.fill", accessibilityDescription: nil)?
        .withSymbolConfiguration(symConfig) {
        let tinted = NSImage(size: sym.size)
        tinted.lockFocus()
        NSColor.white.set()
        let symBounds = NSRect(origin: .zero, size: sym.size)
        sym.draw(in: symBounds)
        symBounds.fill(using: .sourceAtop)
        tinted.unlockFocus()

        let drawRect = NSRect(
            x: (s - sym.size.width) / 2.0,
            y: (s - sym.size.height) / 2.0 + s * 0.05,
            width: sym.size.width,
            height: sym.size.height
        )
        tinted.draw(in: drawRect)
    }

    // Haptic waveform bar beneath controller
    let barCount = 9
    let heights: [CGFloat] = [0.22, 0.42, 0.68, 0.92, 1.0, 0.92, 0.68, 0.42, 0.22]
    let totalW = s * 0.50
    let barW = totalW / CGFloat(barCount * 2 - 1)
    let startX = (s - totalW) / 2.0
    let baseY = s * 0.21
    let maxBarH = s * 0.11

    ctx.setFillColor(NSColor(red: 0.35, green: 0.92, blue: 1.0, alpha: 0.95).cgColor)
    for i in 0..<barCount {
        let h = maxBarH * heights[i]
        let barRect = CGRect(
            x: startX + CGFloat(i * 2) * barW,
            y: baseY - h / 2.0,
            width: barW,
            height: h
        )
        let bp = CGPath(roundedRect: barRect, cornerWidth: barW / 2, cornerHeight: barW / 2, transform: nil)
        ctx.addPath(bp)
        ctx.fillPath()
    }

    ctx.restoreGState()

    // Crisp rim highlight
    ctx.addPath(path)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.22).cgColor)
    ctx.setLineWidth(max(1.0, s * 0.012))
    ctx.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, px) in specs {
    if let data = renderIcon(size: px) {
        try data.write(to: iconsetURL.appendingPathComponent(name))
    }
}
print("Generated iconset at \(iconsetURL.path)")
