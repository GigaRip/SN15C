// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import SwiftUI

enum Metrics {
    static let keyWidth: CGFloat = 56
    static let keyHeight: CGFloat = 54
    static let legendHeight: CGFloat = 26
    static let pitchX: CGFloat = 74
    static let pitchY: CGFloat = 88

    static let keyboardWidth = pitchX * 9 + keyWidth
    static let keyboardHeight = pitchY * 3 + legendHeight + keyHeight

    /// Black case visible either side of the bezel and keyboard.
    static let bodyMargin: CGFloat = 16
    static let panelPadding: CGFloat = 24
    static let frameWidth: CGFloat = 3
    static let lcdWidth: CGFloat = 400
    static let nameplateHeight: CGFloat = 13
    static let bendHeight: CGFloat = 11
    static let bodyBottom: CGFloat = 8
}

enum Palette {
    static let panel = Color(red: 0.115, green: 0.115, blue: 0.12)
    static let gold = Color(red: 0.91, green: 0.66, blue: 0.22)
    static let blue = Color(red: 0.22, green: 0.62, blue: 0.90)
    static let legend = Color(white: 0.91)
    static let silverText = Color(red: 0.74, green: 0.74, blue: 0.77)

    static let body = LinearGradient(
        colors: [Color(white: 0.13), Color(white: 0.075), Color(white: 0.05)],
        startPoint: .top, endPoint: .bottom)
    /// Polished metal trim, lit unevenly along its length.
    static let silver = LinearGradient(
        colors: [
            Color(white: 0.62), Color(white: 0.88), Color(white: 0.70),
            Color(white: 0.92), Color(white: 0.66),
        ],
        startPoint: .leading, endPoint: .trailing)
}

struct CalculatorView: View {
    let model: CalculatorModel
    /// The size setting, for the Size menu on the case.
    var faceSize = FaceSize()
    @FocusState private var focused: Bool
    /// The same stored setting `KeySound` reads. Held as view state so the menu follows it.
    @AppStorage(KeySound.defaultsKey) private var keyClick = false
    /// True while the calculator is turned over to show its back.
    @State private var showingBack = false

    var body: some View {
        ZStack {
            front
                .modifier(FlipFace(angle: showingBack ? 180 : 0, isBack: false))
                .allowsHitTesting(!showingBack)
            BackView()
                .contentShape(Rectangle())
                .onTapGesture { flip() }
                .modifier(FlipFace(angle: showingBack ? 180 : 0, isBack: true))
                .allowsHitTesting(showingBack)
        }
        // With no title bar, the window controls live in a right-click menu on the case.
        .contextMenu {
            Button("About SN-15C") {
                NSApp.activate()
                NSApp.orderFrontStandardAboutPanel(nil)
            }
            Button("Hide SN-15C") { NSApp.hide(nil) }
            Divider()
            Toggle("Key Click", isOn: $keyClick)
            Menu("Size") { SizeMenuItems(faceSize: faceSize, shortcuts: false) }
            Divider()
            Button("Quit SN-15C") { NSApp.terminate(nil) }
        }
        // The case itself is the drag handle. Keys still take their own clicks.
        .gesture(WindowDragGesture())
        .allowsWindowActivationEvents(true)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        // Down and up are reported separately so a key can be held; the system's own
        // key repeat is left out.
        .onKeyPress(phases: [.down, .up]) { press in
            if press.modifiers.contains(.command) {
                // There is no window to close separately from the app, so Cmd-W quits.
                guard press.phase == .down, press.characters.lowercased() == "w" else { return .ignored }
                NSApp.terminate(nil)
                return .handled
            }
            guard !showingBack, let key = Self.shortcut(for: press.key, characters: press.characters) else { return .ignored }
            if model.passOver(key, released: press.phase == .up) { return .handled }
            if press.phase == .down {
                KeySound.shared.play()
                model.keyDown(key)
            } else {
                model.keyUp()
            }
            return .handled
        }
        .onAppear {
            focused = true
            model.resume()
        }
    }

    /// Turns the calculator over, or face up again.
    private func flip() {
        withAnimation(.easeInOut(duration: FlipFace.duration)) { showingBack.toggle() }
        WindowShadow.follow(for: FlipFace.duration + 0.1)
    }

