// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import SwiftUI

/// Voyager-series LCD: a sign position and ten seven-segment digits, each
/// followed by a decimal point and comma tail, over a row of annunciators.
///
/// Geometry is in millimetres, taken from the dimensions on the display's
/// engineering drawing (Kinpo BF12A), and scaled to the view at draw time.
struct LCDView: View {
    let lcd: LCD

    private enum Metric {
        /// Visible glass. The bezel shows more of it than the drawing's 57.06 × 12.50 active area.
        /// Measured on a photograph of an HP-16C showing its self-test, there are 6.4 mm to the
        /// left of the first digit, 3.9 mm to the right of the last, and more below the digits
        /// than above them.
        static let viewWidth: CGFloat = 62.20
        static let viewHeight: CGFloat = 13.63
        /// Left edge of the first digit, and the top of the digit row. The row sits above the
        /// middle of the glass, as photographs of the original show, with the annunciators below.
        static let firstDigitX: CGFloat = 6.40
        static let digitTop: CGFloat = 3.24
        static let pitch: CGFloat = 5.40
        /// Digit bounding box including the lean.
        static let digitWidth: CGFloat = 3.28
        static let digitHeight: CGFloat = 5.05
        static let stroke: CGFloat = 0.80
        static let gap: CGFloat = 0.13
        /// Digits lean 5° to the right.
        static let slant: CGFloat = 0.0875
        /// Decimal point: a 0.95 mm square just right of the digit, sitting above the baseline.
        static let pointX: CGFloat = 3.50
        static let pointSize: CGFloat = 0.95
        static let pointLift: CGFloat = 0.38
        /// The comma tail hangs this far below the digit baseline.
        static let tailDrop: CGFloat = 0.92
        static let annunciatorBaseline: CGFloat = 11.19
        static let annunciatorSize: CGFloat = 2.0
        static let shadowOffset: CGFloat = 0.16
    }

    static let aspectRatio = Metric.viewWidth / Metric.viewHeight

    private static let ink = Color(red: 0.11, green: 0.12, blue: 0.11)
    private static let shadow = Color(red: 0.36, green: 0.40, blue: 0.34).opacity(0.8)
    private static let glass = LinearGradient(
        colors: [
            Color(red: 0.50, green: 0.54, blue: 0.48),
            Color(red: 0.54, green: 0.58, blue: 0.52),
            Color(red: 0.55, green: 0.59, blue: 0.53),
        ],
        startPoint: .top, endPoint: .bottom)

    // Segments: a top, b upper-right, c lower-right, d bottom, e lower-left, f upper-left, g middle.
    private static let segments: [Character: String] = [
        "0": "abcdef", "1": "bc", "2": "abdeg", "3": "abcdg", "4": "bcfg",
        "5": "acdfg", "6": "acdefg", "7": "abc", "8": "abcdefg", "9": "abcdfg",
        "A": "abcefg", "b": "cdefg", "C": "adef", "d": "bcdeg", "E": "adefg",
        "F": "aefg", "h": "cefg", "o": "cdeg", "r": "eg", "P": "abefg", "-": "g",
        // "running" is spelled with letters raised into the top half of each position.
        "R": "af", "u": "bfg", "U": "cde", "H": "bcefg", "L": "def", "n": "abf", "i": "b", "g": "abcdfg",
    ]

    /// Annunciator labels with their left edge in millimetres from the first digit.
    private var annunciators: [(label: String, on: Bool, x: CGFloat)] {
        [
            ("USER", lcd.user, 2.2), ("f", lcd.f, 11.05), ("g", lcd.g, 14.45),
            ("BEGIN", lcd.begin, 17.9), ("G", lcd.grad, 28.25),
            ("RAD", lcd.rad || lcd.grad, 29.9), ("D.MY", lcd.dmy, 35.25), ("C", lcd.complex, 43.15), ("PRGM", lcd.prgm, 47.15),
        ]
    }

    var body: some View {
        Canvas { context, size in
            let scale = size.width / Metric.viewWidth
            let toView = CGAffineTransform(scaleX: scale, y: scale)

            var lit = Path()
            for (index, cell) in lcd.cells.enumerated() {
                if index == 0 {
                    if cell.char == "-" { lit.addPath(Self.signBar) }
                    continue
                }
                let origin = CGAffineTransform(
                    translationX: Metric.firstDigitX + CGFloat(index - 1) * Metric.pitch, y: Metric.digitTop)
                for name in Self.segments[cell.char] ?? "" {
                    if let shape = Self.segmentShapes[name] { lit.addPath(shape, transform: origin) }
                }
                if cell.dot || cell.comma { lit.addPath(Self.pointShape, transform: origin) }
                if cell.comma { lit.addPath(Self.tailShape, transform: origin) }
            }

            let offset = Metric.shadowOffset * scale
            context.fill(
                lit.applying(toView).offsetBy(dx: offset, dy: offset), with: .color(Self.shadow))
            context.fill(lit.applying(toView), with: .color(Self.ink))

            let font = Font.custom("HelveticaNeue-Medium", size: Metric.annunciatorSize * scale)
            for annunciator in annunciators where annunciator.on {
                let point = CGPoint(
                    x: (Metric.firstDigitX + annunciator.x) * scale,
                    y: Metric.annunciatorBaseline * scale)
                let label = context.resolve(Text(annunciator.label).font(font).foregroundStyle(Self.ink))
                let baseline = label.firstBaseline(in: size)
                context.draw(label, at: CGPoint(x: point.x, y: point.y - baseline), anchor: .topLeading)
            }
        }
        .background(Self.glass)
        .aspectRatio(Self.aspectRatio, contentMode: .fit)
    }

