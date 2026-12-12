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
            case "«":
                // The exchange key's letters are heavy and sturdy, with little contrast. The y that
                // carries a power is set a size up, as the original draws it.
                let base = run == "y" && markup.hasSuffix("<x>")
                piece.font = .custom("Georgia-BoldItalic", size: size * (base ? 1.30 : 1.12))
            case "‹":
                // Large enough that the lowercase letter stands as tall as a capital of the legend.
                piece.font = .custom("TimesNewRomanPS-BoldItalicMT", size: size * 1.64)
            case "<":
                // A key face's superscript: the same heavy letter, at the same size, as a variable.
                // Beside plain digits the legend is set larger, so the power is scaled back to match.
                let base = markup.contains("«") ? size : size * 15.5 / 17.5
                piece.font = .custom("Georgia-BoldItalic", size: base * 1.12)
                piece.baselineOffset = base * 0.30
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

        var previous: Character = " "
        for character in markup {
            defer { previous = character }
            switch character {
            case "+" where previous == "Σ", "−" where previous == "Σ":
                // The sign after a sigma is larger than the font's and centred on the sigma's height.
                flush()
                var sign = AttributedString(String(character))
                sign.font = .custom(weight.fontName, size: size * 1.25)
                sign.baselineOffset = size * 0.07
                sign.kern = tracking
                result += sign
            case "{", "[", "<", "‹", "«":
                flush()
                if character == "<" {
                    // A sliver of space, so the superscript stands clear of what it is raised from.
                    var gap = AttributedString(" ")
                    gap.font = .custom(weight.fontName, size: size * 0.35)
                    result += gap
                }
                style = character
            case "}", "]", ">", "›", "»":
                flush()
                style = " "
            case "|":
                flush()
                style = style == "|" ? " " : "|"
            case "²":
                // The font's own superscript two is small, so a raised 2 at a larger size stands in.
                flush()
                var two = AttributedString("2")
                two.font = .custom(weight.fontName, size: size * 0.74)
                two.baselineOffset = size * 0.38
                result += two
            case "⁻", "¹":
                // The font's own superscripts are too small and light to read, so a raised minus
                // and 1 at a larger size stand in, after a sliver of space.
                flush()
                if character == "⁻" {
                    var gap = AttributedString(" ")
                    gap.font = .custom(weight.fontName, size: size * 0.44)
                    result += gap
                }
                var raised = AttributedString(character == "⁻" ? "−" : "1")
                raised.font = .custom(weight.fontName, size: size * 0.80)
                raised.baselineOffset = size * 0.30
                result += raised
            case "π":
                // The sans fonts' π is small and thin. The original's is broad, with a curved bar,
                // which an upright serif gives, set as tall as the capitals beside it.
                flush()
                var pi = AttributedString("π")
                pi.font = .custom("TimesNewRomanPSMT", size: size * 1.75)
                result += pi
            case "\u{2009}", "\u{200A}":
                // A thin space and a hair space. Fonts disagree about how wide these are, so each is
                // an ordinary space set small: about a quarter and an eighth of the legend's size.
                flush()
                var gap = AttributedString(" ")
                gap.font = .custom(weight.fontName, size: size * (character == "\u{2009}" ? 0.88 : 0.44))
                result += gap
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
        case hattedY
        case barredX
        case lessOrEqual
        case reciprocal
        case equals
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
            case "≤":
                flush()
                result.append(.lessOrEqual)
            case "=":
                flush()
                result.append(.equals)
            case "↓", "↑":
                flush()
                result.append(.arrow(up: character == "↑"))
            case "1" where rest.first == "/":
                // One over: a raised 1 against a long slash, as the original draws it.
                flush()
                result.append(.reciprocal)
                rest = rest.dropFirst()
            case "√":
                flush()
                // The radical covers the group that follows it.
                if let open = rest.first, open == "{" || open == "«",
                    let close = rest.firstIndex(of: open == "{" ? "}" : "»")
                {
                    result.append(.radical(String(rest[...close])))
                    rest = rest[rest.index(after: close)...]
                } else {
                    result.append(.radical(""))
                }
            case "{" where rest.hasPrefix("x\u{0304}}"):
                // The font's macron is narrower than the letter, so the bar is drawn.
                flush()
                result.append(.barredX)
                rest = rest.dropFirst(2)
            case "{" where rest.hasPrefix("ŷ}"):
                // The font's circumflex is narrow and close to the letter, so the hat is drawn.
                flush()
                result.append(.hattedY)
                rest = rest.dropFirst(2)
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
                    // The zero of a comparison is set a size up, to hold its own beside the tall x.
                    let zero = text == "0" && markup.contains("‹")
                    Text(Legend.text(text, size: zero ? size * 1.14 : size, weight: weight, tracking: tracking))
                case .exchange:
                    // Between a key face's heavy letters the sign is heavier and more compact.
                    let heavy = markup.contains("«")
                    ExchangeGlyph()
                        .stroke(.foreground, style: StrokeStyle(lineWidth: size * (heavy ? 0.115 : 0.105), lineJoin: .miter))
                        .frame(width: size * (heavy ? 0.42 : 0.46), height: size * (heavy ? 0.60 : 0.76))
                        // In a gold legend the sign stands a little apart from its neighbours.
                        .padding(.leading, size * (heavy ? 0.10 : 0.17))
                        .padding(.trailing, size * (heavy ? 0.10 : 0.17) + (heavy ? 0.5 : 0))
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - size * 0.04 }
                case .lessOrEqual:
                    // The original's sign has a slanted lower bar and light strokes, which no system
                    // font's has. It stands on the baseline, about as wide as the x beside it.
                    LessOrEqualGlyph()
                        .stroke(.foreground, style: StrokeStyle(lineWidth: size * 0.11, lineJoin: .miter))
                        .frame(width: size * 0.64, height: size * 0.68)
                        // More room on the right, where the tail of an italic letter leans in.
                        .padding(.leading, size * 0.12)
                        .padding(.trailing, size * 0.22)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] + size * 0.02 }
                case .equals:
                    // Drawn to match the less-or-equal sign: light strokes, with air on each side,
                    // centred on the height of the tall variable beside it.
                    EqualsGlyph()
                        .stroke(.foreground, style: StrokeStyle(lineWidth: size * 0.11))
                        .frame(width: size * 0.64, height: size * 0.50)
                        .padding(.leading, size * 0.08)
                        .padding(.trailing, size * 0.25)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] + size * 0.12 }
                case .arrow(let up):
                    ArrowGlyph(up: up)
                        .fill(.foreground)
                        // A point reads shorter than a flat top, so the upward arrow is drawn a little
                        // taller than a capital to look the same height as the one beside it.
                        // The downward arrow, on a key face, has a broader head and stands as tall
                        // as the capital beside it.
                        .frame(width: size * (up ? 0.50 : 0.60), height: size * (up ? 0.79 : 0.75))
                        .padding(.leading, size * 0.08)
                case .reciprocal:
                    Text(Legend.text("1", size: size * 0.96, weight: weight))
                        .baselineOffset(size * 0.17)
                    SlashGlyph()
                        .stroke(.foreground, style: StrokeStyle(lineWidth: size * 0.12))
                        .frame(width: size * 0.42, height: size * 1.06)
                        .padding(.leading, -size * 0.06)
                        .padding(.trailing, -size * 0.04)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - size * 0.14 }
                case .radical(let text):
                    Text(Legend.text(text, size: size, weight: weight, tracking: tracking))
                        .padding(.leading, size * 0.56)
                        .padding(.trailing, size * 0.16)
                        .overlay(
                            RadicalGlyph()
                                .stroke(.foreground, style: StrokeStyle(lineWidth: size * 0.11, lineJoin: .miter))
                                // The bar runs half a point past the legend's own width, which moves its
                                // tick right without shifting the letter the legend is centred on.
                                .padding(.trailing, -0.5))
                case .barredX:
                    // A bar as wide as the x, standing clear of it.
                    Text(Legend.text("{x}", size: size, weight: weight, tracking: tracking))
                        .overlay(alignment: .topLeading) {
                            Rectangle()
                                .fill(.foreground)
                                .frame(width: size * 0.78, height: size * 0.10)
                                .offset(x: -size * 0.01, y: size * 0.26)
                        }
                case .hattedY:
                    // A hat as wide as the top of the y, standing clear of it.
                    Text(Legend.text("{y}", size: size, weight: weight, tracking: tracking))
                        .overlay(alignment: .topLeading) {
                            HatGlyph()
                                .stroke(.foreground, style: StrokeStyle(lineWidth: size * 0.085, lineCap: .round))
                                .frame(width: size * 0.62, height: size * 0.17)
                                .offset(x: size * 0.11, y: size * 0.18)
                        }
                case .integral(let upper, let lower):
                    // The sign and its limits together are set a little larger than the other gold legends.
                    let scaled = size * 1.14
                    // The limits are an overlay, so they may stand taller than the line without moving it.
                    let limitSize = scaled * 0.66
                    // The sign leans to the right, as the original's does, about its own middle.
                    Text(Legend.text("∫", size: scaled * 1.15, weight: weight))
                        .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.24, d: 1, tx: scaled * 0.17, ty: 0))
                        .padding(.trailing, scaled * 0.70)
                        .overlay(alignment: .trailing) {
                            VStack(alignment: .leading, spacing: -limitSize * 0.34) {
                                Text(Legend.text(upper, size: limitSize, weight: weight))
                                Text(Legend.text(lower, size: limitSize, weight: weight))
                            }
                            .fixedSize()
                            .frame(width: scaled * 0.62, alignment: .leading)
                            .offset(y: -scaled * 0.02)
                        }
                }
            }
        }
    }
}

