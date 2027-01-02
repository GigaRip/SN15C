// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import SwiftUI

/// A borderless window has no shadow by default. This turns the system shadow on;
/// macOS shapes it to the opaque content, so it follows the calculator's rounded corners.
struct WindowShadow: NSViewRepresentable {
    final class Probe: NSView {
        var faceSize: FaceSize?
        /// Where the middle of the window was when it last moved, and how large it then was.
        private var center: CGPoint?
        private var size = CGSize.zero
        private var isRecentering = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            window.hasShadow = true
            KeyableWindow.adopt(window)
            // Recompute once the content has drawn, so the shadow matches its outline.
            DispatchQueue.main.async { window.invalidateShadow() }

            faceSize?.measure(window.screen)
            let notifications = NotificationCenter.default
            notifications.addObserver(
                self, selector: #selector(screenChanged), name: NSWindow.didChangeScreenNotification, object: window)
            notifications.addObserver(
                self, selector: #selector(screenChanged), name: NSApplication.didChangeScreenParametersNotification,
                object: nil)
            notifications.addObserver(
                self, selector: #selector(windowMoved), name: NSWindow.didMoveNotification, object: window)
            notifications.addObserver(
                self, selector: #selector(windowResized), name: NSWindow.didResizeNotification, object: window)
        }

        /// The window is on another display, or its display has changed resolution.
        @objc private func screenChanged() {
            faceSize?.measure(window?.screen)
        }

        @objc private func windowMoved() {
            // A move that comes with a change of size is part of that change, which
            // `windowResized` deals with.
            guard let window, !isRecentering, window.frame.size == size || center == nil else { return }
            center = CGPoint(x: window.frame.midX, y: window.frame.midY)
            size = window.frame.size
        }

        /// Keeps the calculator where it is when it changes size: it grows and shrinks about
        /// its middle, and stays on its display.
        @objc private func windowResized() {
            guard let window else { return }
            let frame = window.frame
            defer { window.invalidateShadow() }
            guard let middle = center, size != .zero, frame.size != size else {
                center = CGPoint(x: frame.midX, y: frame.midY)
                size = frame.size
                return
            }
            size = frame.size
            var origin = CGPoint(x: middle.x - frame.width / 2, y: middle.y - frame.height / 2)
            if let visible = (window.screen ?? NSScreen.main)?.visibleFrame {
                origin.x = max(min(origin.x, visible.maxX - frame.width), visible.minX)
                origin.y = max(min(origin.y, visible.maxY - frame.height), visible.minY)
            }
            origin = CGPoint(x: origin.x.rounded(), y: origin.y.rounded())
            isRecentering = true
            window.setFrameOrigin(origin)
            isRecentering = false
            // The middle is kept as it was unless the display's edge moved the window, so
            // that going up a size and back down returns it to where it started.
            let moved = CGPoint(x: origin.x + frame.width / 2, y: origin.y + frame.height / 2)
            if abs(moved.x - middle.x) > 1 || abs(moved.y - middle.y) > 1 { center = moved }
        }
    }

    let faceSize: FaceSize

    /// Keeps the shadow matched to the content while it changes shape, as during the flip.
    static func follow(for duration: TimeInterval) {
        let end = Date().addingTimeInterval(duration)
        Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { timer in
            NSApp.windows.forEach { $0.invalidateShadow() }
            if Date() >= end { timer.invalidate() }
        }
    }

    func makeNSView(context: Context) -> Probe {
        let probe = Probe()
        probe.faceSize = faceSize
        return probe
    }

    func updateNSView(_ nsView: Probe, context: Context) { nsView.faceSize = faceSize }
}
