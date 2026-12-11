// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import AVFoundation
import Foundation
import SwiftUI
import Testing
@testable import SN15C

/// The app around the engine: the table of keys the keyboard is drawn from, the Mac
/// keyboard shortcuts, the key click, and what is kept between launches.
@MainActor
@Suite struct AppTests {
    // MARK: - The table of keys the keyboard is drawn from

    @Test func everyKeyHasOneButton() {
        let drawn = KeyLayout.keys.map(\.key)
        #expect(drawn.count == Key.allCases.count)
        #expect(Set(drawn) == Set(Key.allCases))
    }

    @Test func noTwoButtonsShareAPosition() {
        var taken: [Int: Key] = [:]
        for spec in KeyLayout.keys {
            #expect((0..<4).contains(spec.row) && (0..<10).contains(spec.col), "\(spec.key) is off the keyboard")
            let cell = spec.row * 10 + spec.col
            #expect(taken[cell] == nil, "\(spec.key) is on top of \(String(describing: taken[cell]))")
            taken[cell] = spec.key
        }
        // ENTER is two rows tall, so the only gap is the place beneath it.
        let enter = KeyLayout.keys.first { $0.key == .enter }
        #expect(enter?.row == 2 && enter?.col == 5)
        let gaps = (0..<40).filter { taken[$0] == nil }
        #expect(gaps == [35])
    }

    @Test func buttonsAreWhereTheirKeycodesSay() {
        // A program line names a key by its row and column, counted from 1, with the
        // tenth column written as 0. The fixtures check those keycodes against the
        // firmware, so this ties each button's place to the real keyboard. Digit keys
        // are named by their digit, and are checked by their labels in the next test.
        // ON, f and g are never part of a program line.
        for spec in KeyLayout.keys where spec.key.digit == nil && ![.on, .shiftF, .shiftG].contains(spec.key) {
            #expect(spec.key.keycode == "\(spec.row + 1)\((spec.col + 1) % 10)", "\(spec.key) is in the wrong place")
        }
    }

    @Test func digitButtonsAreLabelledWithTheirDigits() {
        let digits = KeyLayout.keys.filter { $0.key.digit != nil }
        #expect(digits.count == 10)
        for spec in digits {
            #expect(spec.label == String(spec.key.digit!), "\(spec.key) is labelled \(spec.label)")
        }
    }

    @Test func theFiveLetteredKeysCarryTheirLetters() {
        // A to E are the gold legends of the first five keys, in order.
        let letters = KeyLayout.keys.filter { $0.row == 0 && $0.col < 5 }.sorted { $0.col < $1.col }.map(\.fLabel)
        #expect(letters == ["A", "B", "C", "D", "E"])
    }

    @Test func theClearBracketSitsOverItsFourKeys() {
        #expect(KeyLayout.groups.count == 1)
        let clear = KeyLayout.groups[0]
        let under = KeyLayout.keys.filter { $0.row == clear.row && (clear.firstCol...clear.lastCol).contains($0.col) }
        #expect(under.sorted { $0.col < $1.col }.map(\.fLabel) == ["Σ", "PRGM", "REG", "PREFIX"])
    }

    // MARK: - Mac keyboard shortcuts

    @Test func macKeyboardShortcutsSendTheirKeys() {
        func shortcut(_ characters: String) -> Key? {
            CalculatorView.shortcut(for: KeyEquivalent(Character(characters)), characters: characters)
        }
        // A digit is the button with that label.
        for spec in KeyLayout.keys where spec.key.digit != nil {
            #expect(shortcut(spec.label) == spec.key)
        }
        #expect(shortcut("+") == .add)
        #expect(shortcut("-") == .subtract)
        #expect(shortcut("*") == .multiply)
        #expect(shortcut("/") == .divide)
        #expect(shortcut(".") == .dot)
        #expect(CalculatorView.shortcut(for: .return, characters: "\r") == .enter)
        #expect(CalculatorView.shortcut(for: .delete, characters: "\u{7F}") == .bsp)
        #expect(CalculatorView.shortcut(for: .space, characters: " ") == .rs)
        // A letter, in either case, is the key it stands for.
        let letters: [String: Key] = ["e": .eex, "n": .chs, "f": .shiftF, "g": .shiftG, "s": .sto, "r": .rcl]
        for (letter, key) in letters {
            #expect(shortcut(letter) == key)
            #expect(shortcut(letter.uppercased()) == key)
        }
        // Nothing else is a shortcut.
        for other in ["a", "b", "c", "d", "h", "x", "=", ",", "%"] {
            #expect(shortcut(other) == nil, "\(other) should not be a shortcut")
        }
    }