    private var front: some View {
        VStack(spacing: 14) {
            bezel
            keyboardPanel
        }
        .padding(.horizontal, Metrics.bodyMargin)
        .padding(.bottom, Metrics.bodyBottom)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Palette.body)
                // The case's top edge bends away, catching a little more light on the end caps.
                .overlay(alignment: .top) {
                    Color.white.opacity(0.07).frame(height: Metrics.bendHeight)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color(white: 0.30), Color(white: 0.04)],
                                startPoint: .top, endPoint: .bottom),
                            lineWidth: 1))
        )
    }

    // MARK: - Bezel

    private var bezel: some View {
        HStack(alignment: .top, spacing: 0) {
            Spacer().frame(width: 89)
            lcdWindow
                .padding(.top, 26 + Metrics.bendHeight)
                .padding(.bottom, 26)
            Spacer()
            Button(action: flip) { Badge() }
                .buttonStyle(.plain)
                .help("Turn the calculator over")
                .padding(.top, 20 + Metrics.bendHeight)
                .padding(.trailing, 16)
        }
        .frame(maxWidth: .infinity)
        .background(BrushedMetal())
        // The metal runs to the top of the case and folds back along a crease.
        .overlay(alignment: .top) {
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [.black.opacity(0.16), .black.opacity(0.07)], startPoint: .top, endPoint: .bottom)
                    .frame(height: Metrics.bendHeight - 1)
                Color.black.opacity(0.22).frame(height: 0.5)
                Color.white.opacity(0.55).frame(height: 1)
            }
        }
        .overlay(alignment: .bottom) { Color.black.opacity(0.45).frame(height: 1.5) }
    }

    /// The glass, sunk behind a bevelled silver lip.
    private var lcdWindow: some View {
        LCDView(lcd: model.lcd)
            .frame(width: Metrics.lcdWidth)
            .overlay(alignment: .top) {
                LinearGradient(colors: [.black.opacity(0.30), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 7)
            }
            .overlay(alignment: .leading) {
                LinearGradient(colors: [.black.opacity(0.18), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 5)
            }
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.black.opacity(0.45), lineWidth: 1))
            .padding(.horizontal, 18)
            .padding(.top, 4)
            .padding(.bottom, 5)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.52), Color(white: 0.78), Color(white: 0.95)],
                            startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color(white: 0.36), Color(white: 1.0)],
                            startPoint: .top, endPoint: .bottom),
                        lineWidth: 1))
    }

    // MARK: - Keyboard

    private var keyboardPanel: some View {
        keyboard
            .padding(.horizontal, Metrics.panelPadding)
            .padding(.top, 12)
            .padding(.bottom, Metrics.nameplateHeight + 11)
            .background(Palette.panel)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Palette.silver, lineWidth: Metrics.frameWidth))
            // The nameplate replaces the frame's bottom edge.
            .overlay(alignment: .bottom) { nameplate }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.black.opacity(0.6), lineWidth: 0.5))
    }

    private var keyboard: some View {
        ZStack(alignment: .topLeading) {
            ForEach(KeyLayout.groups) { group in
                GroupBracket(title: group.title)
                    .frame(
                        width: Metrics.pitchX * CGFloat(group.lastCol - group.firstCol) + Metrics.keyWidth,
                        height: 11)
                    .offset(
                        x: Metrics.pitchX * CGFloat(group.firstCol),
                        y: Metrics.pitchY * CGFloat(group.row) + (group.hasLabelsBelow ? -3 : 8))
            }
            ForEach(KeyLayout.keys) { spec in
                KeyCell(
                    spec: spec,
                    onDown: { model.keyDown(spec.key) },
                    onUp: { model.keyUp() },
                    onPress: { model.press(spec.key) })
                    .offset(x: Metrics.pitchX * CGFloat(spec.col), y: Metrics.pitchY * CGFloat(spec.row))
            }
        }
        .frame(width: Metrics.keyboardWidth, height: Metrics.keyboardHeight, alignment: .topLeading)
    }

    /// The name set into the bottom edge of the keyboard frame, which thickens into a bar beside it.
    private var nameplate: some View {
        HStack(spacing: 0) {
            Rectangle().fill(Palette.silver).frame(width: 26)
            Text("S O F T W A R E \u{2022} N E R D")
                .font(.custom("HelveticaNeue", size: 12.5))
                .kerning(7)
                .foregroundStyle(Palette.silverText)
                .fixedSize()
                .padding(.leading, 14)
                .padding(.trailing, 8)
                .frame(height: Metrics.nameplateHeight)
                .background(Palette.panel)
            Rectangle().fill(Palette.silver)
        }
        .frame(height: Metrics.nameplateHeight)
    }

    /// The calculator key for a key of the Mac's keyboard and the characters it typed.
    static func shortcut(for key: KeyEquivalent, characters: String) -> Key? {
        switch key {
        case .return: return .enter
        case .delete: return .bsp
        case .space: return .rs
        default: break
        }
        switch characters.lowercased() {
        case "0": return .d0
        case "1": return .d1
        case "2": return .d2
        case "3": return .d3
        case "4": return .d4
        case "5": return .d5
        case "6": return .d6
        case "7": return .d7
        case "8": return .d8
        case "9": return .d9
        case "+": return .add
        case "-": return .subtract
        case "*": return .multiply
        case "/": return .divide
        case ".": return .dot
        case "e": return .eex
        case "f": return .shiftF
        case "g": return .shiftG
        case "s": return .sto
        case "r": return .rcl
        case "n": return .chs
        default: return nil
        }
    }
}

