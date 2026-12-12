// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import SwiftUI

/// Builds styled legend text from the markup used in `KeyLayout`:
/// `{x}` italic serif variable, `|I|` upright serif letter, `[n]` subscript,
/// `<x>` italic serif superscript.
enum Legend {
    enum Weight {
        case regular, medium, bold

        var fontName: String {
            switch self {
            // Classic Helvetica has no medium cut, so the gold legends borrow Helvetica Neue's.
            case .regular: "Helvetica"
            case .medium: "HelveticaNeue-Medium"
            case .bold: "Helvetica-Bold"
            }
        }
    }

    static func text(
        _ markup: String, size: CGFloat, weight: Weight = .regular, tracking: CGFloat = 0
    ) -> AttributedString {
        var result = AttributedString()
        var run = ""
        var style: Character = " "

        func flush() {
            guard !run.isEmpty else { return }
            var piece = AttributedString(run)
            switch style {
            case "{":
                // Serif italics have a smaller x-height, so they are set larger to match.
                piece.font = .custom("TimesNewRomanPS-BoldItalicMT", size: size * 1.3)
            case "|":
                piece.font = .custom("TimesNewRomanPSMT", size: size * 1.1)
            case "<":
                piece.font = .custom("TimesNewRomanPS-BoldItalicMT", size: size * 0.95)
                piece.baselineOffset = size * 0.34
            case "[":
                piece.font = .custom(weight.fontName, size: size * 0.72)
                piece.baselineOffset = -size * 0.16
            default:
                piece.font = .custom(weight.fontName, size: size)
            }
            piece.kern = tracking
            result += piece
            run = ""
        }

        for character in markup {
            switch character {
            case "{", "[", "<":
                flush()
                style = character
            case "}", "]", ">":
                flush()
                style = " "
            case "|":
                flush()
                style = style == "|" ? " " : "|"
            default:
                run.append(character)
            }
        }
        flush()
        return result
    }
}

/// A legend laid out from markup. Besides the text styles handled by `Legend.text`,
/// three symbols are drawn as shapes because no system font has the Voyager forms:
/// `≷` (exchange), `↓` / `↑` (solid arrows) and `√{x}` (a radical with its bar).
/// `∫[xy]` is an integral sign with its limits stacked beside it, the upper one first.
struct LegendText: View {
    let markup: String
    let size: CGFloat
    var weight: Legend.Weight = .regular
    var tracking: CGFloat = 0

    private enum Piece {
        case text(String)
        case exchange
        case arrow(up: Bool)
        case radical(String)
        case integral(upper: String, lower: String)
    }

    private var pieces: [Piece] {
        var result: [Piece] = []
        var run = ""
        var rest = Substring(markup)
        func flush() {
            if !run.isEmpty { result.append(.text(run)) }
            run = ""
        }
        while let character = rest.first {
            rest = rest.dropFirst()
            switch character {
            case "≷":
                flush()
                result.append(.exchange)
            case "↓", "↑":
                flush()
                result.append(.arrow(up: character == "↑"))
            case "√":
                flush()
                // The radical covers the group that follows it.
                if rest.first == "{", let close = rest.firstIndex(of: "}") {
                    result.append(.radical(String(rest[...close])))
                    rest = rest[rest.index(after: close)...]
                } else {
                    result.append(.radical(""))
                }
            case "∫":
                // The sign takes the two limits that follow it in brackets.
                if rest.first == "[", let close = rest.firstIndex(of: "]"),
                    rest.distance(from: rest.startIndex, to: close) == 3
                {
                    flush()
                    let limits = rest[rest.index(after: rest.startIndex)..<close]
                    result.append(.integral(upper: String(limits.prefix(1)), lower: String(limits.suffix(1))))
                    rest = rest[rest.index(after: close)...]
                } else {
                    run.append(character)
                }
            default:
                run.append(character)
            }
        }
        flush()
        return result
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            ForEach(Array(pieces.enumerated()), id: \.offset) { _, piece in
                switch piece {
                case .text(let text):
                    Text(Legend.text(text, size: size, weight: weight, tracking: tracking))
                case .exchange:
                    ExchangeGlyph()
                        .stroke(.foreground, style: StrokeStyle(lineWidth: size * 0.085, lineJoin: .miter))
                        .frame(width: size * 0.46, height: size * 0.80)
                        .padding(.horizontal, size * 0.10)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - size * 0.04 }
                case .arrow(let up):
                    ArrowGlyph(up: up)
                        .fill(.foreground)
                        .frame(width: size * 0.50, height: size * 0.72)
                        .padding(.leading, size * 0.08)
                case .radical(let text):
                    Text(Legend.text(text, size: size, weight: weight, tracking: tracking))
                        .padding(.leading, size * 0.50)
                        .padding(.trailing, size * 0.04)
                        .overlay(
                            RadicalGlyph()
                                .stroke(.foreground, style: StrokeStyle(lineWidth: size * 0.075, lineJoin: .miter)))
                case .integral(let upper, let lower):
                    // The limits are an overlay, so they may stand taller than the line without moving it.
                    let limitSize = size * 0.66
                    Text(Legend.text("∫", size: size * 1.15, weight: weight))
                        .padding(.trailing, size * 0.62)
                        .overlay(alignment: .trailing) {
                            VStack(alignment: .leading, spacing: -limitSize * 0.34) {
                                Text(Legend.text(upper, size: limitSize, weight: weight))
                                Text(Legend.text(lower, size: limitSize, weight: weight))
                            }
                            .fixedSize()
                            .frame(width: size * 0.62, alignment: .leading)
                            .offset(y: -size * 0.02)
                        }
                }
            }
        }
    }
}

