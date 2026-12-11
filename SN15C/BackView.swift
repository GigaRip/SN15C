// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import SwiftUI

/// The underside of the calculator: a quick-reference label in the manner of the one on
/// the real machine's back (errors, the MATRIX and TEST functions, where the statistics
/// are kept, the loop counter, and the flag numbers), on the moulded case.
struct BackView: View {
    /// The size the label is laid out at. It is scaled to whatever size the view is given.
    static let size = CGSize(width: 802, height: 562)
    private static let ink = Color(white: 0.86)
    private static let line: CGFloat = 1.4

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / Self.size.width, y: size.height / Self.size.height)
            drawCase(&context, Self.size)
            drawBatteryDiagram(&context)
            drawErrorTable(&context)
            drawMatrixTable(&context)
            drawTestTable(&context)
            drawSumsTable(&context)
            drawCounterBox(&context)
            drawFlagTable(&context)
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

    /// A key legend in its outlined box, centred on `center`.
    private func keyBox(_ context: inout GraphicsContext, _ label: String, center: CGPoint, width: CGFloat) {
        let rect = CGRect(x: center.x - width / 2, y: center.y - 8, width: width, height: 16)
        stroke(&context, Path(roundedRect: rect, cornerRadius: 1), width: 1.3)
        // Text is centred on its line, which leaves room for descenders, so a legend in
        // capitals sits high. Lower those to centre the capitals themselves.
        let drop: CGFloat = label.contains(where: \.isUppercase) ? 1 : 0
        text(&context, label, at: CGPoint(x: center.x, y: center.y + drop), size: 10.5)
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

    private func drawBatteryDiagram(_ context: inout GraphicsContext) {
        // The battery type: a button cell seen from its positive face, with its designation.
        let cell = CGRect(x: 42, y: 150, width: 26, height: 26)
        stroke(&context, Path(ellipseIn: cell), width: 1.3)
        stroke(&context, Path(ellipseIn: cell.insetBy(dx: 3.5, dy: 3.5)), width: 0.7)
        stroke(&context, lines([CGPoint(x: cell.midX - 4.5, y: cell.midY), CGPoint(x: cell.midX + 4.5, y: cell.midY)]), width: 1.3)
        stroke(&context, lines([CGPoint(x: cell.midX, y: cell.midY - 4.5), CGPoint(x: cell.midX, y: cell.midY + 4.5)]), width: 1.3)
        text(&context, "LR44", at: CGPoint(x: cell.maxX + 3, y: cell.maxY - 5), size: 8, anchor: .leading)

        // Three cells side by side, each drawn end-on to its neighbour with a rounded cap.
        for index in 0..<3 {
            let x = 112 + CGFloat(index) * 33
            let top: CGFloat = 132, bottom: CGFloat = 196
            var cell = Path()
            cell.move(to: CGPoint(x: x, y: top))
            cell.addLine(to: CGPoint(x: x + 14, y: top))
            cell.addQuadCurve(to: CGPoint(x: x + 22, y: top + 10), control: CGPoint(x: x + 22, y: top))
            cell.addLine(to: CGPoint(x: x + 22, y: bottom - 10))
            cell.addQuadCurve(to: CGPoint(x: x + 14, y: bottom), control: CGPoint(x: x + 22, y: bottom))
            cell.addLine(to: CGPoint(x: x, y: bottom))
            cell.closeSubpath()
            stroke(&context, cell, width: 1.4)
            // The terminal cap on the rounded end.
            var cap = Path()
            cap.move(to: CGPoint(x: x + 22, y: top + 9))
            cap.addQuadCurve(to: CGPoint(x: x + 27, y: top + 15), control: CGPoint(x: x + 27, y: top + 9))
            cap.addLine(to: CGPoint(x: x + 27, y: bottom - 15))
            cap.addQuadCurve(to: CGPoint(x: x + 22, y: bottom - 9), control: CGPoint(x: x + 27, y: bottom - 9))
            stroke(&context, cap, width: 1.1)
        }
        text(&context, "#1", at: CGPoint(x: 189, y: 162), size: 9)
    }

    // MARK: Tables

    /// A ruled table: a header, then one numbered row for each entry.
    private func table(
        _ context: inout GraphicsContext, title: String, entries: [String], left: CGFloat, top: CGFloat,
        width: CGFloat, header: CGFloat = 22, row: CGFloat, firstNumber: Int = 0, size: CGFloat = 11.5
    ) {
        let bottom = top + header + row * CGFloat(entries.count)
        stroke(&context, Path(CGRect(x: left, y: top, width: width, height: bottom - top)), width: 1.8)
        stroke(&context, lines([CGPoint(x: left + 20, y: top), CGPoint(x: left + 20, y: bottom)]))
        text(&context, title, at: CGPoint(x: left + 20 + (width - 20) / 2, y: top + header / 2 + 1), size: 12)
        for (index, entry) in entries.enumerated() {
            let y = top + header + row * CGFloat(index)
            stroke(&context, lines([CGPoint(x: left, y: y), CGPoint(x: left + width, y: y)]))
            text(&context, String(firstNumber + index), at: CGPoint(x: left + 10, y: y + row / 2), size: size)
            text(&context, entry, at: CGPoint(x: left + 25, y: y + row / 2), size: size, anchor: .leading)
        }
    }

    private func drawErrorTable(_ context: inout GraphicsContext) {
        table(
            &context, title: "Error",
            entries: [
                "y÷0, LN 0, …", "LN A, SIN A, …", "Σ", "R?, Aij?", "LBL?, GTO>MEM, PRGM>MEM", ">7 RTN",
                "SF, CF, F? >9", "SOLVE(SOLVE), ∫(∫)", "SOLVE ?", "ON / ×", "DIM>MEM", "DIM A≠DIM B",
            ],
            left: 30, top: 207, width: 264, row: 17.6)
    }

    private func drawMatrixTable(_ context: inout GraphicsContext) {
        table(
            &context, title: "MATRIX",
            entries: [
                "DIM A…E → 0 0", "1 → R0, R1", "Aᴾ → Ã", "Ã → Aᴾ", "Aᵀ", "AᵀB", "B = B − AC",
                "‖A‖ row", "‖A‖ F", "|A|",
            ],
            left: 316, top: 78, width: 150, header: 24, row: 22)
    }

    private func drawTestTable(_ context: inout GraphicsContext) {
        table(
            &context, title: "TEST",
            entries: ["x ≠ 0", "x > 0", "x < 0", "x ≥ 0", "x ≤ 0", "x = y", "x ≠ y", "x > y", "x < y", "x ≥ y"],
            left: 486, top: 78, width: 150, header: 24, row: 22)
    }

    private func drawSumsTable(_ context: inout GraphicsContext) {
        table(
            &context, title: "Σ+   R",
            entries: ["n", "Σx", "Σx²", "Σy", "Σy²", "Σxy"],
            left: 316, top: 338, width: 150, header: 20, row: 14.5, firstNumber: 2, size: 11)
    }

    /// The loop counter that DSE and ISG read from a register, and the line L.R. fits.
    private func drawCounterBox(_ context: inout GraphicsContext) {
        let box = CGRect(x: 486, y: 338, width: 150, height: 107)
        stroke(&context, Path(box), width: 1.8)
        keyBox(&context, "DSE", center: CGPoint(x: box.minX + 46, y: box.minY + 16), width: 32)
        keyBox(&context, "ISG", center: CGPoint(x: box.minX + 104, y: box.minY + 16), width: 32)
        text(&context, "nnnnn.xxxyy", at: CGPoint(x: box.midX, y: box.minY + 40), size: 13)
        stroke(&context, lines([CGPoint(x: box.minX, y: box.minY + 56), CGPoint(x: box.maxX, y: box.minY + 56)]))
        keyBox(&context, "L.R.", center: CGPoint(x: box.minX + 28, y: box.minY + 72), width: 32)
        text(&context, "y = Ax + B", at: CGPoint(x: box.minX + 52, y: box.minY + 72), size: 11.5, anchor: .leading)
        text(&context, "A → Y    B → X", at: CGPoint(x: box.midX, y: box.minY + 93), size: 11.5)
    }

    private func drawFlagTable(_ context: inout GraphicsContext) {
        table(
            &context, title: "SF",
            entries: ["", "", "", "", "", "", "", "", "C", "9.9…99"],
            left: 664, top: 207, width: 94, row: 17.6)
    }

    private func drawCredit(_ context: inout GraphicsContext) {
        let linesOfText = ["\u{201C}Built with admiration and care", "by softwarenerd using AI.\u{201D}"]
        for (index, string) in linesOfText.enumerated() {
            // Its top is level with the top of the bottom-left foot, as the notice is on the real label.
            let point = CGPoint(x: index == 0 ? 100 : 105, y: 452 + CGFloat(index) * 13.5)
            context.draw(
                Text(string).font(.custom("Helvetica-Bold", size: 9.5)).kerning(0.6).foregroundStyle(Self.ink),
                at: point, anchor: .topLeading)
        }
    }
}
