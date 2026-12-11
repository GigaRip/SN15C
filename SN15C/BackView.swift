// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import SwiftUI

/// The underside of the calculator: the quick-reference label on the real machine's back,
/// on the moulded case. It has the ISG and DSE loop counter, four unit conversions, the
/// error numbers with the TEST and MATRIX functions beside them, where the statistics
/// are kept, and what each two-number function takes and gives.
struct BackView: View {
    /// The size the label is laid out at. It is scaled to whatever size the view is given.
    static let size = CGSize(width: 802, height: 562)
    private static let ink = Color(white: 0.86)
    private static let line: CGFloat = 1.4
    private static let bold = "Helvetica-Bold"
    private static let oblique = "Helvetica-BoldOblique"
    private static let serif = "Times-Bold"

    /// The error table's top, the height of its heading and of each of its rows. The
    /// table of functions and the statistics box beside it keep to the same rows.
    private static let tableTop: CGFloat = 157
    private static let heading: CGFloat = 23
    private static let row: CGFloat = 23.6
    /// The top of error 3's row, where the tables to its left begin.
    private static let lowerTop = tableTop + heading + row * 3

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / Self.size.width, y: size.height / Self.size.height)
            drawCase(&context, Self.size)
            drawBatteryDiagram(&context)
            drawCounterBox(&context)
            drawConversions(&context)
            drawErrorTable(&context)
            drawSumsTable(&context)
            drawFunctionTable(&context)
            drawCredit(&context)
        }
    }

    // MARK: Helpers

    private func text(
        _ context: inout GraphicsContext, _ string: String, at point: CGPoint, size: CGFloat = 11,
        anchor: UnitPoint = .center, color: Color = BackView.ink, font: String = "Helvetica-Bold"
    ) {
        context.draw(Text(string).font(.custom(font, size: size)).foregroundStyle(color), at: point, anchor: anchor)
    }

    private func stroke(_ context: inout GraphicsContext, _ path: Path, width: CGFloat = BackView.line) {
        context.stroke(path, with: .color(Self.ink), style: StrokeStyle(lineWidth: width, lineJoin: .miter))
    }

    private func lines(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        return path
    }

    // MARK: Case

    /// The label's outline: one sticker, notched at the corners to clear the feet
    /// and stepped at the top left to clear the battery door.
    private static let sticker: Path = {
        let corners = [
            // Outer edges line up with the feet's outer edges; each notch clears its foot by 4 points.
            CGPoint(x: 10, y: 110), CGPoint(x: 210, y: 110), CGPoint(x: 210, y: 54), CGPoint(x: 714, y: 54),
            CGPoint(x: 714, y: 110), CGPoint(x: 792, y: 110), CGPoint(x: 792, y: 448), CGPoint(x: 714, y: 448),
            CGPoint(x: 714, y: 522), CGPoint(x: 88, y: 522), CGPoint(x: 88, y: 448), CGPoint(x: 10, y: 448),
        ]
        // Round every corner a little, as a die-cut label has.
        var path = Path()
        let count = corners.count
        for index in 0..<count {
            let corner = corners[index], next = corners[(index + 1) % count]
            if index == 0 {
                path.move(to: CGPoint(x: (corner.x + next.x) / 2, y: (corner.y + next.y) / 2))
            }
            let after = corners[(index + 2) % count]
            path.addArc(tangent1End: next, tangent2End: after, radius: 5)
        }
        path.closeSubpath()
        return path
    }()

    private func drawCase(_ context: inout GraphicsContext, _ size: CGSize) {
        let caseColor = Color(white: 0.115)
        let body = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 12)
        context.fill(body, with: .linearGradient(
            Gradient(colors: [Color(white: 0.135), caseColor, Color(white: 0.085)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        context.stroke(body, with: .color(Color(white: 0.27)), lineWidth: 1)

        // The lip along the front edge.
        context.stroke(
            lines([CGPoint(x: 10, y: 544), CGPoint(x: size.width - 10, y: 544)]), with: .color(Color(white: 0.05)), lineWidth: 1.5)

        // Battery door: it runs up to the top edge, with three grip ridges near the top.
        var door = Path()
        door.addLines([
            CGPoint(x: 89, y: 0), CGPoint(x: 89, y: 16), CGPoint(x: 94, y: 16), CGPoint(x: 94, y: 106),
            CGPoint(x: 206, y: 106), CGPoint(x: 206, y: 0),
        ])
        context.fill(door, with: .color(Color(white: 0.145)))
        context.stroke(door, with: .color(Color(white: 0.04)), lineWidth: 1.5)
        for index in 0..<3 {
            let y = 41 + CGFloat(index) * 7
            context.stroke(
                lines([CGPoint(x: 99, y: y), CGPoint(x: 201, y: y)]), with: .color(Color(white: 0.06)), lineWidth: 2.5)
            context.stroke(
                lines([CGPoint(x: 99, y: y + 2), CGPoint(x: 201, y: y + 2)]), with: .color(Color(white: 0.22)), lineWidth: 0.7)
        }

        // Along the top the case slopes away to a thinner edge. The slope catches the
        // light, and ends in a crease that runs the full width, door included, just
        // above the grips.
        let crease: CGFloat = 33
        var slope = context
        slope.clip(to: body)
        slope.fill(
            Path(CGRect(x: 0, y: 0, width: size.width, height: crease)),
            with: .linearGradient(
                Gradient(colors: [Color.white.opacity(0.075), Color.white.opacity(0.03)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: crease)))
        context.stroke(
            lines([CGPoint(x: 1, y: crease), CGPoint(x: size.width - 1, y: crease)]), with: .color(Color(white: 0.05)), lineWidth: 1.5)
        context.stroke(
            lines([CGPoint(x: 1, y: crease + 1.5), CGPoint(x: size.width - 1, y: crease + 1.5)]),
            with: .color(Color(white: 0.2)), lineWidth: 0.7)

        // Rubber feet, one in each corner.
        for foot in [
            CGRect(x: 10, y: 58, width: 74, height: 48), CGRect(x: 718, y: 58, width: 74, height: 48),
            CGRect(x: 10, y: 452, width: 74, height: 48), CGRect(x: 718, y: 452, width: 74, height: 48),
        ] {
            let shape = Path(roundedRect: foot, cornerRadius: 4)
            context.fill(shape, with: .linearGradient(
                Gradient(colors: [Color(red: 0.20, green: 0.21, blue: 0.24), Color(red: 0.15, green: 0.16, blue: 0.18)]),
                startPoint: CGPoint(x: 0, y: foot.minY), endPoint: CGPoint(x: 0, y: foot.maxY)))
            context.stroke(shape, with: .color(Color(white: 0.05)), lineWidth: 1)
        }

        // The printed label: a matte black sticker, darker than the case it is stuck to.
        context.fill(Self.sticker, with: .color(Color(white: 0.045)))
        context.stroke(Self.sticker, with: .color(Color(white: 0.17)), lineWidth: 0.8)
    }

    // MARK: Drawing pieces

    /// One piece of a line of mixed lettering: its font and size, and how far it is
    /// dropped below the line, for subscripts, or raised above it.
    private struct Piece {
        var string: String
        var font = BackView.bold
        var size: CGFloat = 10
        var drop: CGFloat = 0

        static func plain(_ string: String, _ size: CGFloat = 10) -> Piece { Piece(string: string, size: size) }
        static func variable(_ string: String, _ size: CGFloat = 10) -> Piece {
            Piece(string: string, font: BackView.oblique, size: size)
        }
        static func serif(_ string: String, _ size: CGFloat = 12.5) -> Piece {
            Piece(string: string, font: BackView.serif, size: size)
        }
        static func low(_ string: String, _ size: CGFloat = 7) -> Piece { Piece(string: string, size: size, drop: 3) }
        static func high(_ string: String, _ size: CGFloat = 7) -> Piece { Piece(string: string, size: size, drop: -3.5) }
    }

    private func width(_ context: GraphicsContext, _ pieces: [Piece]) -> CGFloat {
        pieces.reduce(0) { total, piece in
            total + context.resolve(Text(piece.string).font(.custom(piece.font, size: piece.size)))
                .measure(in: CGSize(width: 1000, height: 100)).width
        }
    }

    /// Draws the pieces one after another along a line. `anchor` 0 starts them at the
    /// point, 0.5 centres them on it and 1 ends them there. Returns where they ended.
    @discardableResult
    private func run(
        _ context: inout GraphicsContext, _ pieces: [Piece], at point: CGPoint, anchor: CGFloat = 0
    ) -> CGFloat {
        var x = point.x - width(context, pieces) * anchor
        for piece in pieces {
            let resolved = context.resolve(
                Text(piece.string).font(.custom(piece.font, size: piece.size)).foregroundStyle(Self.ink))
            context.draw(resolved, at: CGPoint(x: x, y: point.y + piece.drop), anchor: .leading)
            x += resolved.measure(in: CGSize(width: 1000, height: 100)).width
        }
        return x
    }

    /// A letter with a bar over it, as the mean is written.
    private func barred(_ context: inout GraphicsContext, _ letter: String, at point: CGPoint, size: CGFloat = 10) {
        let piece = Piece.variable(letter, size)
        let half = width(context, [piece]) / 2
        run(&context, [piece], at: point, anchor: 0.5)
        stroke(&context, lines([CGPoint(x: point.x - half + 0.5, y: point.y - size * 0.42), CGPoint(x: point.x + half + 0.5, y: point.y - size * 0.42)]), width: 1)
    }

    /// One thing over another with a line between, centred on the point.
    private func fraction(_ context: inout GraphicsContext, _ top: [Piece], over bottom: [Piece], at point: CGPoint) {
        let half = max(width(context, top), width(context, bottom)) / 2 + 1
        run(&context, top, at: CGPoint(x: point.x, y: point.y - 5.6), anchor: 0.5)
        run(&context, bottom, at: CGPoint(x: point.x, y: point.y + 5.4), anchor: 0.5)
        stroke(&context, lines([CGPoint(x: point.x - half, y: point.y), CGPoint(x: point.x + half, y: point.y)]), width: 0.9)
    }

    /// A line with an arrowhead at its far end.
    private func arrow(_ context: inout GraphicsContext, from start: CGPoint, to end: CGPoint, head: CGFloat = 5, width: CGFloat = 1.2) {
        let angle = atan2(end.y - start.y, end.x - start.x)
        let base = CGPoint(x: end.x - cos(angle) * head, y: end.y - sin(angle) * head)
        stroke(&context, lines([start, base]), width: width)
        var tip = Path()
        tip.move(to: end)
        tip.addLine(to: CGPoint(x: base.x - sin(angle) * head * 0.5, y: base.y + cos(angle) * head * 0.5))
        tip.addLine(to: CGPoint(x: base.x + sin(angle) * head * 0.5, y: base.y - cos(angle) * head * 0.5))
        tip.closeSubpath()
        context.fill(tip, with: .color(Self.ink))
    }

    private func dashed(_ context: inout GraphicsContext, _ path: Path, width: CGFloat = 1.2) {
        context.stroke(path, with: .color(Self.ink), style: StrokeStyle(lineWidth: width, dash: [5, 3.5]))
    }

    /// A small key legend in its outlined box, centred on the point.
    private func key(_ context: inout GraphicsContext, _ pieces: [Piece], center: CGPoint, width: CGFloat, height: CGFloat = 11) {
        let rect = CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height)
        stroke(&context, Path(rect), width: 1.1)
        run(&context, pieces, at: CGPoint(x: center.x, y: center.y + 0.3), anchor: 0.5)
    }

    // MARK: Battery

    private func drawBatteryDiagram(_ context: inout GraphicsContext) {
        // The mark beside the cells, with its number.
        let mark = CGRect(x: 36, y: 150, width: 25, height: 25)
        stroke(&context, Path(ellipseIn: mark), width: 1.3)
        stroke(&context, Path(ellipseIn: mark.insetBy(dx: 4, dy: 4)), width: 1)
        var hook = Path()
        hook.addArc(center: CGPoint(x: mark.midX, y: mark.midY), radius: 4.5, startAngle: .degrees(200), endAngle: .degrees(20), clockwise: false)
        stroke(&context, hook, width: 1)
        text(&context, "871B", at: CGPoint(x: mark.maxX + 1, y: mark.maxY - 1), size: 7.5, anchor: .leading)

        // Three cells side by side, each with a rounded end and its terminal cap.
        for index in 0..<3 {
            let x = 104 + CGFloat(index) * 39
            let top: CGFloat = 130, bottom: CGFloat = 198
            var cell = Path()
            cell.move(to: CGPoint(x: x, y: top))
            cell.addLine(to: CGPoint(x: x + 17, y: top))
            cell.addQuadCurve(to: CGPoint(x: x + 26, y: top + 10), control: CGPoint(x: x + 26, y: top))
            cell.addLine(to: CGPoint(x: x + 26, y: bottom - 10))
            cell.addQuadCurve(to: CGPoint(x: x + 17, y: bottom), control: CGPoint(x: x + 26, y: bottom))
            cell.addLine(to: CGPoint(x: x, y: bottom))
            cell.closeSubpath()
            stroke(&context, cell, width: 1.4)
            var cap = Path()
            cap.move(to: CGPoint(x: x + 26, y: top + 10))
            cap.addQuadCurve(to: CGPoint(x: x + 31, y: top + 16), control: CGPoint(x: x + 31, y: top + 10))
            cap.addLine(to: CGPoint(x: x + 31, y: bottom - 16))
            cap.addQuadCurve(to: CGPoint(x: x + 26, y: bottom - 10), control: CGPoint(x: x + 31, y: bottom - 10))
            stroke(&context, cap, width: 1.1)
        }
        text(&context, "#1", at: CGPoint(x: 195, y: 165), size: 9.5)
    }

    // MARK: ISG and DSE

    /// The loop counter: what ISG and DSE add or take away, what they compare with, and
    /// which way each goes on to the next line or past it.
    private func drawCounterBox(_ context: inout GraphicsContext) {
        let box = CGRect(x: 245, y: 69, width: 213, height: 169)
        stroke(&context, Path(box), width: 1.8)
        run(&context, [.plain("R = nnnnn.xxxyy", 10.5)], at: CGPoint(x: box.midX, y: box.minY + 12), anchor: 0.5)

        // The three outcomes, each in its own box.
        let outcomes = [("nnnnn + yy", "≤ xxx"), ("nnnnn ± yy", "> xxx"), ("nnnnn − yy", "≤ xxx")]
        for (index, outcome) in outcomes.enumerated() {
            let rect = CGRect(x: box.minX + 6 + CGFloat(index) * 67.5, y: box.minY + 22, width: 66, height: 31)
            stroke(&context, Path(rect), width: 1.1)
            run(&context, [.plain(outcome.0, 9)], at: CGPoint(x: rect.midX, y: rect.minY + 9), anchor: 0.5)
            run(&context, [.plain(outcome.1, 9)], at: CGPoint(x: rect.midX, y: rect.minY + 21.5), anchor: 0.5)
        }

        let top = box.minY + 53, bottom = box.maxY - 9
        // Each instruction as a line of a program between its neighbours, with the path
        // that goes on to the next line at its left and the one that skips it at its right.
        for (name, centre) in [("ISG", box.minX + 49), ("DSE", box.minX + 160)] {
            let stack = CGRect(x: centre - 16, y: top + 13, width: 32, height: 75)
            stroke(&context, Path(stack), width: 1.1)
            stroke(&context, lines([CGPoint(x: stack.minX, y: stack.minY + 25), CGPoint(x: stack.maxX, y: stack.minY + 25)]), width: 1.1)
            stroke(&context, lines([CGPoint(x: stack.minX, y: stack.minY + 50), CGPoint(x: stack.maxX, y: stack.minY + 50)]), width: 1.1)
            key(&context, [.plain(name, 8.5)], center: CGPoint(x: stack.midX, y: stack.minY + 37.5), width: 26, height: 12)

            arrow(&context, from: CGPoint(x: centre - 31, y: top), to: CGPoint(x: centre - 31, y: bottom))
            let skip = centre + 32
            stroke(&context, lines([CGPoint(x: skip, y: top), CGPoint(x: skip, y: stack.minY + 46)]), width: 1.2)
            var around = Path()
            around.addArc(center: CGPoint(x: skip, y: stack.minY + 60), radius: 14, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
            dashed(&context, around)
            arrow(&context, from: CGPoint(x: skip, y: stack.minY + 74), to: CGPoint(x: skip, y: bottom))
        }
    }

    // MARK: Conversions

    private func drawConversions(_ context: inout GraphicsContext) {
        let box = CGRect(x: 471, y: 66, width: 163, height: 84)
        stroke(&context, Path(box), width: 1.8)
        let rows = [("cm ÷ 2.54", "in"), ("kg × 2.204622622", "lbm"), ("ℓ ÷ 3.785411784", "gal"), ("°C × 1.8 + 32", "°F")]
        let height = box.height / CGFloat(rows.count)
        for (index, row) in rows.enumerated() {
            let y = box.minY + height * (CGFloat(index) + 0.5)
            if index > 0 {
                stroke(&context, lines([CGPoint(x: box.minX, y: y - height / 2), CGPoint(x: box.maxX, y: y - height / 2)]), width: 1.1)
            }
            run(&context, [.plain(row.0, 10)], at: CGPoint(x: box.minX + 6, y: y))
            arrow(&context, from: CGPoint(x: box.maxX - 46, y: y), to: CGPoint(x: box.maxX - 31, y: y), head: 5.5, width: 1.4)
            run(&context, [.plain(row.1, 10)], at: CGPoint(x: box.maxX - 27, y: y))
        }
    }

    // MARK: Errors, tests and matrix functions

    /// The integral sign with its limits, as the label writes ∫ of x and y.
    private func integral() -> [Piece] {
        [Piece(string: "∫", size: 12), .high("x", 6.5), Piece(string: "y", size: 6.5, drop: 4)]
    }

    private func drawErrorTable(_ context: inout GraphicsContext) {
        let left: CGFloat = 471, right: CGFloat = 780, top = Self.tableTop
        let number = left + 22, test = left + 191, matrix = left + 226
        let header = Self.heading, row = Self.row
        let rows = top + header, shared = rows + row * 10, bottom = rows + row * 12

        // Errors 10 and 11 have no test or matrix function beside them.
        stroke(&context, lines([
            CGPoint(x: left, y: top), CGPoint(x: right, y: top), CGPoint(x: right, y: shared), CGPoint(x: test, y: shared),
            CGPoint(x: test, y: bottom), CGPoint(x: left, y: bottom), CGPoint(x: left, y: top),
        ]), width: 1.8)
        stroke(&context, lines([CGPoint(x: number, y: rows), CGPoint(x: number, y: bottom)]))
        stroke(&context, lines([CGPoint(x: test, y: rows), CGPoint(x: test, y: shared)]))
        stroke(&context, lines([CGPoint(x: matrix, y: rows), CGPoint(x: matrix, y: shared)]))
        for index in 0..<12 {
            let y = rows + row * CGFloat(index)
            stroke(&context, lines([CGPoint(x: left, y: y), CGPoint(x: index < 11 ? right : test, y: y)]))
        }
        run(&context, [.plain("ERROR", 13)], at: CGPoint(x: (number + test) / 2, y: top + header / 2 + 0.5), anchor: 0.5)
        run(&context, [.plain("TEST", 13)], at: CGPoint(x: test + 20, y: top + header / 2 + 0.5), anchor: 0.5)
        run(&context, [.plain("MATRIX", 13)], at: CGPoint(x: right - 40, y: top + header / 2 + 0.5), anchor: 0.5)

        let e: CGFloat = 10.5
        let errors: [[Piece]] = [
            [.plain("y ÷ 0,  LN 0, …", e)], [.plain("LN A, SIN A, …", e)], [.plain("Σ Error", e)],
            [.plain("R?, A", e), .low("i j"), .plain("?", e)], [.plain("LBL?,GTO>MEM,PRGM>MEM", 10)], [.plain("> 7 ", e)],
            [.plain("SF > 9, CF > 9, F? > 9", e)],
            [.plain("SOLVE(SOLVE), ")] + integral() + [.plain(" (")] + integral() + [.plain(")")],
            [.plain("SOLVE ?", e)], [], [.plain("DIM > MEM", e)], [.plain("DIM A ≠ DIM B", e)],
        ]
        let tests = ["≠0", ">0", "<0", "≥0", "≤0", "=y", "≠y", ">y", "<y", "≥y"]
        let matrices: [[Piece]] = [
            [.plain("0 DIM", 9.5)],
            [.plain("1→R", 9.5), .low("0"), .plain(",1→R", 9.5), .low("1")],
            [.plain("A", 9.5), .high("P"), .plain(" → Ã", 9.5)],
            [.plain("Ã → A", 9.5), .high("P")],
            [.plain("A", 9.5), .high("T")],
            [.plain("A", 9.5), .high("T"), .plain("B", 9.5)],
            [.plain("B = B − AC", 9.5)],
            [.plain("MAX Σ | a", 9.5), .low("i j"), .plain(" |", 9.5)],
            [.plain("(Σ | a", 9.5), .low("i j"), .plain(" |", 9.5), .high("2"), .plain(") ", 9.5), .high("½", 9)],
            [.plain("| A |", 9.5)],
        ]
        for index in 0..<12 {
            let y = rows + row * (CGFloat(index) + 0.5) + 0.5
            run(&context, [.plain(String(index), 12.5)], at: CGPoint(x: (left + number) / 2, y: y), anchor: 0.5)
            let end = run(&context, errors[index], at: CGPoint(x: number + 5, y: y))
            if index == 5 {
                key(&context, [.plain("RTN", 9.5)], center: CGPoint(x: end + 16, y: y), width: 30, height: 14.5)
            }
            if index == 9 {
                key(&context, [.plain("ON", 9.5)], center: CGPoint(x: number + 20, y: y), width: 28, height: 14.5)
                stroke(&context, lines([CGPoint(x: number + 42, y: y + 8), CGPoint(x: number + 50, y: y - 8)]), width: 1.3)
                key(&context, [.plain("×", 11)], center: CGPoint(x: number + 64, y: y), width: 16, height: 14.5)
            }
            guard index < 10 else { continue }
            let relation = tests[index]
            var pieces: [Piece] = [.serif("x", 15), .plain(String(relation.prefix(1)), 12)]
            pieces.append(relation.hasSuffix("y") ? .serif("y", 15) : .plain("0", 12.5))
            run(&context, pieces, at: CGPoint(x: (test + matrix) / 2, y: y - 0.5), anchor: 0.5)
            run(&context, matrices[index], at: CGPoint(x: matrix + 5, y: y))
        }
    }

    // MARK: Statistics registers

    private func drawSumsTable(_ context: inout GraphicsContext) {
        let header = Self.row
        let box = CGRect(x: 34, y: Self.lowerTop, width: 94, height: header + 135)
        stroke(&context, Path(box), width: 1.8)
        stroke(&context, lines([CGPoint(x: box.minX, y: box.minY + header), CGPoint(x: box.maxX, y: box.minY + header)]))
        run(&context, [.serif("Σ", 16)], at: CGPoint(x: box.midX, y: box.minY + header / 2), anchor: 0.5)
        let size: CGFloat = 11
        let sums: [[Piece]] = [
            [.variable("n", size)], [.plain("Σ", size), .variable("x", size)], [.plain("Σ", size), .variable("x", size), .high("2")],
            [.plain("Σ", size), .variable("y", size)], [.plain("Σ", size), .variable("y", size), .high("2")],
            [.plain("Σ", size), .variable("xy", size)],
        ]
        let row = (box.height - header - 8) / CGFloat(sums.count)
        for (index, sum) in sums.enumerated() {
            let y = box.minY + header + 4 + row * (CGFloat(index) + 0.5)
            run(&context, sum, at: CGPoint(x: box.minX + 34, y: y), anchor: 1)
            arrow(&context, from: CGPoint(x: box.minX + 40, y: y), to: CGPoint(x: box.minX + 58, y: y), head: 5.5, width: 1.4)
            run(&context, [.plain("R", size), .low(String(index + 2), 7.5)], at: CGPoint(x: box.minX + 63, y: y))
        }
    }

    // MARK: What the two-number functions take and give

    private func drawFunctionTable(_ context: inout GraphicsContext) {
        let left: CGFloat = 135, right: CGFloat = 461, top = Self.lowerTop
        let header = Self.row, row = Self.row, bottom = top + header + row * 9
        let keys = left + 53, xs = keys + 64, ys = xs + 38
        stroke(&context, Path(CGRect(x: left, y: top, width: right - left, height: bottom - top)), width: 1.8)
        for x in [keys, xs, ys] {
            stroke(&context, lines([CGPoint(x: x, y: top), CGPoint(x: x, y: bottom)]))
        }
        run(&context, [.serif("x", 17)], at: CGPoint(x: (keys + xs) / 2, y: top + header / 2 - 1), anchor: 0.5)
        run(&context, [.serif("y", 17)], at: CGPoint(x: (xs + ys) / 2, y: top + header / 2 - 1.5), anchor: 0.5)

        let size: CGFloat = 11.5, legend: CGFloat = 9.5, tall: CGFloat = 14
        let xMiddle = (keys + xs) / 2, yMiddle = (xs + ys) / 2, keyMiddle = (left + keys) / 2
        for index in 0..<9 {
            let lineY = top + header + row * CGFloat(index)
            stroke(&context, lines([CGPoint(x: left, y: lineY), CGPoint(x: ys, y: lineY)]))
            let y = lineY + row / 2 + 0.3
            let xAt = CGPoint(x: xMiddle, y: y), yAt = CGPoint(x: yMiddle, y: y), keyAt = CGPoint(x: keyMiddle, y: y)
            switch index {
            case 0:
                key(&context, [.plain("→P", legend)], center: keyAt, width: 28, height: tall)
                run(&context, [.variable("r", size)], at: xAt, anchor: 0.5)
                run(&context, [.plain("θ", size)], at: yAt, anchor: 0.5)
            case 1:
                key(&context, [.plain("→R", legend)], center: keyAt, width: 28, height: tall)
                run(&context, [.variable("x", size)], at: xAt, anchor: 0.5)
                run(&context, [.variable("y", size)], at: yAt, anchor: 0.5)
            case 2:
                key(&context, [], center: keyAt, width: 18, height: tall)
                barred(&context, "x", at: CGPoint(x: keyAt.x, y: keyAt.y + 0.8), size: legend)
                barred(&context, "x", at: xAt, size: size)
                barred(&context, "y", at: yAt, size: size)
            case 3:
                key(&context, [.variable("s", legend)], center: keyAt, width: 18, height: tall)
                run(&context, [.variable("s", size), .low("x", 8)], at: xAt, anchor: 0.5)
                run(&context, [.variable("s", size), .low("y", 8)], at: yAt, anchor: 0.5)
            case 4:
                key(&context, [.variable("ŷ", legend), .plain(", ", legend), .variable("r", legend)], center: keyAt, width: 28, height: tall)
                run(&context, [.variable("ŷ", size)], at: xAt, anchor: 0.5)
                run(&context, [.variable("r", size)], at: yAt, anchor: 0.5)
            case 5:
                key(&context, [.plain("L.R.", legend)], center: keyAt, width: 30, height: tall)
                run(&context, [.variable("B", size)], at: xAt, anchor: 0.5)
                run(&context, [.variable("A", size)], at: yAt, anchor: 0.5)
            case 6:
                key(&context, [.plain("RCL", 8.5)], center: CGPoint(x: keyAt.x - 12, y: y), width: 23, height: tall)
                key(&context, [.plain("Σ+", legend)], center: CGPoint(x: keyAt.x + 13, y: y), width: 22, height: tall)
                run(&context, [.plain("Σ", size), .variable("x", size)], at: xAt, anchor: 0.5)
                run(&context, [.plain("Σ", size), .variable("y", size)], at: yAt, anchor: 0.5)
            case 7:
                key(&context, [.plain("%", legend)], center: keyAt, width: 20, height: tall)
                fraction(&context, [.variable("x·y", 8.5)], over: [.plain("100", 8)], at: xAt)
                run(&context, [.variable("y", size)], at: yAt, anchor: 0.5)
            default:
                key(&context, [.plain("Δ%", legend)], center: keyAt, width: 26, height: tall)
                fraction(&context, [.variable("x−y", 8.5)], over: [.variable("y", 8.5)], at: CGPoint(x: xMiddle - 15, y: y - 0.5))
                run(&context, [.plain("× 100", 8.5)], at: CGPoint(x: xMiddle - 2, y: y))
                run(&context, [.variable("y", size)], at: yAt, anchor: 0.5)
            }
        }

        // A brace gathers two rows and points at the picture of what they work out.
        func brace(rows first: Int) {
            let from = top + header + row * CGFloat(first) + 3, to = from + row * 2 - 6, middle = (from + to) / 2
            var path = Path()
            path.move(to: CGPoint(x: ys + 3, y: from))
            path.addQuadCurve(to: CGPoint(x: ys + 7, y: from + 6), control: CGPoint(x: ys + 7, y: from))
            path.addLine(to: CGPoint(x: ys + 7, y: middle - 5))
            path.addQuadCurve(to: CGPoint(x: ys + 11, y: middle), control: CGPoint(x: ys + 7, y: middle))
            path.addQuadCurve(to: CGPoint(x: ys + 7, y: middle + 5), control: CGPoint(x: ys + 7, y: middle))
            path.addLine(to: CGPoint(x: ys + 7, y: to - 6))
            path.addQuadCurve(to: CGPoint(x: ys + 3, y: to), control: CGPoint(x: ys + 7, y: to))
            stroke(&context, path, width: 1.2)
            arrow(&context, from: CGPoint(x: ys + 15, y: middle), to: CGPoint(x: ys + 28, y: middle), head: 5.5, width: 1.4)
        }

        // Rectangular and polar: r and θ, or x and y, name the same point.
        brace(rows: 0)
        let plotLeft = ys + 35, plotRight = right - 22
        let polarTop = top + 31, polarBottom = top + 106
        stroke(&context, lines([CGPoint(x: plotLeft, y: polarTop - 8), CGPoint(x: plotLeft, y: polarBottom), CGPoint(x: plotRight + 4, y: polarBottom)]), width: 1.2)
        dashed(&context, lines([CGPoint(x: plotLeft, y: polarTop), CGPoint(x: plotRight, y: polarTop), CGPoint(x: plotRight, y: polarBottom)]))
        stroke(&context, lines([CGPoint(x: plotLeft, y: polarBottom), CGPoint(x: plotRight, y: polarTop)]), width: 1.2)
        run(&context, [.variable("x", 10.5)], at: CGPoint(x: (plotLeft + plotRight) / 2, y: polarTop - 10), anchor: 0.5)
        run(&context, [.variable("y", 10.5)], at: CGPoint(x: plotRight + 10, y: (polarTop + polarBottom) / 2), anchor: 0.5)
        run(&context, [.variable("r", 10.5)], at: CGPoint(x: plotLeft + 42, y: polarBottom - 42), anchor: 0.5)
        let slope = atan2(polarBottom - polarTop, plotRight - plotLeft)
        var angle = Path()
        angle.addArc(center: CGPoint(x: plotLeft, y: polarBottom), radius: 96, startAngle: .radians(0), endAngle: .radians(-slope + 0.07), clockwise: true)
        stroke(&context, angle, width: 1.1)
        let tip = CGPoint(x: plotLeft + 96 * cos(slope), y: polarBottom - 96 * sin(slope))
        arrow(&context, from: CGPoint(x: tip.x + 2.6, y: tip.y + 6), to: tip, head: 5.5, width: 1)
        run(&context, [.plain("θ", 10.5)], at: CGPoint(x: plotLeft + 80, y: polarBottom - 17), anchor: 0.5)

        // Linear regression: the line through the points, its slope A and intercept B.
        brace(rows: 4)
        let fitTop = top + 128, fitBottom = bottom - 12
        stroke(&context, lines([CGPoint(x: plotLeft, y: fitTop), CGPoint(x: plotLeft, y: fitBottom), CGPoint(x: plotRight + 8, y: fitBottom)]), width: 1.2)
        let start = CGPoint(x: plotLeft - 6, y: fitBottom - 5), end = CGPoint(x: plotRight + 6, y: fitTop + 2)
        stroke(&context, lines([start, end]), width: 1.2)
        func on(_ fraction: CGFloat) -> CGPoint {
            CGPoint(x: start.x + (end.x - start.x) * fraction, y: start.y + (end.y - start.y) * fraction)
        }
        let intercept = on(6 / (end.x - start.x)), near = on(0.36), far = on(0.9)
        for point in [intercept, near, far] {
            context.fill(Path(ellipseIn: CGRect(x: point.x - 2.6, y: point.y - 2.6, width: 5.2, height: 5.2)), with: .color(Self.ink))
        }
        dashed(&context, lines([near, CGPoint(x: far.x, y: near.y), far]))
        run(&context, [.variable("A = y/x", 10.5)], at: CGPoint(x: plotLeft + 14, y: fitTop + 12))
        run(&context, [.variable("x", 10.5)], at: CGPoint(x: (near.x + far.x) / 2, y: near.y + 10), anchor: 0.5)
        run(&context, [.variable("y", 10.5)], at: CGPoint(x: far.x + 10, y: (near.y + far.y) / 2), anchor: 0.5)
        run(&context, [.variable("B", 9.5)], at: CGPoint(x: plotLeft + 13, y: fitBottom + 6.5), anchor: 0.5)
    }

    // MARK: Credit

    /// Where the real label has its notice of compliance, under the error table.
    private func drawCredit(_ context: inout GraphicsContext) {
        let linesOfText = ["\u{201C}Built with admiration and care", "by softwarenerd using AI.\u{201D}"]
        for (index, string) in linesOfText.enumerated() {
            let point = CGPoint(x: index == 0 ? 471 : 476, y: 476 + CGFloat(index) * 13.5)
            context.draw(
                Text(string).font(.custom("Helvetica-Bold", size: 9.5)).kerning(0.6).foregroundStyle(Self.ink),
                at: point, anchor: .topLeading)
        }
    }
}
