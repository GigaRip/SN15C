// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

// Renders the SN-15C app icon: the calculator's badge on a black tile.
//
//   swift Tools/make-icon.swift SN15C/Assets.xcassets/AppIcon.appiconset
//
// Writes a 1024-pixel master and the sizes macOS asks for into that folder.
import AppKit
import SwiftUI

struct IconView: View {
    private static let panel = LinearGradient(
        colors: [Color(white: 0.60), Color(white: 0.90), Color(white: 0.72), Color(white: 0.86)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    private static let lettering = LinearGradient(
        colors: [Color(white: 0.98), Color(white: 0.70)], startPoint: .top, endPoint: .bottom)
    private static let ink = Color(white: 0.07)

    /// Black border between the tile's edge and the silver panels.
    private static let margin: CGFloat = 108
    /// The panels were drawn for a 700-point square; this fits them inside the margin.
    private static let scale = (824 - 2 * margin) / 700

    var body: some View {
        let s = Self.scale
        return VStack(spacing: 36 * s) {
            ZStack {
                RoundedRectangle(cornerRadius: 50 * s).fill(Self.panel)
                Circle().fill(Self.ink).padding(24 * s)
                Text("sn")
                    .font(.custom("HelveticaNeue-BoldItalic", size: 250 * s))
                    .foregroundStyle(Self.lettering)
                    .offset(y: -18 * s)
            }
            .frame(height: 403 * s)
            ZStack {
                RoundedRectangle(cornerRadius: 50 * s).fill(Self.panel)
                Text("15C")
                    .font(.system(size: 200 * s, weight: .black).width(.expanded))
                    .foregroundStyle(Self.ink)
            }
            .frame(height: 261 * s)
        }
        .padding(Self.margin)
        .frame(width: 824, height: 824)
        .background(
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.13), Color(white: 0.03)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [Color(white: 0.38), Color(white: 0.05)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 4))
        // macOS icons leave a margin around the tile.
        .frame(width: 1024, height: 1024)
    }
}

@MainActor
func writeIcons(to folder: URL) throws {
    let renderer = ImageRenderer(content: IconView())
    renderer.scale = 1
    guard let master = renderer.cgImage else { fatalError("Could not render the icon") }

    var images: [[String: String]] = []
    for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
        let pixels = points * scale
        let context = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.interpolationQuality = .high
        context.draw(master, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
        try png.write(to: folder.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
    let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
    let json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    try json.write(to: folder.appendingPathComponent("Contents.json"))
}

guard CommandLine.arguments.count == 2 else {
    print("usage: swift make-icon.swift <AppIcon.appiconset folder>")
    exit(1)
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
try MainActor.assumeIsolated { try writeIcons(to: folder) }
