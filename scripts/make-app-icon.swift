// Draws the Sheet Slicer app icon: a 3×3 grid of cells whose colours walk
// diagonally from purple to yellow, with the brightest cell framed.
//
// Usage: swift scripts/make-app-icon.swift SheetSlicer/Assets.xcassets/AppIcon.appiconset/AppIcon.png

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size: CGFloat = 1024
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32) -> CGColor {
    CGColor(
        colorSpace: colorSpace,
        components: [
            CGFloat((hex >> 16) & 0xFF) / 255,
            CGFloat((hex >> 8) & 0xFF) / 255,
            CGFloat(hex & 0xFF) / 255,
            1,
        ]
    )!
}

let context = CGContext(
    data: nil, width: Int(size), height: Int(size),
    bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
)!

// Work in top-left coordinates.
context.translateBy(x: 0, y: size)
context.scaleBy(x: 1, y: -1)

// Background: deep purple, slightly darker towards the bottom.
let background = CGGradient(
    colorsSpace: colorSpace,
    colors: [color(0x3A1F5C), color(0x1E1438)] as CFArray,
    locations: [0, 1]
)!
context.drawLinearGradient(background, start: .zero, end: CGPoint(x: 0, y: size), options: [])

// Sunrise walk, from the bottom-left corner to the top-right.
let sunrise: [UInt32] = [0x6B2D8F, 0xC0358A, 0xF0555E, 0xF98A4B, 0xF9C74F]
let cream: UInt32 = 0xFDF3D8

let cell: CGFloat = 188
let gap: CGFloat = 68
let inset = (size - cell * 3 - gap * 2) / 2

func cellRect(column: Int, row: Int) -> CGRect {
    CGRect(
        x: inset + CGFloat(column) * (cell + gap),
        y: inset + CGFloat(row) * (cell + gap),
        width: cell, height: cell
    )
}

for row in 0..<3 {
    for column in 0..<3 {
        let step = column + (2 - row)
        context.setFillColor(color(sunrise[step]))
        context.addPath(CGPath(roundedRect: cellRect(column: column, row: row), cornerWidth: 26, cornerHeight: 26, transform: nil))
        context.fillPath()
    }
}

// Frame around the picked cell (top-right).
let frame = cellRect(column: 2, row: 0).insetBy(dx: -50, dy: -50)
context.setStrokeColor(color(cream))
context.setLineWidth(28)
context.addPath(CGPath(roundedRect: frame, cornerWidth: 54, cornerHeight: 54, transform: nil))
context.strokePath()

let output = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png")
let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, context.makeImage()!, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("Could not write \(output.path)") }
print("Wrote \(output.path)")
