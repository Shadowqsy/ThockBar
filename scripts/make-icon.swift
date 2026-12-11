// Renders the ThockBar app icon and builds Resources/AppIcon.icns.
// Usage: swift scripts/make-icon.swift
import AppKit

let size: CGFloat = 1024

func color(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func render() -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    // Background tile on Apple's macOS icon grid: 824pt rounded square, centered.
    let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
    ctx.saveGState()
    let drop = NSShadow(); drop.shadowColor = color(0x000000, 0.35); drop.shadowBlurRadius = 24; drop.shadowOffset = NSSize(width: 0, height: -10)
    drop.set()
    color(0x241833).setFill(); tilePath.fill()
    ctx.restoreGState()
    tilePath.addClip()
    NSGradient(colors: [color(0x4A3566), color(0x2A1D3D), color(0x17101F)], atLocations: [0, 0.55, 1],
               colorSpace: .sRGB)!.draw(in: tilePath, angle: -90)
    // Soft glow behind the keycap.
    NSGradient(colors: [color(0xFFE7B8, 0.28), color(0xFFE7B8, 0)])!
        .draw(fromCenter: NSPoint(x: 512, y: 470), radius: 0, toCenter: NSPoint(x: 512, y: 470), radius: 420, options: [])

    // "Thock" ripples spreading out under the key.
    for (i, r) in [(0, 270.0), (1, 318.0), (2, 366.0)] {
        let e = NSBezierPath(ovalIn: NSRect(x: 512 - r, y: 300 - r * 0.28, width: r * 2, height: r * 0.56))
        e.lineWidth = 10 - CGFloat(i) * 2.5
        color(0xFFE9C4, 0.30 - CGFloat(i) * 0.08).setStroke(); e.stroke()
    }

    // Keycap skirt (sides) with a shadow on the "desk".
    let skirt = NSRect(x: 262, y: 300, width: 500, height: 460)
    let skirtPath = NSBezierPath(roundedRect: skirt, xRadius: 96, yRadius: 96)
    ctx.saveGState()
    let keyShadow = NSShadow(); keyShadow.shadowColor = color(0x000000, 0.55); keyShadow.shadowBlurRadius = 40
    keyShadow.shadowOffset = NSSize(width: 0, height: -24); keyShadow.set()
    color(0xD8C29A).setFill(); skirtPath.fill()
    ctx.restoreGState()
    NSGradient(colors: [color(0xE9D6B0), color(0xC9AF83)])!.draw(in: skirtPath, angle: -90)

    // Keycap top surface, slightly dished.
    let top = NSRect(x: 322, y: 392, width: 380, height: 340)
    let topPath = NSBezierPath(roundedRect: top, xRadius: 70, yRadius: 70)
    NSGradient(colors: [color(0xFFF8E8), color(0xF6E6C4)])!.draw(in: topPath, angle: -90)
    ctx.saveGState()
    topPath.addClip()
    NSGradient(colors: [color(0xFFFFFF, 0), color(0xB89A68, 0.16)])!
        .draw(fromCenter: NSPoint(x: 512, y: 580), radius: 60, toCenter: NSPoint(x: 512, y: 562), radius: 260, options: [.drawsAfterEndingLocation])
    ctx.restoreGState()
    topPath.lineWidth = 3; color(0xFFFFFF, 0.7).setStroke(); topPath.stroke()

    // Homing bump, like the F/J keys.
    let bump = NSBezierPath(roundedRect: NSRect(x: 472, y: 448, width: 80, height: 14), xRadius: 7, yRadius: 7)
    color(0xC9AF83, 0.9).setFill(); bump.fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath)
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
let master = render()
let png = master.representation(using: .png, properties: [:])!
let masterURL = root.appendingPathComponent("Resources/AppIcon-1024.png")
try! png.write(to: masterURL)

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = base * scale
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        let out = iconset.appendingPathComponent(name)
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
        p.arguments = ["-z", "\(px)", "\(px)", masterURL.path, "--out", out.path]
        p.standardOutput = FileHandle.nullDevice; try! p.run(); p.waitUntilExit()
    }
}
let ic = Process(); ic.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
ic.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path]
try! ic.run(); ic.waitUntilExit()
print(ic.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns" : "iconutil failed")