/// The exchange sign: a "greater than" stacked over a "less than".
private struct ExchangeGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let half = rect.height * 0.42
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + half / 2))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + half))
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - half))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - half / 2))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        return path
    }
}

/// A short thick stem with a broad solid head, standing on the baseline.
private struct ArrowGlyph: Shape {
    let up: Bool

    func path(in rect: CGRect) -> Path {
        let stem = rect.width * 0.34
        let neck = rect.height * 0.46  // where the head meets the stem, measured from the tail
        var path = Path()
        path.addLines([
            CGPoint(x: rect.midX - stem / 2, y: rect.minY),
            CGPoint(x: rect.midX + stem / 2, y: rect.minY),
            CGPoint(x: rect.midX + stem / 2, y: rect.minY + neck),
            CGPoint(x: rect.maxX, y: rect.minY + neck),
            CGPoint(x: rect.midX, y: rect.maxY),
            CGPoint(x: rect.minX, y: rect.minY + neck),
            CGPoint(x: rect.midX - stem / 2, y: rect.minY + neck),
        ])
        path.closeSubpath()
        guard up else { return path }
        return path.applying(
            CGAffineTransform(translationX: 0, y: rect.minY + rect.maxY).scaledBy(x: 1, y: -1))
    }
}

/// A radical sign whose bar runs over the text it is laid on top of.
/// Proportions assume the serif italic line box that `Legend.text` produces for `{x}`.
private struct RadicalGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let h = rect.height
        let bar = rect.minY + h * 0.27
        let foot = rect.minY + h * 0.80
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + h * 0.58))
        path.addLine(to: CGPoint(x: rect.minX + h * 0.09, y: rect.minY + h * 0.54))
        path.addLine(to: CGPoint(x: rect.minX + h * 0.19, y: foot))
        path.addLine(to: CGPoint(x: rect.minX + h * 0.34, y: bar))
        path.addLine(to: CGPoint(x: rect.maxX, y: bar))
        return path
    }
}

/// A key with its gold f-legend above it.
///
/// The key reports going down and coming up separately, because the calculator shows
/// some things only while a key is held. A press that arrives with no down and up,
/// which is how accessibility clients activate a button, is reported as `onPress`.
struct KeyCell: View {
    let spec: KeySpec
    let onDown: () -> Void
    let onUp: () -> Void
    let onPress: () -> Void

    @State private var pointerIsDown = false
    @State private var lastPointerUp = Date.distantPast

    var body: some View {
        VStack(spacing: 0) {
            LegendText(markup: spec.fLabel ?? " ", size: 11.5, weight: .medium, tracking: 0.5)
                .foregroundStyle(Palette.gold)
                .fixedSize()
                .frame(width: Metrics.keyWidth, height: Metrics.legendHeight - 4, alignment: .bottom)
                .padding(.bottom, 4)
            Button {
                // A click has already been handled as a down and an up.
                if !pointerIsDown, Date().timeIntervalSince(lastPointerUp) > 0.3 { onPress() }
            } label: {
                Color.clear
            }
            .buttonStyle(KeyCapStyle(spec: spec) { isDown in
                pointerIsDown = isDown
                if isDown {
                    onDown()
                } else {
                    lastPointerUp = Date()
                    onUp()
                }
            })
                .frame(
                    width: Metrics.keyWidth,
                    height: spec.key == .enter ? Metrics.keyHeight + Metrics.pitchY : Metrics.keyHeight)
        }
    }
}

/// Shades for the faces of a key cap.
private struct KeyColors {
    let bevel: Color
    let face: Color
    let ridge: Color
    let frontTop: Color
    let frontBottom: Color
    let legend: Color

    static let dark = KeyColors(
        bevel: Color(white: 0.34), face: Color(white: 0.19), ridge: Color(white: 0.25),
        frontTop: Color(white: 0.085), frontBottom: Color(white: 0.12), legend: Palette.legend)
    static let gold = KeyColors(
        bevel: Color(red: 0.98, green: 0.76, blue: 0.36), face: Color(red: 0.92, green: 0.64, blue: 0.15),
        ridge: Color(red: 0.95, green: 0.69, blue: 0.22),
        frontTop: Color(red: 0.80, green: 0.54, blue: 0.10), frontBottom: Color(red: 0.84, green: 0.58, blue: 0.13),
        legend: .black)
    static let blue = KeyColors(
        bevel: Color(red: 0.52, green: 0.78, blue: 0.97), face: Color(red: 0.22, green: 0.60, blue: 0.90),
        ridge: Color(red: 0.30, green: 0.66, blue: 0.93),
        frontTop: Color(red: 0.11, green: 0.47, blue: 0.78), frontBottom: Color(red: 0.14, green: 0.51, blue: 0.82),
        legend: .black)
}

