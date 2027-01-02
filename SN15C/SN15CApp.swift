// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import Sparkle
import SwiftUI

/// Makes sure the calculator is on screen and stays running.
///
/// SwiftUI doesn't always open the app's one window: when the app starts without becoming
/// active (opened behind another app, or with Sparkle's update prompt taking the front),
/// no calculator appears. With no window of its own, closing any other window — such as
/// that prompt — then counted as closing the last one, and the app quit.
final class AppDelegate: NSObject, NSApplicationDelegate {
    static let windowID = "main"

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // After SwiftUI has had its chance to open the window itself.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.showCalculatorIfMissing() }
    }

    /// Clicking the Dock icon brings the calculator back if it isn't showing.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showCalculatorIfMissing()
        return true
    }

    private func showCalculatorIfMissing() {
        let isShowing = NSApp.windows.contains { window in
            window.isVisible && window.identifier?.rawValue.hasPrefix(Self.windowID) == true
        }
        if !isShowing { EnvironmentValues().openWindow(id: Self.windowID) }
    }
}

@main
struct SN15CApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = CalculatorModel()
    @State private var faceSize = FaceSize()

    /// Drives in-app updates via Sparkle. Held for the app's lifetime so the updater keeps
    /// running; `startingUpdater: true` begins checking for updates at launch.
    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )

    var body: some Scene {
        Window("SN-15C", id: AppDelegate.windowID) {
            SizedCalculator(model: model, faceSize: faceSize)
                .background(WindowShadow(faceSize: faceSize))
        }
        // No title bar or window background: the calculator body is the window.
        .windowStyle(.plain)
        .windowResizability(.contentSize)
        .windowBackgroundDragBehavior(.enabled)
        .commands {
            CommandGroup(after: .appInfo) {
                CheckForUpdatesView(updater: updaterController.updater)
            }
            CommandGroup(before: .toolbar) {
                SizeMenuItems(faceSize: faceSize)
                Divider()
            }
        }
    }
}
