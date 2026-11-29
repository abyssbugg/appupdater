// make-icons.swift — generates AppUpdater's icon set (app icon .icns + menu-bar
// template PNG) from ONE glyph so the two visibly match:
//
//   App icon   — macOS Big Sur+ squircle (corner radius 22.37%), blue vertical
//                gradient, the update glyph in white.
//   Menu bar   — the SAME glyph alone, monochrome black on transparency,
//                shipped as a template image (macOS tints it per appearance).
//
// The glyph is SF Symbol "arrow.triangle.2.circlepath" — the exact symbol the
// menu bar already used, so the app icon, menu bar, and any symbol references
// stay one visual family.
//
// Usage:  swift Scripts/make-icons.swift
// Output: Resources/AppIcon.icns, Resources/MenuBarIcon.png
//         (the intermediate .iconset dir is removed after a successful build)
//
// AppKit-only; no external dependencies.

import AppKit

// MARK: - Palette + geometry (single source of truth for both renderings)

let gradientTop = NSColor(red: 0.20, green: 0.55, blue: 1.00, alpha: 1)
let gradientBottom = NSColor(red: 0.02, green: 0.42, blue: 0.85, alpha: 1)
let glyphSymbolName = "arrow.triangle.2.circlepath"
/// Glyph width relative to the canvas (squircle) / the point box (menu bar).
let appGlyphRatio: CGFloat = 0.58
let menuBarPointSize: CGFloat = 28 // 36 px canvas @2x of an 18 pt menu-bar slot

// MARK: - Rendering helpers

/// Renders `draw` into an exact pixel-sized RGBA bitmap (1× context, so
/// coordinates are pixels) and returns PNG bytes.
func renderPNG(pixels: Int, _ draw: (CGFloat) throws -> Void) throws -> Data {
    let size = CGFloat(pixels)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    guard let rep else {
        throw NSError(domain: "make-icons", code: 1,
                      userInfo: [NSLocalizedDescriptionKey: "bitmap rep allocation failed for \(pixels)px"])
    }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    guard let context = NSGraphicsContext(bitmapImageRep: rep) else {
        throw NSError(domain: "make-icons", code: 2,
                      userInfo: [NSLocalizedDescriptionKey: "graphics context failed for \(pixels)px"])
    }
    NSGraphicsContext.current = context
    try draw(size)
    guard let png = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "make-icons", code: 3,
                      userInfo: [NSLocalizedDescriptionKey: "PNG encoding failed for \(pixels)px"])
    }
    return png
}

/// The glyph as an untinted (template-mask) image at `pointSize`.
func glyph(pointSize: CGFloat, weight: NSFont.Weight) throws -> NSImage {
    guard let symbol = NSImage(systemSymbolName: glyphSymbolName, accessibilityDescription: nil) else {
        throw NSError(domain: "make-icons", code: 4,
                      userInfo: [NSLocalizedDescriptionKey: "symbol \(glyphSymbolName) unavailable"])
    }
    let configured = symbol.withSymbolConfiguration(
        NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight))
    guard let configured else {
        throw NSError(domain: "make-icons", code: 5,
                      userInfo: [NSLocalizedDescriptionKey: "symbol configuration failed"])
    }
    configured.isTemplate = true
    return configured
}

/// Tints the template glyph to `color`, preserving alpha (sourceAtop over the
/// glyph's own pixels). Returns the tinted image at the glyph's native size.
func tinted(_ glyphImage: NSImage, color: NSColor) -> NSImage {
    let size = glyphImage.size
    let tinted = NSImage(size: size, flipped: false) { rect in
        glyphImage.draw(in: rect)
        color.set()
        rect.fill(using: .sourceAtop)
        return true
    }
    return tinted
}

// MARK: - App icon (squircle + gradient + white glyph)

func drawAppIcon(px: Int) throws -> Data {
    try renderPNG(pixels: px) { size in
        let rect = NSRect(x: 0, y: 0, width: size, height: size)
        let squircle = NSBezierPath(roundedRect: rect, xRadius: size * 0.2237, yRadius: size * 0.2237)
        squircle.addClip()

        let gradient = NSGradient(colors: [gradientTop, gradientBottom])
        gradient?.draw(in: squircle, angle: -90)

        let glyphImage = try glyph(pointSize: size * appGlyphRatio, weight: .bold)
        let white = tinted(glyphImage, color: .white)
        let targetWidth = size * appGlyphRatio
        let aspect = white.size.height / max(white.size.width, 1)
        let targetHeight = targetWidth * aspect
        let drawRect = NSRect(
            x: (size - targetWidth) / 2, y: (size - targetHeight) / 2,
            width: targetWidth, height: targetHeight)
        white.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1)
    }
}

// MARK: - Menu bar icon (glyph only, black, template-friendly alpha)

func drawMenuBarIcon(px: Int) throws -> Data {
    try renderPNG(pixels: px) { size in
        let glyphImage = try glyph(pointSize: size * (menuBarPointSize / 36), weight: .semibold)
        let black = tinted(glyphImage, color: .black)
        // Fill ~88% of the canvas; the menu bar adds its own optical padding.
        let targetWidth = size * 0.88
        let aspect = black.size.height / max(black.size.width, 1)
        let targetHeight = targetWidth * aspect
        let drawRect = NSRect(
            x: (size - targetWidth) / 2, y: (size - targetHeight) / 2,
            width: targetWidth, height: targetHeight)
        black.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1)
    }
}

// MARK: - Assembly

let fileManager = FileManager.default
let scriptDir = URL(fileURLWithPath: (#filePath as NSString).deletingLastPathComponent)
let resourcesDir = scriptDir.deletingLastPathComponent().appendingPathComponent("Resources", isDirectory: true)
let iconsetDir = resourcesDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)

try fileManager.createDirectory(at: resourcesDir, withIntermediateDirectories: true)
try fileManager.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

// Every .icns slot (16→1024). One draw call per slot — never scale a smaller
// render up.
let slots: [(name: String, px: Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
]

for slot in slots {
    let data = try drawAppIcon(px: slot.px)
    try data.write(to: iconsetDir.appendingPathComponent(slot.name))
    print("  \(slot.name) (\(slot.px)px)")
}

// iconutil → icns (fail loudly; a partial icns must not ship).
let icnsURL = resourcesDir.appendingPathComponent("AppIcon.icns")
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetDir.path, "-o", icnsURL.path]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else {
    throw NSError(domain: "make-icons", code: 6,
                  userInfo: [NSLocalizedDescriptionKey: "iconutil failed (exit \(process.terminationStatus))"])
}
try fileManager.removeItem(at: iconsetDir) // intermediate gone; regenerate anytime

// Menu bar template PNG: 36 px (@2x of the 18 pt slot). The app sets
// isTemplate + size 18×18 at load.
let menuBarData = try drawMenuBarIcon(px: 36)
let menuBarURL = resourcesDir.appendingPathComponent("MenuBarIcon.png")
try menuBarData.write(to: menuBarURL)

print("Assembled: \(icnsURL.path)")
print("Assembled: \(menuBarURL.path)")