/// One face of the calculator as it turns over about its vertical axis.
/// The face is hidden while it points away from the viewer.
private struct FlipFace: ViewModifier, Animatable {
    static let duration = 0.55

    /// 0 with the front showing, 180 with the back showing.
    var angle: Double
    let isBack: Bool

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        // Shrink slightly mid-turn so the near edge stays inside the window.
        let midTurn = sin(angle * .pi / 180)
        content
            .opacity((angle < 90) != isBack ? 1 : 0)
            .rotation3DEffect(
                .degrees(isBack ? angle - 180 : angle), axis: (x: 0, y: 1, z: 0), perspective: 0.25)
            .scaleEffect(1 - 0.22 * midTurn)
    }
}

/// Brushed aluminium: a soft vertical gradient under fine horizontal streaks.
struct BrushedMetal: View {
    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            context.fill(
                Path(bounds),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: Color(white: 0.86), location: 0),
                        .init(color: Color(white: 0.74), location: 0.35),
                        .init(color: Color(white: 0.80), location: 0.6),
                        .init(color: Color(white: 0.66), location: 1),
                    ]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))

            // A fixed seed keeps the grain identical on every redraw.
            var seed: UInt64 = 0x15C
            func random() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat(seed >> 33) / CGFloat(1 << 31)
            }
            var y: CGFloat = 0
            while y < size.height {
                let start = random() < 0.7 ? 0 : random() * size.width
                let length = random() < 0.7 ? size.width : random() * size.width
                let streak = CGRect(x: start, y: y, width: length, height: 0.5)
                let shade: Color = random() < 0.5 ? .white : .black
                context.fill(Path(streak), with: .color(shade.opacity(0.03 + random() * 0.07)))
                y += 0.5
            }
        }
    }
}

/// Corner badge: an "sn" roundel on a silver panel above the model number.
private struct Badge: View {
    private static let panel = LinearGradient(
        colors: [Color(white: 0.60), Color(white: 0.90), Color(white: 0.72), Color(white: 0.86)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    private static let lettering = LinearGradient(
        colors: [Color(white: 0.98), Color(white: 0.70)], startPoint: .top, endPoint: .bottom)

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                RoundedRectangle(cornerRadius: 4).fill(Self.panel)
                Circle()
                    .fill(Color(white: 0.07))
                    .padding(2)
                Text("sn")
                    .font(.custom("HelveticaNeue-BoldItalic", size: 21))
                    .foregroundStyle(Self.lettering)
                    .offset(y: -1.5)
            }
            .frame(height: 34)
            ZStack {
                RoundedRectangle(cornerRadius: 4).fill(Self.panel)
                Text("15C")
                    .font(.system(size: 17, weight: .black).width(.expanded))
                    .foregroundStyle(Color(white: 0.07))
            }
            .frame(height: 22)
        }
        .padding(4)
        .frame(width: 66)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color(white: 0.05)))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color(white: 0.35), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
    }
}
