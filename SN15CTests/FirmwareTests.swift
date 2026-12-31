// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import Foundation
import Testing
@testable import SN15C

/// Replays key sequences recorded from the HP-15C's own firmware and checks that
/// SN-15C shows the same thing, position for position, after every key.
///
/// The recordings in `Fixtures/` were made by running HP's original microcode on a
/// processor simulator. They hold only keys and the displays that resulted, so they
/// run here without the ROM. Each file's header says how to regenerate it.
struct FirmwareTests {
    static let fixtures = [
        "math", "number-entry-and-display", "statistics", "complex", "matrix", "matrix-residuals-and-norms",
        "program-entry", "program-run", "registers-flags-and-stack", "solve-and-integrate",
        "solve-and-integrate-nested", "solve-and-integrate-stopped", "stepping-and-end-of-memory",
        "corrected-differences", "keyboard-skips-and-pending-returns", "prefixes-overflow-and-any-keys",
        "matrix-last-digits", "matrices-past-the-range", "statistics-last-digits",
    ]

    @Test(arguments: fixtures) func matchesTheRecordedFirmware(_ name: String) throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/\(name).txt")
        let lines = try String(contentsOf: url, encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: true)

        var problems: [String] = []
        var sequences = 0
        var knownDifference: String?
        var index = 0
        while index < lines.count {
            let line = lines[index]
            if line.hasPrefix("#") {
                index += 1
                continue
            }
            if line.hasPrefix("!") {
                knownDifference = String(line.dropFirst(2))
                index += 1
                continue
            }
            let keys = line.split(separator: " ").map(String.init)
            let entries = lines[index + 1].split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            index += 2
            sequences += 1

            let mismatch = Self.firstMismatch(keys: keys, entries: entries)
            if let reason = knownDifference {
                // A recorded difference that has gone away deserves a look: either the
                // engine changed, or the note in the README is out of date.
                if mismatch == nil { problems.append("no longer differs (\(reason)):\n  \(line)") }
            } else if let mismatch {
                problems.append("\(mismatch)\n  \(line)")
            }
            knownDifference = nil
        }

        #expect(sequences > 0)
        #expect(
            problems.isEmpty,
            "\(problems.count) of \(sequences) sequences in \(name) disagree with the firmware:\n\(problems.prefix(5).joined(separator: "\n"))")
    }

    /// Plays the keys and returns a description of the first step whose display differs.
    private static func firstMismatch(keys: [String], entries: [String]) -> String? {
        guard keys.count == entries.count else { return "fixture has \(entries.count) entries for \(keys.count) keys" }
        var calc = Calculator()
        for (step, name) in keys.enumerated() {
            guard let key = Key(rawValue: name) else { return "unknown key \(name)" }
            calc.keyDown(key)
            let held = snapshot(calc)
            calc.keyUp()
            if calc.running { calc.run(maxSteps: 200_000) }
            let shown = snapshot(calc)

            let fields = entries[step].split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            if shown.display != fields[0] || shown.annunciators != fields[1] {
                return "step \(step + 1) (\(name)): firmware \"\(fields[0])\" [\(fields[1])], SN-15C \"\(shown.display)\" [\(shown.annunciators)]"
            }
            // A display that exists only while the key is down: the mantissa, MEM, a matrix
            // descriptor or element name, and the program line shown by SST, BST, R/S and
            // GSB in Run mode.
            if fields.count == 5, held.display != fields[2] || held.annunciators != fields[3] {
                return "step \(step + 1) (\(name)) while held: firmware \"\(fields[2])\" [\(fields[3])], SN-15C \"\(held.display)\" [\(held.annunciators)]"
            }
        }
        return nil
    }

    /// The display as the fixtures write it: all eleven positions, untrimmed, with
    /// "." and "," following the position they belong to, plus the lit annunciators.
    private static func snapshot(_ calc: Calculator) -> (display: String, annunciators: String) {
        let lcd = calc.lcd
        var display = ""
        for cell in lcd.cells {
            if cell.dot && cell.char == " " {
                display += " ."
            } else {
                display.append(cell.char)
                if cell.dot { display += "." }
                if cell.comma { display += "," }
            }
        }
        var annunciators = ""
        if lcd.user { annunciators += "U" }
        if lcd.f { annunciators += "f" }
        if lcd.g { annunciators += "g" }
        if lcd.grad { annunciators += "G" }
        if lcd.rad || lcd.grad { annunciators += "R" }
        if lcd.complex { annunciators += "C" }
        if lcd.prgm { annunciators += "P" }
        if calc.blinking { annunciators += "*" }
        return (display, annunciators)
    }
}
