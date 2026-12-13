// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

// Renders the README screenshots: the front showing π, the back, and the front showing
// what the self-test ends on.
// The images are PNGs with a transparent background around the calculator's rounded case.
//
// This file is compiled together with the app's own sources, all but the app entry point:
//
//   swiftc -parse-as-library $(ls SN15C/*.swift | grep -v SN15CApp) \
//       Tools/make-screenshots.swift -o /tmp/make-screenshots && /tmp/make-screenshots Screenshots
import AppKit
import SwiftUI

@main
struct MakeScreenshots {
    @MainActor
    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            print("usage: make-screenshots <output folder>")
            exit(1)
        }
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        var calculator = Calculator()
        calculator.x = .number(.pi)
        calculator.places = 9
        let front = CalculatorView(model: CalculatorModel(calculator: calculator)).fixedSize()
        let size = try write(front, to: folder.appendingPathComponent("front.png"))

        // The back is drawn to fill whatever frame it is given, so give it the front's.
        let back = BackView().frame(width: size.width, height: size.height)
        try write(back, to: folder.appendingPathComponent("back.png"))

        // ON `×`: every segment and annunciator on the glass.
        var tested = Calculator()
        tested.selfTest = true
        let selfTest = CalculatorView(model: CalculatorModel(calculator: tested)).fixedSize()
        try write(selfTest, to: folder.appendingPathComponent("self-test.png"))
    }

    /// Renders a view at Retina scale and returns its size in points.
    @MainActor
    @discardableResult
    private static func write(_ view: some View, to url: URL) throws -> CGSize {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        renderer.isOpaque = false
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else {
            fatalError("Could not render \(url.lastPathComponent)")
        }
        try png.write(to: url)
        return CGSize(width: image.width / 2, height: image.height / 2)
    }
}