    // MARK: - Shapes (millimetres, relative to the digit's top-left corner)

    /// The seven segments, mitred where they meet, separated by the drawing's 0.13 mm gap, and slanted.
    private static let segmentShapes: [Character: Path] = {
        let t = Metric.stroke
        let h = Metric.digitHeight
        let w = Metric.digitWidth - h * Metric.slant  // upright width before the lean
        let m = h / 2
        let tip = t * 0.15  // how far the middle bar's points stop short of the outer edges

        let outlines: [Character: [CGPoint]] = [
            "a": [CGPoint(x: 0, y: 0), CGPoint(x: w, y: 0), CGPoint(x: w - t, y: t), CGPoint(x: t, y: t)],
            "b": [CGPoint(x: w, y: 0), CGPoint(x: w, y: m), CGPoint(x: w - t, y: m - t / 2), CGPoint(x: w - t, y: t)],
            "c": [CGPoint(x: w, y: m), CGPoint(x: w, y: h), CGPoint(x: w - t, y: h - t), CGPoint(x: w - t, y: m + t / 2)],
            "d": [CGPoint(x: t, y: h - t), CGPoint(x: w - t, y: h - t), CGPoint(x: w, y: h), CGPoint(x: 0, y: h)],
            "e": [CGPoint(x: 0, y: m), CGPoint(x: t, y: m + t / 2), CGPoint(x: t, y: h - t), CGPoint(x: 0, y: h)],
            "f": [CGPoint(x: 0, y: 0), CGPoint(x: t, y: t), CGPoint(x: t, y: m - t / 2), CGPoint(x: 0, y: m)],
            "g": [
                CGPoint(x: tip, y: m), CGPoint(x: t, y: m - t / 2), CGPoint(x: w - t, y: m - t / 2),
                CGPoint(x: w - tip, y: m), CGPoint(x: w - t, y: m + t / 2), CGPoint(x: t, y: m + t / 2),
            ],
        ]
        return outlines.mapValues { polygon(slanted(inset($0, by: Metric.gap / 2))) }
    }()

    private static let pointShape: Path = {
        let top = Metric.digitHeight - Metric.pointLift - Metric.pointSize
        let rect = CGRect(x: Metric.pointX, y: top, width: Metric.pointSize, height: Metric.pointSize)
        return Path(roundedRect: rect, cornerRadius: 0.22)
    }()

    private static let tailShape: Path = {
        let top = Metric.digitHeight - Metric.pointLift + Metric.gap
        let bottom = Metric.digitHeight + Metric.tailDrop
        let x = Metric.pointX
        return polygon([
            CGPoint(x: x + 0.34, y: top), CGPoint(x: x + 0.95, y: top),
            CGPoint(x: x + 0.38, y: bottom), CGPoint(x: x - 0.08, y: bottom),
        ])
    }()

    /// The minus sign: a bar at mid-height in the position left of the first digit.
    private static let signBar: Path = {
        let middle = Metric.digitTop + Metric.digitHeight / 2
        let lean = Metric.digitHeight / 2 * Metric.slant
        return Path(CGRect(
            x: 2.44 + lean, y: middle - Metric.stroke / 2 + Metric.gap / 2,
            width: 2.35, height: Metric.stroke - Metric.gap))
    }()

    private static func polygon(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }

    private static func slanted(_ points: [CGPoint]) -> [CGPoint] {
        points.map { CGPoint(x: $0.x + (Metric.digitHeight - $0.y) * Metric.slant, y: $0.y) }
    }

    /// Shrinks a convex polygon by moving every edge inward by `distance`.
    private static func inset(_ points: [CGPoint], by distance: CGFloat) -> [CGPoint] {
        let count = points.count
        var area: CGFloat = 0
        for i in 0..<count {
            let p = points[i], q = points[(i + 1) % count]
            area += p.x * q.y - q.x * p.y
        }
        let direction: CGFloat = area > 0 ? 1 : -1

        // Each edge as a point on the moved line plus its direction.
        let edges: [(point: CGPoint, vector: CGPoint)] = (0..<count).map { i in
            let p = points[i], q = points[(i + 1) % count]
            let dx = q.x - p.x, dy = q.y - p.y
            let length = (dx * dx + dy * dy).squareRoot()
            let normal = CGPoint(x: -dy / length * direction, y: dx / length * direction)
            return (CGPoint(x: p.x + normal.x * distance, y: p.y + normal.y * distance), CGPoint(x: dx, y: dy))
        }
        return (0..<count).map { i in
            let previous = edges[(i + count - 1) % count], next = edges[i]
            let cross = previous.vector.x * next.vector.y - previous.vector.y * next.vector.x
            guard abs(cross) > 1e-9 else { return next.point }
            let dx = next.point.x - previous.point.x, dy = next.point.y - previous.point.y
            let along = (dx * next.vector.y - dy * next.vector.x) / cross
            return CGPoint(
                x: previous.point.x + previous.vector.x * along,
                y: previous.point.y + previous.vector.y * along)
        }
    }
}
