#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count > 1 else {
    fputs("Usage: generate_icon.swift <output_png_path>\n", stderr)
    exit(1)
}
let outPath = CommandLine.arguments[1]
let size: CGFloat = 1024

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(size),
    pixelsHigh: Int(size),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

let rect = NSRect(x: 0, y: 0, width: size, height: size)
let insetRect = rect.insetBy(dx: 72, dy: 72)

// Rounded macOS squircle background
let bgPath = NSBezierPath(roundedRect: insetRect, xRadius: 205, yRadius: 205)
let gradient = NSGradient(colors: [
    NSColor(calibratedRed: 0.16, green: 0.12, blue: 0.42, alpha: 1.0),
    NSColor(calibratedRed: 0.36, green: 0.22, blue: 0.72, alpha: 1.0),
    NSColor(calibratedRed: 0.12, green: 0.44, blue: 0.78, alpha: 1.0)
])!
gradient.draw(in: bgPath, angle: -45)

// Subtle top glass sheen
let sheenRect = NSRect(x: insetRect.minX, y: insetRect.midY, width: insetRect.width, height: insetRect.height / 2)
let sheenPath = NSBezierPath(roundedRect: sheenRect, xRadius: 205, yRadius: 205)
NSColor.white.withAlphaComponent(0.08).setFill()
sheenPath.fill()

// Subtle border
NSColor.white.withAlphaComponent(0.22).setStroke()
bgPath.lineWidth = 10
bgPath.stroke()

// Draw SF Symbol shield + book composition
let config = NSImage.SymbolConfiguration(pointSize: 470, weight: .semibold)
if let shieldImg = NSImage(systemSymbolName: "shield.lefthalf.filled", accessibilityDescription: nil)?.withSymbolConfiguration(config) {
    let tinted = NSImage(size: shieldImg.size, flipped: false) { drawRect in
        shieldImg.draw(in: drawRect)
        NSColor.white.withAlphaComponent(0.22).set()
        drawRect.fill(using: .sourceAtop)
        return true
    }
    let sRect = NSRect(
        x: (size - tinted.size.width) / 2,
        y: (size - tinted.size.height) / 2,
        width: tinted.size.width,
        height: tinted.size.height
    )
    tinted.draw(in: sRect)
}

let bookConfig = NSImage.SymbolConfiguration(pointSize: 330, weight: .bold)
if let bookImg = NSImage(systemSymbolName: "books.vertical.fill", accessibilityDescription: nil)?.withSymbolConfiguration(bookConfig) {
    let tinted = NSImage(size: bookImg.size, flipped: false) { drawRect in
        bookImg.draw(in: drawRect)
        NSColor.white.set()
        drawRect.fill(using: .sourceAtop)
        return true
    }
    let bRect = NSRect(
        x: (size - tinted.size.width) / 2,
        y: (size - tinted.size.height) / 2 + 12,
        width: tinted.size.width,
        height: tinted.size.height
    )
    tinted.draw(in: bRect)
}

NSGraphicsContext.restoreGraphicsState()

if let pngData = rep.representation(using: .png, properties: [:]) {
    try pngData.write(to: URL(fileURLWithPath: outPath))
}