/// The hat over ŷ: a shallow arch.
private struct HatGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.midX, y: rect.minY),
            control: CGPoint(x: rect.minX + rect.width * 0.30, y: rect.minY + rect.height * 0.15))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY),
            control: CGPoint(x: rect.maxX - rect.width * 0.30, y: rect.minY + rect.height * 0.15))
        return path
    }
}

/// Less than or equal, with the lower bar slanted to run parallel to the lower arm.
private struct LessOrEqualGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + h * 0.35))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + h * 0.70))
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + h * 0.65))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        return path
    }
}

/// An equals sign in the same light strokes as the less-or-equal sign.
private struct EqualsGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for level in [0.27, 0.73] {
            let y = rect.minY + rect.height * level
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return path
    }
}

/// The slash of one over x: a long thin stroke from lower left to upper right.
private struct SlashGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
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
        let stem = rect.width * (up ? 0.34 : 0.30)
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
        let bar = rect.minY + h * 0.235
        let foot = rect.minY + h * 0.81
        // One line of even weight: down to the foot with no lead-in, up to the bar, along it
        // past the letter, and a short tick down at its end, as the original's has.
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + h * 0.02, y: rect.minY + h * 0.52))
        path.addLine(to: CGPoint(x: rect.minX + h * 0.15, y: foot))
        path.addLine(to: CGPoint(x: rect.minX + h * 0.33, y: bar))
        path.addLine(to: CGPoint(x: rect.maxX, y: bar))
        path.addLine(to: CGPoint(x: rect.maxX, y: bar + h * 0.13))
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
                        // A lone lowercase s looks small beside the capitals, so it is set a size up.
                        LegendText(markup: gLabel, size: gLabel == "s" ? 12.5 : 10.5, weight: .bold, tracking: 0.7)
                            .foregroundStyle(Palette.blue)
                            .fixedSize()
                            // Capitals sit above the middle of their line box. The π, a larger
                            // serif letter, sits low in its own, so it is raised to stand on the
                            // capitals' baseline, where it is as tall as they are.
                            // A legend with a serif variable has a taller line box, which would
                            // set it two points lower than the rest, so it is raised by as much.
                            .offset(y: gLabel == "π" ? -2 : gLabel.contains("‹") ? -1.5
                                : gLabel.contains("{") ? -0.5 : gLabel == "s" ? 0.5 : 1.5)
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
        case .divide:
            // The font's sign has square dots. The original's are round.
            DivideGlyph()
                .fill(colors.legend)
                .frame(width: 15, height: 14.6)
                .offset(x: 0.5, y: 1.5)
        case .multiply:
            // Drawn to the plus sign's exact size and stroke width, which the font's sign lacks.
            CrossGlyph(stroke: 3.9)
                .fill(colors.legend)
                .frame(width: 15, height: 15)
                .offset(x: 0.5, y: 1.5)
        case .add, .subtract:
            Text(Legend.text(spec.label, size: 28, weight: .bold))
                .foregroundStyle(colors.legend)
                .offset(y: 1)
        default:
            LegendText(markup: spec.label, size: plainSize, weight: .medium, tracking: spec.label.count > 1 ? 0.5 : 0)
                .foregroundStyle(colors.legend)
                .fixedSize()
                // The bevel takes the top of the face, so nudge down to centre on what is left.
                // The exchange key's extra half point before the y is taken wholly on the y's
                // side, so the x and the sign stay on whole pixels. Its lowercase letters and
                // the y's tail sit low, so it is raised to centre the whole.
                .offset(x: spec.key == .swap ? 0.25 : 0, y: Self.faceOffset(spec.key))
        }
    }

    /// How far down a key-face legend sits. A raised power makes its line taller, which would
    /// push the base below the line the plain legends stand on, so those are lifted back onto it.
    private static func faceOffset(_ key: Key) -> CGFloat {
        switch key {
        case .swap: -1.2
        case .ex, .tenx, .yx: 0.3
        default: 1.3
        }
    }

    private var plainSize: CGFloat {
        // The exchange key's legend is a little larger than the other variable legends.
        if spec.key == .swap { return 16.5 }
        if spec.label.contains("{") || spec.label.contains("«") { return 15.5 }
        return spec.label.count > 1 ? 17.5 : 20.5
    }
}

