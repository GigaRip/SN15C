// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import AppKit
import Observation
import SwiftUI

/// How large the calculator is drawn.
///
/// A size is a multiple of the real HP-15C's: at 1 the calculator is as wide on the screen
/// as the real one is on the desk, worked out from the size the display reports for itself.
/// Because a size is a physical one, the calculator keeps it when it moves to a display
/// with larger or smaller points. It starts at its real size.
@Observable
final class FaceSize {
    static let defaultsKey = "faceSize"

    /// The width of a real HP-15C, in millimeters.
    static let realWidth: CGFloat = 128
    /// The face as it is laid out, in points.
    static let layout = BackView.size
    /// The sizes on offer, as multiples of the real calculator's.
    static let steps: [Double] = [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 2.5, 3]
    /// The points in a millimeter to assume for a display that doesn't say how large it is.
    static let nominalPointsPerMillimeter: CGFloat = 110 / 25.4

    /// The chosen multiple of the real size. Until one is chosen it is 1, the real size.
    private(set) var multiple: Double
    /// The points in a millimeter on the display the calculator is on.
    private(set) var pointsPerMillimeter: CGFloat
    /// The room the calculator may take up on that display, in points.
    private(set) var room: CGSize

    private let defaults: UserDefaults

    init(
        defaults: UserDefaults = .standard, pointsPerMillimeter: CGFloat = FaceSize.nominalPointsPerMillimeter,
        room: CGSize = CGSize(width: CGFloat.infinity, height: CGFloat.infinity)
    ) {
        self.defaults = defaults
        self.pointsPerMillimeter = pointsPerMillimeter
        self.room = room
        let stored = defaults.double(forKey: Self.defaultsKey)
        multiple = stored > 0 ? stored : 1
    }

    // MARK: The size in effect

    /// What the layout is multiplied by to draw the calculator at its real size.
    var actualScale: CGFloat { Self.realWidth * pointsPerMillimeter / Self.layout.width }

    /// The largest the layout can be multiplied by and still fit on the display.
    var largestScale: CGFloat { min(room.width / Self.layout.width, room.height / Self.layout.height) }

    /// What the layout is multiplied by for the size in effect.
    var scale: CGFloat { min(CGFloat(multiple) * actualScale, largestScale) }

    /// The size in effect as a multiple of the real calculator's.
    var current: Double { Double(scale / actualScale) }

    /// The calculator's size on the display, in whole points so that its edges stay sharp.
    var size: CGSize {
        CGSize(width: (Self.layout.width * scale).rounded(), height: (Self.layout.height * scale).rounded())
    }

    // MARK: Choosing a size

    /// Whether the calculator fits on the display at a multiple of its real size.
    func fits(_ step: Double) -> Bool { CGFloat(step) * actualScale <= largestScale + 0.0005 }

    func choose(_ step: Double) {
        multiple = step
        defaults.set(step, forKey: Self.defaultsKey)
    }

    /// The next size up from the one in effect, if there is one that fits.
    var larger: Double? { Self.steps.first { $0 > current + 0.005 && fits($0) } }

    /// The next size down from the one in effect.
    var smaller: Double? { Self.steps.last { $0 < current - 0.005 } }

    // MARK: The display

    /// Measures the display the calculator is on.
    func measure(_ screen: NSScreen?) {
        let density = Self.pointsPerMillimeter(on: screen) ?? Self.nominalPointsPerMillimeter
        let visible = screen?.visibleFrame.size ?? CGSize(width: CGFloat.infinity, height: CGFloat.infinity)
        // Only a change is written, so that nothing is redrawn for a display that is the same.
        if density != pointsPerMillimeter { pointsPerMillimeter = density }
        if visible != room { room = visible }
    }

    /// The points in a millimeter on a display, from the physical size it reports.
    static func pointsPerMillimeter(on screen: NSScreen?) -> CGFloat? {
        guard let screen,
            let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        else { return nil }
        let millimeters = CGDisplayScreenSize(CGDirectDisplayID(number.uint32Value))
        return pointsPerMillimeter(points: screen.frame.size, millimeters: millimeters)
    }

    /// The points in a millimeter on a display of a size in points and in millimeters.
    ///
    /// The diagonals are compared, so a display turned on its side measures the same.
    static func pointsPerMillimeter(points: CGSize, millimeters: CGSize) -> CGFloat? {
        guard millimeters.width > 0, millimeters.height > 0, points.width > 0, points.height > 0 else { return nil }
        return hypot(points.width, points.height) / hypot(millimeters.width, millimeters.height)
    }

    /// What a size is called in the menu.
    static func name(_ step: Double) -> String {
        step == 1 ? "Actual Size" : "\(Int((step * 100).rounded()))%"
    }
}

/// The calculator drawn at the size in effect, taking up the room that size needs.
struct SizedCalculator: View {
    let model: CalculatorModel
    let faceSize: FaceSize

    var body: some View {
        let size = faceSize.size
        CalculatorView(model: model, faceSize: faceSize)
            .fixedSize()
            // Each direction is scaled to a whole number of points of its own, which differs
            // from the other by less than a point over the whole face.
            .scaleEffect(x: size.width / FaceSize.layout.width, y: size.height / FaceSize.layout.height)
            .frame(width: size.width, height: size.height)
    }
}

/// The size commands, as they appear in the View menu and in the menu on the case.
struct SizeMenuItems: View {
    let faceSize: FaceSize
    /// The menu on the case shows no shortcuts: its own are the View menu's.
    var shortcuts = true

    var body: some View {
        shortcut(Button("Actual Size") { faceSize.choose(1) }, "0")
        shortcut(Button("Larger") { if let step = faceSize.larger { faceSize.choose(step) } }, "+")
            .disabled(faceSize.larger == nil)
        shortcut(Button("Smaller") { if let step = faceSize.smaller { faceSize.choose(step) } }, "-")
            .disabled(faceSize.smaller == nil)
        Divider()
        ForEach(FaceSize.steps, id: \.self) { step in
            Toggle(
                FaceSize.name(step),
                isOn: Binding(get: { faceSize.multiple == step }, set: { _ in faceSize.choose(step) })
            )
            .disabled(!faceSize.fits(step))
        }
    }

    @ViewBuilder private func shortcut(_ button: some View, _ key: KeyEquivalent) -> some View {
        if shortcuts { button.keyboardShortcut(key, modifiers: .command) } else { button }
    }
}