/// Draws a Voyager key: a recessed well holding a cap with a top face for
/// the main legend and a slanted front face for the blue g-legend.
private struct KeyCapStyle: ButtonStyle {
    let spec: KeySpec
    let pressedChanged: (Bool) -> Void

    private static let frontHeight: CGFloat = 19
    private static let bevelHeight: CGFloat = 3.15
    private static let ridgeHeight: CGFloat = 9.8
    private static let cornerRadius: CGFloat = 4.5
    private static let wellMargin: CGFloat = 3.5

    private var colors: KeyColors {
        switch spec.key {
        case .shiftF: .gold
        case .shiftG: .blue
        default: .dark
        }
    }

    /// ON has a single face; every other key has a front face, even where it carries no legend.
    private var hasFront: Bool { spec.key != .on }

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return ZStack {
            well
            cap
                .offset(y: pressed ? 1.5 : 0)
                .brightness(pressed ? -0.06 : 0)
        }
        .contentShape(Rectangle())
        // Click as the key goes down, not when it is released.
        .onChange(of: pressed) { _, isDown in
            if isDown { KeySound.shared.play() }
            pressedChanged(isDown)
        }
    }

    private var well: some View {
        RoundedRectangle(cornerRadius: Self.cornerRadius + Self.wellMargin)
            .fill(Color.black)
            .overlay(
                RoundedRectangle(cornerRadius: Self.cornerRadius + Self.wellMargin)
                    .stroke(
                        LinearGradient(
                            colors: [.black, Color(white: 0.24)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1))
            .padding(-Self.wellMargin)
    }

    private var cap: some View {
        VStack(spacing: 0) {
            ZStack {
                // The bevel and ridge are fixed heights, so the tall ENTER key gets the same edges.
                GeometryReader { geometry in
                    let height = geometry.size.height
                    LinearGradient(
                        stops: [
                            .init(color: colors.bevel, location: 0),
                            .init(color: colors.bevel, location: Self.bevelHeight / height),
                            .init(color: colors.face, location: (Self.bevelHeight + 1.75) / height),
                            .init(color: colors.face, location: 1 - Self.ridgeHeight / height),
                            .init(color: hasFront ? colors.ridge : colors.face, location: 1),
                        ],
                        startPoint: .top, endPoint: .bottom)
                }
                mainLegend
            }
            if hasFront {
                ZStack {
                    LinearGradient(
                        colors: [colors.frontTop, colors.frontBottom], startPoint: .top, endPoint: .bottom)
                    if let gLabel = spec.gLabel {
                        LegendText(markup: gLabel, size: 10.5, weight: .bold, tracking: 0.7)
                            .foregroundStyle(Palette.blue)
                            .fixedSize()
                            // Capitals sit above the middle of their line box.
                            .offset(y: 1.5)
                    }
                }
                .frame(height: Self.frontHeight)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius))
    }

    @ViewBuilder private var mainLegend: some View {
        switch spec.key {
        case .enter:
            VStack(spacing: 0) {
                ForEach(Array(spec.label.enumerated()), id: \.offset) { _, letter in
                    Text(Legend.text(String(letter), size: 16, weight: .medium))
                }
            }
            .foregroundStyle(colors.legend)
        case .shiftF, .shiftG:
            // Same size as the plain legends. The f, as tall as a capital, sits on their baseline.
            // The g is raised so that the whole letter, tail included, is centred in the same
            // band, as it is on the real key.
            Text(Legend.text(spec.label, size: 17.5, weight: .medium))
                .foregroundStyle(colors.legend)
                .offset(y: spec.key == .shiftG ? -2.1 : 1.3)
        case .add, .subtract, .multiply, .divide:
            Text(Legend.text(spec.label, size: 21, weight: .bold))
                .foregroundStyle(colors.legend)
                .offset(y: 1)
        default:
            LegendText(markup: spec.label, size: plainSize, weight: .medium, tracking: spec.label.count > 1 ? 0.5 : 0)
                .foregroundStyle(colors.legend)
                .fixedSize()
                // The bevel takes the top of the face, so nudge down to centre on what is left.
                .offset(y: 1.3)
        }
    }

    private var plainSize: CGFloat {
        if spec.label.contains("{") { return 15.5 }
        return spec.label.count > 1 ? 17.5 : 20.5
    }
}

/// A gold bracket with its title set into the top line.
struct GroupBracket: View {
    let title: String

    var body: some View {
        ZStack {
            BracketShape()
                .stroke(Palette.gold, lineWidth: 1)
                .padding(.top, 5)
            Text(Legend.text(title, size: 10, weight: .medium, tracking: 0.5))
                .foregroundStyle(Palette.gold)
                .padding(.horizontal, 5)
                .background(Palette.panel)
        }
    }
}

private struct BracketShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        return path
    }
}
