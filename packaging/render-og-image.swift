#!/usr/bin/env swift
// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------
//
// Renders the 1200 × 630 social share card for sn15c.com: the name and tagline beside
// a picture of the calculator.
//
// Usage: packaging/render-og-image.swift <screenshot-front.png> <output.png>

import AppKit

let arguments = CommandLine.arguments
guard arguments.count == 3, let calculator = NSImage(contentsOfFile: arguments[1]) else {
	FileHandle.standardError.write(Data("usage: render-og-image.swift <screenshot-front.png> <output.png>\n".utf8))
	exit(1)
}

let size = NSSize(width: 1200, height: 630)
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSGraphicsContext.current?.imageInterpolation = .high

NSColor.white.setFill()
NSRect(origin: .zero, size: size).fill()

// The calculator takes the right two thirds, as large as the card allows, with a soft
// shadow following its rounded corners.
let calculatorWidth: CGFloat = 770
let calculatorHeight = calculatorWidth * calculator.size.height / calculator.size.width
let calculatorRect = NSRect(x: size.width - calculatorWidth - 44, y: (size.height - calculatorHeight) / 2,
                            width: calculatorWidth, height: calculatorHeight)
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
shadow.shadowOffset = NSSize(width: 0, height: -12)
shadow.shadowBlurRadius = 30
shadow.set()
calculator.draw(in: calculatorRect)
NSGraphicsContext.restoreGraphicsState()

let ink = NSColor(srgbRed: 0x18 / 255, green: 0x18 / 255, blue: 0x1B / 255, alpha: 1)
let muted = NSColor(srgbRed: 0x71 / 255, green: 0x71 / 255, blue: 0x7A / 255, alpha: 1)
let title = NSAttributedString(string: "SN-15C", attributes: [
	.font: NSFont.systemFont(ofSize: 70, weight: .bold),
	.foregroundColor: ink,
	.kern: -1.2,
])
title.draw(at: NSPoint(x: 52, y: 322))
let tagline = NSAttributedString(string: "Advanced scientific\ncalculator for macOS.", attributes: [
	.font: NSFont.systemFont(ofSize: 30, weight: .regular),
	.foregroundColor: muted,
])
tagline.draw(in: NSRect(x: 55, y: 222, width: 330, height: 84))

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: arguments[2]))
