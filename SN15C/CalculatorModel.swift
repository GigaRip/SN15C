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

/// Owns the calculator state, persists it (continuous memory), and handles what takes
/// time: keys being held, keys repeating, and programs running.
@Observable
final class CalculatorModel {
    private static let storageKey = "calculatorState"

    private(set) var calculator: Calculator
    /// Keeps the state between launches.
    private let store: (Data) -> Void
    private var releaseTask: Task<Void, Never>?
    private var repeatTask: Task<Void, Never>?
    private var runTask: Task<Void, Never>?
    private var blinkTask: Task<Void, Never>?
    /// False during the dark half of the "running" flash.
    private var runningShown = true
    /// False during the dark half of the blink that follows an overflow.
    private var blinkShown = true

    private static let flashInterval = 0.3

    /// What the display shows: the calculator's own LCD, with "running" blinking while a program runs.
    var lcd: LCD {
        var lcd = calculator.lcd
        let hidden = calculator.running ? calculator.error == nil && !runningShown : calculator.blinking && !blinkShown
        if hidden {
            lcd.cells = [LCD.Cell](repeating: LCD.Cell(), count: LCD.cellCount)
        }
        return lcd
    }

    /// A model that picks up where the last one left off, in the app's own defaults.
    convenience init() {
        self.init(
            saved: UserDefaults.standard.data(forKey: Self.storageKey),
            store: { UserDefaults.standard.set($0, forKey: Self.storageKey) })
    }

    /// A model that starts from saved state, if there is any that can be read, and
    /// hands each new state to `store`.
    init(saved: Data?, store: @escaping (Data) -> Void) {
        self.store = store
        if let data = saved,
           let saved = try? JSONDecoder().decode(Calculator.self, from: data) {
            calculator = saved
            calculator.transient = nil
            calculator.heldAction = nil
            // Like the real machine, it always wakes up in Run mode with nothing running.
            calculator.programMode = false
            calculator.running = false
            calculator.pausing = false
            calculator.wakingWithOn = nil
            calculator.selfTest = nil
            calculator.entryKeys = []
        } else {
            calculator = Calculator()
        }
    }

    /// A model showing a given state, without loading the saved one. Used for rendering screenshots.
    init(calculator: Calculator) {
        self.store = { _ in }
        self.calculator = calculator
    }

    /// Picks up a display left blinking when the app last quit.
    func resume() { blinkIfNeeded() }

    /// The key that ON has used from the Mac keyboard, `.` or `−`, from then until that
    /// key press has been seen, so that the same press doesn't also act on its own.
    private(set) var keyTakenByOn: Key?

    /// The key's own press, arriving after ON has used it. Returns true if this was it.
    func passOver(_ key: Key, released: Bool) -> Bool {
        guard keyTakenByOn == key else { return false }
        if released { keyTakenByOn = nil }
        return true
    }

    /// ON `.`, ON `×` and ON `−`: the calculator has just been switched on by an ON press that is
    /// still down, and the other key is down on the Mac keyboard. The keyboard is asked
    /// directly because key presses don't arrive while the mouse button is held on a key.
    private func takeKeyForOn() {
        guard calculator.wakingWithOn == true else { return }
        // Each key on the main keyboard, and on the keypad.
        var candidates: [(key: Key, codes: [Int])] = [
            (.dot, [47, 65]), (.subtract, [27, 78]), (.multiply, [67]),
        ]
        // On the main keyboard `*` is Shift with 8.
        if CGEventSource.flagsState(.combinedSessionState).contains(.maskShift) {
            candidates.append((.multiply, [28]))
        }
        for candidate in candidates {
            let isDown = candidate.codes.contains {
                CGEventSource.keyState(.combinedSessionState, key: CGKeyCode($0))
            }
            guard isDown else { continue }
            calculator.keyDown(candidate.key)
            keyTakenByOn = candidate.key
            return
        }
    }

    /// A key goes down, under the pointer or on the Mac keyboard.
    func keyDown(_ key: Key) {
        releaseTask?.cancel()
        repeatTask?.cancel()
        if key != keyTakenByOn { keyTakenByOn = nil }
        let wasBackStep = calculator.entryKeys.last == .shiftG
        if !calculator.keyDown(key) { NSSound.beep() }
        if key == .on { takeKeyForOn() }
        save()
        runProgramIfNeeded()  // stops the loop if this key halted a running program
        blinkIfNeeded()

        // In Program mode SST and BST move on through memory for as long as they are held.
        if calculator.programMode, key == .sst {
            repeatTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(0.6))
                while !Task.isCancelled, let self, self.calculator.programMode {
                    if wasBackStep { self.calculator.press(.shiftG) }
                    self.calculator.press(.sst)
                    try? await Task.sleep(for: .seconds(0.15))
                }
            }
        }
    }

    /// The key comes back up: held displays go away, and SST, R/S, GSB and the label keys act.
    func keyUp() {
        releaseTask?.cancel()
        repeatTask?.cancel()
        takeKeyForOn()
        calculator.keyUp()
        save()
        runProgramIfNeeded()
        blinkIfNeeded()
    }

    /// A press with nothing to say how long the key was down, as VoiceOver and other
    /// accessibility clients send. Anything shown only while a key is held stays up
    /// for a moment, standing in for the hold.
    func press(_ key: Key) {
        keyDown(key)
        guard calculator.transient != nil else {
            keyUp()
            return
        }
        releaseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            self?.keyUp()
        }
    }

    /// Steps a running program in small batches so the display stays live and any key can stop it.
    private func runProgramIfNeeded() {
        runTask?.cancel()
        guard calculator.running else { return }
        runningShown = true
        let started = Date()
        runTask = Task { @MainActor [weak self] in
            while let self, self.calculator.running, !Task.isCancelled {
                let phase = Int(Date().timeIntervalSince(started) / Self.flashInterval)
                if self.runningShown != phase.isMultiple(of: 2) { self.runningShown.toggle() }
                for _ in 0..<25 where self.calculator.running && !self.calculator.pausing {
                    self.calculator.step()
                }
                if self.calculator.pausing {
                    // PSE: show X for about a second.
                    self.calculator.running = false
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }
                    self.calculator.pausing = false
                    self.calculator.running = true
                } else {
                    try? await Task.sleep(for: .milliseconds(15))
                }
            }
            self?.save()
            self?.blinkIfNeeded()
        }
    }

    /// Blinks the display for as long as flag 9 says a number has overflowed.
    private func blinkIfNeeded() {
        guard calculator.blinking else {
            blinkTask?.cancel()
            blinkTask = nil
            blinkShown = true
            return
        }
        guard blinkTask == nil else { return }
        blinkTask = Task { @MainActor [weak self] in
            while !Task.isCancelled, let self, self.calculator.blinking {
                try? await Task.sleep(for: .seconds(Self.flashInterval))
                guard !Task.isCancelled else { return }
                self.blinkShown.toggle()
            }
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(calculator) {
            store(data)
        }
    }
}
