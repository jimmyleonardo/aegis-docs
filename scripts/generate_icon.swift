#!/usr/bin/env swift
import AppKit
import CoreGraphics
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
let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = nsCtx
let ctx = nsCtx.cgContext
let colorSpace = CGColorSpaceCreateDeviceRGB()

func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(colorSpace: colorSpace, components: [r, g, b, a])!
}

let rect = CGRect(x: 0, y: 0, width: size, height: size)
let squircleRect = rect.insetBy(dx: 76, dy: 76)
let cornerRadius: CGFloat = 200

// 1. Subtle outer drop shadow for macOS dock depth
ctx.saveGState()
let squirclePath = CGPath(roundedRect: squircleRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 36, color: rgba(0, 0, 0, 0.42))
ctx.addPath(squirclePath)
ctx.setFillColor(rgba(0.07, 0.07, 0.12, 1.0))
ctx.fillPath()
ctx.restoreGState()

// Clip everything inside the squircle
ctx.saveGState()
ctx.addPath(squirclePath)
ctx.clip()

// 2. Deep Midnight Obsidian Base Gradient
let baseGrad = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        rgba(0.09, 0.08, 0.16, 1.0),
        rgba(0.05, 0.05, 0.10, 1.0)
    ] as CFArray,
    locations: [0.0, 1.0]
)!
ctx.drawLinearGradient(
    baseGrad,
    start: CGPoint(x: squircleRect.minX, y: squircleRect.maxY),
    end: CGPoint(x: squircleRect.maxX, y: squircleRect.minY),
    options: []
)

// 3. Ambient Aurora Glows (Obsidian Violet top-left + Electric Cyan bottom-right)
let violetGlow = CGGradient(
    colorsSpace: colorSpace,
    colors: [rgba(0.55, 0.34, 1.0, 0.55), rgba(0.45, 0.25, 0.95, 0.0)] as CFArray,
    locations: [0.0, 1.0]
)!
ctx.drawRadialGradient(
    violetGlow,
    startCenter: CGPoint(x: 340, y: 740),
    startRadius: 20,
    endCenter: CGPoint(x: 340, y: 740),
    endRadius: 520,
    options: []
)

let cyanGlow = CGGradient(
    colorsSpace: colorSpace,
    colors: [rgba(0.18, 0.78, 0.96, 0.42), rgba(0.18, 0.78, 0.96, 0.0)] as CFArray,
    locations: [0.0, 1.0]
)!
ctx.drawRadialGradient(
    cyanGlow,
    startCenter: CGPoint(x: 740, y: 260),
    startRadius: 20,
    endCenter: CGPoint(x: 740, y: 260),
    endRadius: 480,
    options: []
)

// 4. Subtle Micro-Grid Dots in Background
ctx.setFillColor(rgba(1, 1, 1, 0.045))
for gx in stride(from: 140, to: 900, by: 48) {
    for gy in stride(from: 140, to: 900, by: 48) {
        ctx.fillEllipse(in: CGRect(x: CGFloat(gx) - 2, y: CGFloat(gy) - 2, width: 4, height: 4))
    }
}

// 5. Central Modern Faceted Crystal / Aegis Hexagon Emblem
let cx: CGFloat = 512
let cy: CGFloat = 512
let hexR: CGFloat = 290

func hexPoint(_ index: Int, radius: CGFloat) -> CGPoint {
    let angle = (CGFloat(index) * .pi / 3.0) + (.pi / 2.0) // flat vertical point at top
    return CGPoint(x: cx + cos(angle) * radius, y: cy + sin(angle) * radius)
}

let pts = (0..<6).map { hexPoint($0, radius: hexR) }
let centerPt = CGPoint(x: cx, y: cy + 12)

// Outer crystal drop shadow
ctx.saveGState()
let hexPath = CGMutablePath()
hexPath.move(to: pts[0])
for i in 1..<6 { hexPath.addLine(to: pts[i]) }
hexPath.closeSubpath()
ctx.setShadow(offset: CGSize(width: 0, height: -22), blur: 42, color: rgba(0.02, 0.01, 0.08, 0.65))
ctx.addPath(hexPath)
ctx.setFillColor(rgba(0.32, 0.22, 0.68, 0.95))
ctx.fillPath()
ctx.restoreGState()