    @Test func shortcutsWorkTheCalculator() {
        let model = CalculatorModel(calculator: Calculator())
        for characters in ["2", "\r", "3", "+"] {
            let key = characters == "\r"
                ? CalculatorView.shortcut(for: .return, characters: characters)
                : CalculatorView.shortcut(for: KeyEquivalent(Character(characters)), characters: characters)
            model.keyDown(key!)
            model.keyUp()
        }
        #expect(model.calculator.x == .number(DecimalFloat(5)))
    }

    // MARK: - The key click

    @Test func keyClickIsAPlayableSound() throws {
        let wav = KeySound.clickWAV()
        let player = try AVAudioPlayer(data: wav)
        #expect(player.duration > 0.03 && player.duration < 0.05)
        #expect(player.numberOfChannels == 1)
    }

    // MARK: - Continuous memory

    /// Stands in for the defaults the app keeps its state in.
    private final class Shelf {
        var data: Data?
        func launch() -> CalculatorModel { CalculatorModel(saved: data, store: { self.data = $0 }) }
    }

    private static func press(_ text: String, on model: CalculatorModel) {
        for key in Machine.keys(text) {
            model.keyDown(key)
            model.keyUp()
        }
    }

    @Test func aFirstLaunchIsAFreshCalculator() {
        let shelf = Shelf()
        #expect(shelf.launch().calculator == Calculator())
    }

    @Test func everythingIsKeptBetweenLaunches() {
        let shelf = Shelf()
        let first = shelf.launch()
        // A stack, LAST X, a register, the index register, a flag, the format, the
        // angle mode, User mode, a statistic, a matrix, Complex mode and a program.
        // Keys are named by their faces: g R/S is P/R, f SST is LBL, g GSB is RTN, f 8 is
        // SCI, g 8 is RAD, f RCL is USER, STO TAN is STO I, g 4 is SF, f SIN is DIM and
        // f TAN is I.
        Self.press("g R/S f SST A 2 * g GSB g R/S", on: first)
        Self.press("f 8 3 g 8 f RCL 7 STO 1 9 STO TAN g 4 1", on: first)
        Self.press("2 ENTER 2 f SIN A 4 STO A", on: first)
        Self.press("1 ENTER 2 S+ 3 ENTER 4 f TAN 6 ENTER 5 +", on: first)

        let second = shelf.launch()
        #expect(second.calculator == first.calculator)
        #expect(second.lcd == first.lcd)
        #expect(second.calculator.program.count == 4)
        #expect(second.calculator.registers[1] == .number(DecimalFloat(7)))
        #expect(second.calculator.complexMode)
        // The program still runs. User mode goes off, then g 5 8 leaves Complex mode.
        var machine = Machine(calculator: second.calculator)
        machine.press("f RCL g 5 8 8 f A")
        #expect(machine.calculator.x == .number(DecimalFloat(16)))
    }

    @Test func itWakesInRunModeWithNothingRunning() {
        let shelf = Shelf()
        let first = shelf.launch()
        Self.press("g R/S f SST B 1 +", on: first)
        #expect(first.calculator.programMode)

        let second = shelf.launch()
        #expect(!second.calculator.programMode)
        #expect(!second.calculator.running)
        #expect(second.calculator.program == first.calculator.program)
    }

    @Test func aPrefixHalfKeyedIsForgotten() {
        let shelf = Shelf()
        let first = shelf.launch()
        Self.press("5 STO", on: first)

        // The next key is another digit of the number being keyed, not the register to
        // store it in.
        let second = shelf.launch()
        Self.press("3", on: second)
        #expect(second.calculator.x == .number(DecimalFloat(53)))
        #expect(second.calculator.registers[3] == .zero)
    }

    @Test func savedStateThatCannotBeReadIsAFreshCalculator() {
        let shelf = Shelf()
        shelf.data = Data("not a calculator".utf8)
        #expect(shelf.launch().calculator == Calculator())
    }

    @Test func offIsKeptToo() {
        let shelf = Shelf()
        let first = shelf.launch()
        Self.press("4 ENTER ON", on: first)
        #expect(!first.calculator.isOn)

        let second = shelf.launch()
        #expect(!second.calculator.isOn)
        Self.press("ON", on: second)
        #expect(second.calculator.isOn)
        #expect(second.calculator.x == .number(DecimalFloat(4)))
    }
}