/// The multiplication sign: two square-ended diagonal bars that just fill the frame.
private struct CrossGlyph: Shape {
    let stroke: CGFloat

    func path(in rect: CGRect) -> Path {
        // A square-ended diagonal bar reaches past its ends by this much on each axis.
        let inset = stroke / (2 * 2.squareRoot())
        var arms = Path()
        arms.move(to: CGPoint(x: rect.minX + inset, y: rect.minY + inset))
        arms.addLine(to: CGPoint(x: rect.maxX - inset, y: rect.maxY - inset))
        arms.move(to: CGPoint(x: rect.maxX - inset, y: rect.minY + inset))
        arms.addLine(to: CGPoint(x: rect.minX + inset, y: rect.maxY - inset))
        return arms.strokedPath(StrokeStyle(lineWidth: stroke))
    }
}

/// The division sign: a bar with a round dot above and below.
private struct DivideGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let bar = rect.height * 0.25
        let dot = rect.height * 0.33
        var path = Path()
        path.addRect(CGRect(x: rect.minX, y: rect.midY - bar / 2, width: rect.width, height: bar))
        path.addEllipse(in: CGRect(x: rect.midX - dot / 2, y: rect.minY, width: dot, height: dot))
        path.addEllipse(in: CGRect(x: rect.midX - dot / 2, y: rect.maxY - dot, width: dot, height: dot))
        return path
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