// Facet 1 (Top-Left Lit Violet Facet)
func drawFacet(_ vertices: [CGPoint], c1: CGColor, c2: CGColor, start: CGPoint, end: CGPoint) {
    ctx.saveGState()
    let p = CGMutablePath()
    p.move(to: vertices[0])
    for v in vertices.dropFirst() { p.addLine(to: v) }
    p.closeSubpath()
    ctx.addPath(p)
    ctx.clip()
    let g = CGGradient(colorsSpace: colorSpace, colors: [c1, c2] as CFArray, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(g, start: start, end: end, options: [])
    ctx.restoreGState()
}

// Top-left facet (bright lavender-violet)
drawFacet(
    [pts[0], pts[1], centerPt],
    c1: rgba(0.76, 0.64, 1.0, 0.95),
    c2: rgba(0.48, 0.34, 0.94, 0.95),
    start: pts[0],
    end: centerPt
)
// Top-right facet (vibrant indigo-cyan)
drawFacet(
    [pts[0], pts[5], centerPt],
    c1: rgba(0.56, 0.44, 1.0, 0.96),
    c2: rgba(0.24, 0.62, 0.98, 0.96),
    start: pts[0],
    end: pts[5]
)
// Left-lower facet (deep royal purple)
drawFacet(
    [pts[1], pts[2], centerPt],
    c1: rgba(0.36, 0.22, 0.78, 0.96),
    c2: rgba(0.20, 0.14, 0.48, 0.96),
    start: pts[1],
    end: pts[2]
)
// Bottom-left facet (midnight violet)
drawFacet(
    [pts[2], pts[3], centerPt],
    c1: rgba(0.24, 0.16, 0.56, 0.96),
    c2: rgba(0.14, 0.10, 0.36, 0.96),
    start: centerPt,
    end: pts[3]
)
// Bottom-right facet (teal-indigo)
drawFacet(
    [pts[3], pts[4], centerPt],
    c1: rgba(0.16, 0.40, 0.76, 0.96),
    c2: rgba(0.10, 0.22, 0.48, 0.96),
    start: pts[4],
    end: pts[3]
)
// Right-mid facet (electric cyan-violet)
drawFacet(
    [pts[4], pts[5], centerPt],
    c1: rgba(0.26, 0.74, 0.96, 0.95),
    c2: rgba(0.20, 0.36, 0.82, 0.95),
    start: pts[5],
    end: pts[4]
)

// Crisp specular inner facet ridges
ctx.saveGState()
ctx.setStrokeColor(rgba(1, 1, 1, 0.22))
ctx.setLineWidth(3.5)
for pt in pts {
    ctx.move(to: centerPt)
    ctx.addLine(to: pt)
}
ctx.strokePath()

// Outer crystal rim highlight
ctx.addPath(hexPath)
ctx.setStrokeColor(rgba(1, 1, 1, 0.42))
ctx.setLineWidth(5)
ctx.strokePath()
ctx.restoreGState()

// 6. Glowing Knowledge Graph Constellation Inside Crystal
let nodes: [(CGPoint, CGFloat)] = [
    (CGPoint(x: 512, y: 524), 24), // Central Hub
    (CGPoint(x: 404, y: 618), 16), // Top-Left Cluster
    (CGPoint(x: 622, y: 604), 17), // Top-Right Cluster
    (CGPoint(x: 388, y: 426), 15), // Bottom-Left Cluster
    (CGPoint(x: 632, y: 418), 16), // Bottom-Right Cluster
    (CGPoint(x: 512, y: 344), 14)  // Bottom Node
]

let edges: [(Int, Int)] = [
    (0, 1), (0, 2), (0, 3), (0, 4), (0, 5),
    (1, 2), (1, 3), (2, 4), (3, 5), (4, 5)
]

// Luminous edge lines
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 14, color: rgba(0.65, 0.85, 1.0, 0.75))
ctx.setStrokeColor(rgba(1, 1, 1, 0.72))
ctx.setLineWidth(6.5)
ctx.setLineCap(.round)
for (a, b) in edges {
    ctx.move(to: nodes[a].0)
    ctx.addLine(to: nodes[b].0)
}
ctx.strokePath()
ctx.restoreGState()

// Glowing white constellation nodes
for (pt, r) in nodes {
    // Halo
    let haloGrad = CGGradient(
        colorsSpace: colorSpace,
        colors: [rgba(1, 1, 1, 0.65), rgba(0.65, 0.85, 1.0, 0.0)] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawRadialGradient(haloGrad, startCenter: pt, startRadius: r * 0.4, endCenter: pt, endRadius: r * 2.5, options: [])

    // Core dot
    ctx.setFillColor(rgba(1, 1, 1, 1.0))
    ctx.fillEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
}

// 7. Glass Rim Inner Border on Squircle
ctx.addPath(squirclePath)
ctx.setStrokeColor(rgba(1, 1, 1, 0.16))
ctx.setLineWidth(8)
ctx.strokePath()

ctx.restoreGState() // End squircle clip

NSGraphicsContext.restoreGraphicsState()

if let pngData = rep.representation(using: .png, properties: [:]) {
    try pngData.write(to: URL(fileURLWithPath: outPath))
}
