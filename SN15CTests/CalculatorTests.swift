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

/// Drives the calculator by key names, as the manual's examples are written.
///
/// Shifted functions are written as the shift followed by the key's primary legend, so
/// `g sqrt` is x². A run of digits, such as `123.4`, is keyed one key at a time. `A` to
/// `E` are the top row's first five keys.
struct Machine {
    var calculator = Calculator()

    private static let names: [String: Key] = [
        "0": .d0, "1": .d1, "2": .d2, "3": .d3, "4": .d4, "5": .d5, "6": .d6, "7": .d7, "8": .d8, "9": .d9,
        ".": .dot, "ENTER": .enter, "+": .add, "-": .subtract, "*": .multiply, "/": .divide,
        "f": .shiftF, "g": .shiftG, "STO": .sto, "RCL": .rcl, "CHS": .chs, "EEX": .eex,
        "sqrt": .sqrt, "ex": .ex, "10x": .tenx, "yx": .yx, "1/x": .inv, "SST": .sst, "GTO": .gto,
        "SIN": .sin, "COS": .cos, "TAN": .tan, "R/S": .rs, "GSB": .gsb, "Rdn": .rollDown, "x<>y": .swap,
        "bsp": .bsp, "S+": .sigmaPlus, "ON": .on,
        "A": .sqrt, "B": .ex, "C": .tenx, "D": .yx, "E": .inv,
    ]

    /// A name that is not a key is recorded as a failure of the running test and left out,
    /// so a mistyped key shows up as a named failure and the other tests still run.
    static func keys(_ text: String) -> [Key] {
        text.split(separator: " ").flatMap { token -> [Key] in
            if let key = names[String(token)] { return [key] }
            let digits = token.compactMap { names[String($0)] }
            guard digits.count == token.count else {
                Issue.record("\"\(token)\" in \"\(text)\" is not a key name.")
                return []
            }
            return digits
        }
    }

    /// Presses the keys, running any program they start to its end, and returns the display.
    @discardableResult
    mutating func press(_ text: String) -> String {
        for key in Self.keys(text) {
            calculator.press(key)
            finish()
        }
        return display
    }

    mutating func finish() {
        var steps = 0
        while calculator.running || calculator.pausing, steps < 2_000_000 {
            if calculator.pausing {
                calculator.pausing = false
                calculator.running = true
            }
            calculator.step()
            steps += 1
        }
    }

    /// What the display shows while the last of the keys is held down.
    mutating func hold(_ text: String) -> String {
        let keys = Self.keys(text)
        guard let last = keys.last else { return display }
        for key in keys.dropLast() { calculator.press(key) }
        calculator.keyDown(last)
        let shown = display
        calculator.keyUp()
        finish()
        return shown
    }

    var display: String { calculator.lcd.text }

    /// The imaginary part of X, as f (i) shows it.
    mutating func imaginary() -> String { hold("f COS") }
}

@Suite struct ArithmeticTests {
    @Test func stackArithmetic() {
        var m = Machine()
        #expect(m.press("1 ENTER 2 +") == "3.0000")
        #expect(m.press("9 ENTER 17 + 4 - 4 /") == "5.5000")
        #expect(m.press("2 sqrt") == "1.4142")
        #expect(m.press("g ENTER") == "2.0000")
    }

    @Test func numberFunctions() {
        var m = Machine()
        #expect(m.press("8 f 0") == "40,320.0000")
        #expect(m.press("4.5 f 0") == "52.3428")
        #expect(m.press("200 ENTER 25 g yx") == "50.0000")
        #expect(m.press("15.76 ENTER 14.12 g 1/x") == "-10.4061")
        #expect(m.press("52 ENTER 4 g +") == "270,725.0000")
        #expect(m.press("52 ENTER 4 f +") == "6,497,400.000")
        #expect(m.press("123.4567 g STO") == "123.0000")
        #expect(m.press("123.4567 f STO") == "0.4567")
        #expect(m.press("12.3 CHS g CHS") == "12.3000")
    }

    @Test func timeAndAngleConversions() {
        var m = Machine()
        #expect(m.press("1.3 g 2") == "1.5000")
        #expect(m.press("f 2") == "1.3000")
        #expect(m.press("5 ENTER 30 f 1") == "29.8858")
        #expect(m.press("g 1") == "30.0000")
        #expect(m.press("180 f 3") == "3.1416")
        #expect(m.press("g 3") == "180.0000")
    }

    @Test func trigonometry() {
        var m = Machine()
        #expect(m.press("45 SIN") == "0.7071")
        #expect(m.press("30 SIN") == "0.5000")
        #expect(m.press("g SIN") == "30.0000")
        #expect(m.press("90 COS") == "0.0000")
        #expect(m.press("180 SIN") == "0.0000")
        // Radians reduce by the calculator's own 13-digit π.
        m.press("g 8")
        #expect(m.calculator.lcd.rad)
        #expect(m.press("g EEX SIN") == "-4.1000  -10")
        m.press("g 9")
        #expect(m.calculator.lcd.grad)
        #expect(m.press("100 SIN") == "1.0000")
        m.press("g 7")
        #expect(m.press("1 f GTO SIN") == "1.1752")
        #expect(m.press("g GTO SIN") == "1.0000")
    }

    @Test func logarithmsAndPowers() {
        var m = Machine()
        #expect(m.press("1 ex") == "2.7183")
        #expect(m.press("g ex") == "1.0000")
        #expect(m.press("3 10x") == "1,000.0000")
        #expect(m.press("g 10x") == "3.0000")
        #expect(m.press("2 ENTER 10 yx") == "1,024.0000")
        #expect(m.press("2 CHS ENTER 3 yx") == "-8.0000")
        #expect(m.press("4 1/x") == "0.2500")
        #expect(m.press("12 g sqrt") == "144.0000")
    }

    @Test func errors() {
        var m = Machine()
        #expect(m.press("1 ENTER 0 /") == "Error  0")
        // Any key clears the message and leaves the stack as it was.
        #expect(m.press("bsp") == "0.0000")
        #expect(m.press("1 CHS sqrt") == "Error  0")
        m.press("bsp")
        #expect(m.press("STO 2 5") == "5")
        // CHS does nothing to a zero being keyed in.
        #expect(m.press("RCL 7 0 CHS") == "0")
    }

    @Test func overflowBlinksUntilCleared() {
        var m = Machine()
        #expect(m.press("1 EEX 99 ENTER 10 *") == "9.999999 99")
        #expect(m.calculator.blinking)
        m.press("bsp")
        #expect(!m.calculator.blinking)
        #expect(m.display == "9.999999 99")
    }
}

@Suite struct DisplayTests {
    @Test func formats() {
        var m = Machine()
        #expect(m.press("123.4567895 f 7 4") == "123.4568")
        #expect(m.press("f 8 2") == "1.23     02")
        #expect(m.press("f 9 2") == "123.     00")
        #expect(m.press("f 8 8") == "1.234567 02")
        #expect(m.press("f 7 9") == "123.4567895")
        #expect(m.press("f 7 4 1 ENTER 3 /") == "0.3333")
        #expect(m.press("12345 f 9 3") == "12.35    03")
    }

    @Test func digitEntry() {
        var m = Machine()
        #expect(m.press("1234567") == "1,234,567")
        #expect(m.press("bsp bsp") == "12,345")
        #expect(m.press("CHS") == "-12,345")
        #expect(m.press(". 5") == "-12,345.5")
        #expect(m.press("ENTER") == "-12,345.5000")
        #expect(m.press("EEX 5 CHS") == "1      -05")
        #expect(m.press("ENTER") == "1.0000  -05")
    }

    @Test func mantissaAndMemory() {
        var m = Machine()
        #expect(m.hold("g EEX f bsp") == "3141592654")
        #expect(m.display == "3.1416")
        #expect(m.hold("g RCL") == "19 46  0-0")
    }

    @Test func prefixAnnunciators() {
        var m = Machine()
        m.press("f")
        #expect(m.calculator.lcd.f)
        m.press("g")
        #expect(m.calculator.lcd.g && !m.calculator.lcd.f)
        m.press("f RCL")
        #expect(m.calculator.lcd.user)
    }

    @Test func pointAndCommaExchange() {
        var m = Machine()
        m.press("1234.5 ENTER")
        m.calculator.keyDown(.on)
        m.calculator.keyUp()
        m.calculator.keyDown(.on)
        m.calculator.keyDown(.dot)
        m.calculator.keyUp()
        #expect(m.display == "1.234,5000")
    }

    @Test func resettingContinuousMemory() {
        var m = Machine()
        m.press("5 STO 1 ON")
        m.calculator.keyDown(.on)
        m.calculator.keyDown(.subtract)
        m.calculator.keyUp()
        #expect(m.display == "Pr Error")
        #expect(m.press("bsp") == "0.0000")
        #expect(m.press("RCL 1") == "0.0000")
    }
}

@Suite struct StorageTests {
    @Test func registersAndArithmetic() {
        var m = Machine()
        #expect(m.press("5 STO 1 3 STO + 1 RCL 1") == "8.0000")
        #expect(m.press("RCL * 1") == "64.0000")
        #expect(m.press("7 STO . 5 RCL . 5") == "7.0000")
        #expect(m.press("2 STO / 1 RCL 1") == "4.0000")
    }

    @Test func indexRegister() {
        var m = Machine()
        m.press("7 STO TAN 42 STO COS")
        #expect(m.press("RCL 7") == "42.0000")
        #expect(m.press("RCL TAN") == "7.0000")
        #expect(m.press("1 STO + COS RCL COS") == "43.0000")
        #expect(m.press("99 f 4 TAN") == "7.0000")
        #expect(m.press("RCL TAN") == "99.0000")
        #expect(m.press("f 4 7") == "43.0000")
    }

    @Test func allocatingRegisters() {
        var m = Machine()
        m.press("54 f SIN COS")
        #expect(m.hold("g RCL") == "54 11  0-0")
        #expect(m.press("RCL SIN COS") == "54.0000")
        // Registers above R.9 are reached through the Index register.
        #expect(m.press("54 STO TAN 7 STO COS RCL COS") == "7.0000")
        m.press("19 f SIN COS")
        #expect(m.press("RCL . 9") == "0.0000")
        #expect(m.press("RCL COS") == "Error  3")
    }

    @Test func statistics() {
        var m = Machine()
        m.press("f GSB")
        #expect(m.press("4.63 ENTER 0 S+ 4.78 ENTER 20 S+ 6.61 ENTER 40 S+ 7.21 ENTER 60 S+ 7.78 ENTER 80 S+") == "5.0000")
        #expect(m.press("g 0") == "40.0000")
        #expect(m.press("x<>y") == "6.2020")
        #expect(m.press("g .") == "31.6228")
        #expect(m.press("f S+") == "4.4560")
        #expect(m.press("x<>y") == "0.0437")
        #expect(m.press("70 f .") == "7.5115")
        #expect(m.press("x<>y") == "0.9661")
        #expect(m.press("RCL S+") == "200.0000")
        #expect(m.press("7.78 ENTER 80 g S+") == "4.0000")
        #expect(m.press("f GSB g 0") == "Error  2")
    }

    @Test func randomNumbers() {
        var m = Machine()
        m.press(".5 STO f ENTER")
        #expect(m.press("RCL f ENTER") == "0.5000")
        let first = m.press("f ENTER")
        m.press(".5 STO f ENTER")
        #expect(m.press("f ENTER") == first)
        #expect(m.press("f ENTER") != first)
    }

    @Test func continuousMemorySurvivesEncoding() throws {
        var m = Machine()
        m.press("g R/S f SST A 2 * g GSB g R/S 5 STO 3 2 ENTER 2 f SIN A g 8 f 8 3")
        let data = try JSONEncoder().encode(m.calculator)
        let restored = try JSONDecoder().decode(Calculator.self, from: data)
        #expect(restored == m.calculator)
    }
}

@Suite struct ProgramTests {
    @Test func hornerExample() {
        var m = Machine()
        m.press("g R/S f Rdn f SST A STO 0 5 * 2 + RCL 0 * RCL 0 * RCL 0 * g GSB g R/S")
        #expect(m.press("7 f A") == "12,691.0000")
        #expect(m.press("2 GSB A") == "96.0000")
    }

    @Test func lineDisplay() {
        var m = Machine()
        m.press("g R/S f Rdn")
        #expect(m.calculator.lcd.prgm)
        #expect(m.display == "000-")
        #expect(m.press("f SST A") == "001-42,21,11")
        #expect(m.press("STO 0") == "002-  44 0")
        #expect(m.press("5") == "003-     5")
        #expect(m.press("STO + . 1") == "004-44,40, .1")
        #expect(m.press("g GSB") == "005- 43 32")
        #expect(m.press("f SST . 3") == "006-42,21, .3")
        #expect(m.press("GTO TAN") == "007- 22 25")
        #expect(m.press("f / 1") == "008-42,10, 1")
        #expect(m.press("g - 5") == "009-43,30, 5")
        // ← deletes the line on display.
        #expect(m.press("bsp") == "008-42,10, 1")
        #expect(m.press("g SST") == "007- 22 25")
        #expect(m.press("GTO CHS 002") == "002-  44 0")
        #expect(m.press("g R/S") == "0.0000")
    }

    @Test func memoryUse() {
        var m = Machine()
        m.press("g R/S f SST A 1 2 3 4 5 6 g R/S")
        #expect(m.hold("g RCL") == "19 45  1-0")
        m.press("g R/S 7 g R/S")
        #expect(m.hold("g RCL") == "19 44  2-6")
        m.press("g R/S f Rdn g R/S")
        #expect(m.hold("g RCL") == "19 46  0-0")
    }

    @Test func loopWithDSE() {
        var m = Machine()
        m.press("g R/S f SST A STO TAN 0 f SST 1 RCL TAN g STO + f 5 TAN GTO 1 g GSB g R/S")
        #expect(m.press("5 f A") == "15.0000")
        #expect(m.press("100 f A") == "5,050.0000")
    }

    @Test func loopWithISG() {
        var m = Machine()
        // Counts from 1 to 9 in steps of 2 and adds the counter values: 1 + 3 + 5 + 7 + 9.
        m.press("g R/S f SST B 1.00902 STO 2 0 f SST 2 RCL 2 g STO + f 6 2 GTO 2 g GSB g R/S")
        #expect(m.press("f B") == "25.0000")
    }

    @Test func flagsAndConditionals() {
        var m = Machine()
        m.press("g R/S f SST C g 6 1 9 8 g GSB f SST D g * 1 2 g GSB g R/S")
        #expect(m.press("f C") == "8.0000")
        #expect(m.press("g 4 1 f C") == "98.0000")
        #expect(m.press("g 5 1 f C") == "8.0000")
        #expect(m.press("0 f D") == "12.0000")
        #expect(m.press("5 f D") == "2.0000")
    }

    @Test func subroutinesNestSevenDeep() {
        var m = Machine()
        m.press("g R/S f SST 0 1 + GSB 0 g GSB g R/S")
        #expect(m.press("0 GSB 0") == "Error  5")
        // Seven returns were pending when the eighth GSB failed.
        #expect(m.press("bsp") == "8.0000")
    }

    @Test func indirectBranching() {
        var m = Machine()
        m.press("g R/S f SST . 2 7 7 g GSB f SST B 8 8 g GSB g R/S")
        #expect(m.press("12 STO TAN GSB TAN") == "77.0000")
        #expect(m.press("21 STO TAN GSB TAN") == "88.0000")
        #expect(m.press("3 STO TAN GSB TAN") == "Error  4")
    }

    @Test func singleStepping() {
        var m = Machine()
        m.press("g R/S f SST A 2 * g GSB g R/S 4 GTO A")
        #expect(m.hold("SST") == "001-42,21,11")
        #expect(m.hold("SST") == "002-     2")
        #expect(m.display == "2")
        #expect(m.hold("SST") == "003-    20")
        #expect(m.display == "8.0000")
    }

    @Test func userModeSwapsTheLetterKeys() {
        var m = Machine()
        m.press("g R/S f SST A 2 * g GSB g R/S f RCL")
        #expect(m.press("21 A") == "42.0000")
        #expect(m.press("16 f A") == "4.0000")
        m.press("f RCL")
        #expect(m.press("16 A") == "4.0000")
    }

    @Test func pauseShowsXAndCarriesOn() {
        var m = Machine()
        m.press("g R/S f SST A 1 f R/S 2 g GSB g R/S")
        #expect(m.press("f A") == "2.0000")
        #expect(m.press("x<>y") == "1.0000")
    }
}

@Suite struct SolveAndIntegrateTests {
    @Test func solveFindsBothRoots() {
        var m = Machine()
        // x² − 3x − 10, by Horner's method, with roots at 5 and −2.
        m.press("g R/S f SST 0 3 - * 1 0 - g GSB g R/S")
        #expect(m.press("0 ENTER 10 f / 0") == "5.0000")
        #expect(m.press("Rdn Rdn") == "0.0000")
        #expect(m.press("0 ENTER 10 CHS f / 0") == "-2.0000")
    }

    @Test func solveReportsNoRoot() {
        var m = Machine()
        // x² + 1 is never zero.
        m.press("g R/S f SST 1 g sqrt 1 + g GSB g R/S")
        #expect(m.press("1 ENTER 2 f / 1") == "Error  8")
    }

    @Test func solveInAProgramSkipsWhenNoRootIsFound() {
        var m = Machine()
        m.press("g R/S f SST 1 g sqrt 1 + g GSB f SST A 1 ENTER 2 f / 1 7 7 g GSB g R/S")
        #expect(m.press("f A") != "77.0000")
    }

    @Test func integrateBesselFunction() {
        var m = Machine()
        // J₀(1) is 1/π times the integral of cos(sin θ) from 0 to π.
        m.press("g R/S f SST 0 SIN COS g GSB g R/S g 8")
        #expect(m.press("0 ENTER g EEX f * 0") == "2.4040")
        #expect(m.press("g EEX /") == "0.7652")
    }

    @Test func solveTakesTheFirmwaresSteps() {
        var m = Machine()
        // x² − 2 from guesses 1 and 2: the real machine stops between two neighbours.
        m.press("g R/S f SST 0 g sqrt 2 - g GSB g R/S f 7 9")
        #expect(m.press("1 ENTER 2 f / 0") == "1.414213562")
        #expect(m.press("x<>y") == "1.414213563")
    }

    @Test func integrateTakesTheFirmwaresSteps() {
        var m = Machine()
        // x² from 0 to 1 in FIX 2 stops after seven samples, short of a third.
        m.press("g R/S f SST 0 g sqrt g GSB g R/S f 7 2")
        #expect(m.press("0 ENTER 1 f * 0") == "0.33")
        #expect(m.press("f 7 9") == "0.333138021")
        #expect(m.press("x<>y") == "0.005000000")
    }

    @Test func integrateLeavesTheLimitsInTheStack() {
        var m = Machine()
        // The integral of x from 0 to 4 is 8.
        m.press("g R/S f SST 2 g GSB g R/S")
        #expect(m.press("0 ENTER 4 f * 2") == "8.0000")
        #expect(m.press("Rdn Rdn") == "4.0000")
        #expect(m.press("Rdn") == "0.0000")
    }

    @Test func missingLabel() {
        var m = Machine()
        #expect(m.press("0 ENTER 1 f / 9") == "Error  4")
    }
}

/// SOLVE inside ∫, ∫ inside SOLVE, and a search or an integral that is stopped partway.
@Suite struct NestedAndStoppedTests {
    /// LBL A is the integral of x² from 0 to X, less 2; LBL B is x².
    private static let integralInSolve = "g R/S f SST A 0 x<>y f * B 2 - g GSB f SST B g sqrt g GSB g R/S"
    /// LBL A is the root of t² − X; LBL B is t² − R0.
    private static let solveInIntegral = "g R/S f SST A STO 0 0 ENTER 9 f / B g GSB g GSB f SST B g sqrt RCL 0 - g GSB g R/S"

    @Test func integralInsideSolve() {
        var m = Machine()
        m.press(Self.integralInSolve)
        // A third of t³ is 2 where t is the cube root of 6.
        #expect(m.press("1 ENTER 3 f / A") == "1.8171")
    }

    @Test func solveInsideIntegral() {
        var m = Machine()
        m.press(Self.solveInIntegral)
        // The integral of √x from 1 to 4 is 14/3.
        #expect(m.press("1 ENTER 4 f * A") == "4.6667")
    }

    @Test func solveInsideSolveIsAnError() {
        var m = Machine()
        m.press("g R/S f SST A 0 ENTER 9 f / B g GSB g GSB f SST B g sqrt 1 - g GSB g R/S")
        #expect(m.press("1 ENTER 3 f / A") == "Error  7")
    }

    @Test func integralInsideIntegralIsAnError() {
        var m = Machine()
        m.press("g R/S f SST A 0 x<>y f * B g GSB f SST B g sqrt g GSB g R/S")
        #expect(m.press("1 ENTER 3 f * A") == "Error  7")
    }

    /// Stops the run the keys start after every possible number of steps, resumes it with
    /// R/S, and expects the answer and the stack an undisturbed run leaves.
    private func stopAndResume(program: String, start: String) {
        var whole = Machine()
        whole.press(program)
        whole.press(start)
        let wanted = [whole.display, whole.press("x<>y"), whole.press("Rdn"), whole.press("Rdn")]

        var stops = 0
        for steps in 1...2000 {
            var m = Machine()
            m.press(program)
            let keys = Machine.keys(start)
            for key in keys.dropLast() { m.calculator.press(key) }
            m.calculator.press(keys[keys.count - 1])
            for _ in 0..<steps where m.calculator.running { m.calculator.step() }
            // The run has ended: every stopping point has been tried.
            guard m.calculator.running else { break }
            m.calculator.press(.rs)
            #expect(!m.calculator.running, "R/S did not stop the run after \(steps) steps")
            stops += 1
            let got = [m.press("R/S"), m.press("x<>y"), m.press("Rdn"), m.press("Rdn")]
            #expect(got == wanted, "stopped after \(steps) steps")
            if got != wanted { break }
        }
        #expect(stops > 10)
    }

    @Test func solveStoppedAnywhereResumes() {
        stopAndResume(program: "g R/S f SST A g sqrt 2 - g GSB g R/S", start: "1 ENTER 3 f / A")
    }

    @Test func integralStoppedAnywhereResumes() {
        stopAndResume(program: "g R/S f SST A 1/x g GSB g R/S", start: "1 ENTER 4 f * A")
    }

    @Test func integralInsideSolveStoppedAnywhereResumes() {
        stopAndResume(program: Self.integralInSolve, start: "f 7 2 1 ENTER 3 f / A")
    }

    @Test func solveInsideIntegralStoppedAnywhereResumes() {
        stopAndResume(program: Self.solveInIntegral, start: "f 7 2 1 ENTER 4 f * A")
    }

    @Test func aLoopOfNumbersStoppedAnywhereResumes() {
        // The stops fall among digit, EEX and CHS lines, and after ENTER and CLx.
        stopAndResume(
            program: "g R/S f SST A 14 STO 0 f SST B 12 ENTER 3.4 EEX 2 + g bsp 56 CHS ENTER f 5 0 GTO B g GSB g R/S",
            start: "GSB A")
    }

    @Test func subroutinesStoppedAnywhereResume() {
        stopAndResume(
            program: "g R/S f SST A 10 STO 0 0 f SST B GSB C f 5 0 GTO B g GSB f SST C 1 GSB D + g GSB f SST D 23 ENTER + g GSB g R/S",
            start: "GSB A")
    }

    @Test func aKeyPressedInTheMiddleOfANumberLetsItFinish() {
        var m = Machine()
        // LBL A, 1, 2, ENTER, 3, RTN.
        m.press("g R/S f SST A 1 2 ENTER 3 g GSB g R/S")
        m.calculator.press(.gsb)
        m.calculator.press(.sqrt)
        while !m.calculator.entering { m.calculator.step() }
        // The program has keyed in the 1. The 2 and the ENTER that ends the number run
        // before it stops, so it stops on line 005.
        m.calculator.press(.rs)
        #expect(!m.calculator.running)
        #expect(m.display == "12.0000")
        #expect(m.calculator.pc == 5)
        #expect(m.press("R/S") == "3.0000")
        #expect(m.press("x<>y") == "12.0000")
    }

    @Test func singleStepHandsOneSampleBackAndStops() {
        var m = Machine()
        // x² − 2 with an R/S in it, so that SOLVE stops on its first sample.
        m.press("g R/S f SST A g sqrt R/S 2 - g GSB g R/S")
        #expect(m.press("1 ENTER 3 f / A") == "1.0000")
        #expect(m.press("SST SST") == "-1.0000")
        // The RTN gives SOLVE its sample. The next one, at 3, waits at the label.
        #expect(m.press("SST") == "3.0000")
        #expect(!m.calculator.running)
        #expect(m.calculator.pc == 1)
        #expect(m.press("SST SST") == "9.0000")
    }

    @Test func singleStepOntoSolveStartsAfterTheLabel() {
        var m = Machine()
        m.press("g R/S f SST A 1 ENTER 3 f / B 7 * g GSB f SST B g sqrt 2 - g GSB g R/S")
        // SOLVE is on line 005 and LBL B on line 009.
        #expect(m.press("GTO A SST SST SST SST SST") == "1.0000")
        #expect(!m.calculator.running)
        #expect(m.calculator.pc == 10)
        #expect(m.press("SST SST SST") == "-1.0000")
        // Later samples start on the label itself.
        #expect(m.press("SST") == "3.0000")
        #expect(m.calculator.pc == 9)
    }

    @Test func steppedDigitLinesMakeOneNumber() {
        var m = Machine()
        m.press("g R/S 1 2 ENTER 3 4 g R/S GTO CHS 000")
        #expect(m.press("SST SST") == "12")
        #expect(m.press("SST SST SST") == "34")
        // A number keyed in by hand is carried on by a stepped digit line too.
        #expect(m.press("GTO CHS 004 7 SST SST") == "734")
    }

    @Test func steppingPastTheLastLineGoesToLineZero() {
        var m = Machine()
        m.press("g R/S 1 2 ENTER 3 4 g R/S GTO CHS 000")
        m.press("SST SST SST SST SST")
        #expect(m.calculator.pc == 0)
        // The next step starts a new number on line 001.
        #expect(m.press("SST") == "1")
        #expect(m.press("x<>y") == "34.0000")
    }

    @Test func runningFromTheLastSteppedLineStartsAtTheTop() {
        var m = Machine()
        // Leaving Program mode, the calculator is on the last line, 005.
        m.press("g R/S 1 2 ENTER 3 4 g R/S")
        #expect(m.press("SST R/S") == "34.0000")
        #expect(m.press("Rdn Rdn") == "4.0000")
    }

    @Test func steppingOffTheEndOfASubroutineReturns() {
        var m = Machine()
        m.press("g R/S f SST A GSB B 5 g GSB f SST B 7 8 g R/S")
        #expect(m.press("GTO A SST SST SST SST SST") == "78")
        // The end of memory is the subroutine's RTN: the number ends and line 003 is next.
        #expect(m.press("SST") == "5")
        #expect(m.calculator.returnStack.isEmpty)
        #expect(m.press("x<>y") == "78.0000")
    }

    @Test func runStopAtLineZeroTakesAPendingReturn() {
        var m = Machine()
        m.press("g R/S f SST A GSB B 5 g GSB f SST B R/S 7 g GSB g R/S")
        m.press("f A")
        // Stopped on line 007 inside B. BST in Program mode walks back to line 000,
        // which keeps the return to line 003.
        m.press("g R/S g SST g SST g SST g SST g SST g SST g SST g R/S")
        #expect(m.calculator.pc == 0)
        #expect(m.press("R/S") == "5.0000")
        #expect(m.calculator.returnStack.isEmpty)
    }

    @Test func programModeGTODropsPendingReturns() {
        var m = Machine()
        m.press("g R/S f SST A GSB B 5 g GSB f SST B R/S 7 g GSB g R/S")
        m.press("f A g R/S GTO CHS 000 g R/S")
        #expect(m.calculator.returnStack.isEmpty)
    }

    @Test func aRunThatStopsPastTheLastLineIsAtLineZero() {
        var m = Machine()
        m.press("g R/S 7 g R/S")
        #expect(m.press("R/S") == "7.0000")
        #expect(m.calculator.pc == 0)
    }

    @Test func theEndOfMemoryEnablesStackLift() {
        var m = Machine()
        m.press("g R/S ENTER g R/S")
        // ENTER leaves lift disabled, and the end of memory, like RTN, enables it again.
        #expect(m.press("5 R/S 7 Rdn Rdn") == "5.0000")
    }

    @Test func clearProgramInRunModeEnablesStackLift() {
        var m = Machine()
        #expect(m.press("5 ENTER f Rdn 7 Rdn Rdn") == "5.0000")
    }

    @Test func keyboardGTODropsPendingReturns() {
        var m = Machine()
        m.press("g R/S f SST A GSB B 5 g GSB f SST B R/S 7 g GSB f SST C 9 g GSB g R/S")
        m.press("f A")
        // Stopped inside B with a return to A pending, which GTO throws away.
        #expect(m.press("GTO C R/S") == "9.0000")
        #expect(m.calculator.returnStack.isEmpty)
    }

    @Test func keyboardGTOAbandonsSolve() {
        var m = Machine()
        m.press("g R/S f SST A g sqrt R/S 2 - g GSB g R/S")
        #expect(m.press("1 ENTER 3 f / A") == "1.0000")
        // The function now runs as an ordinary program, and its RTN ends it.
        #expect(m.press("GTO A R/S R/S") == "-1.0000")
        #expect(m.calculator.solve == nil)
        #expect(m.press("1 ENTER 3 f / A") == "1.0000")
    }

    @Test func keyboardGTOLineAbandonsTheIntegral() {
        var m = Machine()
        m.press("g R/S f SST A 1/x R/S g GSB g R/S")
        m.press("1 ENTER 4 f * A")
        m.press("GTO CHS 0 0 1")
        #expect(m.calculator.integrate == nil)
        #expect(m.calculator.returnStack.isEmpty)
    }
}

@Suite struct ComplexTests {
    @Test func enteringAndAdding() {
        var m = Machine()
        #expect(m.press("2 ENTER 3 f TAN") == "2.0000")
        #expect(m.calculator.lcd.complex)
        #expect(m.imaginary() == "3.0000")
        #expect(m.press("4 ENTER 5 f TAN +") == "6.0000")
        #expect(m.imaginary() == "8.0000")
        #expect(m.press("1/x") == "0.0600")
        #expect(m.imaginary() == "-0.0800")
        #expect(m.press("f -") == "-0.0800")
        #expect(m.imaginary() == "0.0600")
    }

    @Test func squareRootOfMinusOne() {
        var m = Machine()
        #expect(m.press("1 CHS sqrt") == "Error  0")
        m.press("bsp g 4 8")
        #expect(m.press("sqrt") == "0.0000")
        #expect(m.imaginary() == "1.0000")
        m.press("g 5 8")
        #expect(!m.calculator.lcd.complex)
    }

    @Test func multiplicationAndPowers() {
        var m = Machine()
        // (1 + 2i)(3 + 4i) = −5 + 10i.
        #expect(m.press("1 ENTER 2 f TAN 3 ENTER 4 f TAN *") == "-5.0000")
        #expect(m.imaginary() == "10.0000")
        // e^(iπ) = −1.
        m.press("g 8 0 ENTER g EEX f TAN ex")
        #expect(m.display == "-1.0000")
        // |3 + 4i| = 5.
        #expect(m.press("3 ENTER 4 f TAN g CHS") == "5.0000")
        #expect(m.imaginary() == "0.0000")
    }

    @Test func inverseSineOutsideTheUnitInterval() {
        var m = Machine()
        m.press("g 8 g 4 8")
        #expect(m.press("2.404 g SIN") == "1.5708")
        #expect(m.imaginary() == "-1.5239")
    }

    @Test func polarConversionUsesTheComplexNumber() {
        var m = Machine()
        #expect(m.press("3 ENTER 4 f TAN g 1") == "5.0000")
        #expect(m.imaginary() == "53.1301")
        #expect(m.press("f 1") == "3.0000")
        #expect(m.imaginary() == "4.0000")
    }
}

@Suite struct MatrixTests {
    /// The manual's 2 × 2 system: 3.8x + 7.2y = 16.5 and 1.3x − 0.9y = −22.1.
    private func system() -> Machine {
        var m = Machine()
        m.press("f CHS 0 2 ENTER f SIN A 2 ENTER 1 f SIN B f CHS 1 f RCL")
        m.press("3.8 STO A 7.2 STO A 1.3 STO A .9 CHS STO A 16.5 STO B 22.1 CHS STO B f RCL")
        return m
    }

    @Test func dimensionsAndDescriptors() {
        var m = system()
        #expect(m.press("RCL CHS A") == "A     2  2")
        #expect(m.press("RCL CHS B") == "b     2  1")
        #expect(m.press("RCL SIN B") == "1.0000")
        #expect(m.press("x<>y") == "2.0000")
        #expect(m.hold("g RCL") == "19 40  0-0")
    }

    @Test func storingShowsTheElement() {
        var m = Machine()
        m.press("2 ENTER 3 f SIN C f CHS 1 f RCL")
        #expect(m.hold("5 STO C") == "C  1,1")
        #expect(m.hold("6 STO C") == "C  1,2")
        #expect(m.hold("RCL C") == "C  1,3")
        #expect(m.display == "0.0000")
        #expect(m.press("RCL 0") == "2.0000")
        #expect(m.press("RCL 1") == "1.0000")
    }

    @Test func solvingALinearSystem() {
        var m = system()
        #expect(m.press("f EEX C RCL CHS B RCL CHS A /") == "C     2  1")
        m.press("f CHS 1 f RCL")
        #expect(m.press("RCL C") == "-11.2887")
        #expect(m.press("RCL C") == "8.2496")
        // The divisor is left as its LU decomposition.
        #expect(m.press("f RCL RCL CHS A") == "A--   2  2")
    }

    @Test func determinantAndInverse() {
        var m = system()
        #expect(m.press("f EEX D RCL CHS A f CHS 9") == "-12.7800")
        #expect(m.press("RCL CHS A f EEX E 1/x") == "E     2  2")
        #expect(m.press("1 ENTER 1 RCL g E") == "0.0704")
        #expect(m.press("2 ENTER 2 RCL g E") == "-0.2973")
    }

    @Test func normsAndTranspose() {
        var m = system()
        #expect(m.press("RCL CHS B f CHS 8") == "27.5801")
        #expect(m.press("RCL CHS A f CHS 7") == "11.0000")
        #expect(m.press("RCL CHS B f CHS 4") == "b     1  2")
        #expect(m.press("1 ENTER 2 RCL g B") == "-22.1000")
    }

    @Test func scalarAndMatrixArithmetic() {
        var m = system()
        #expect(m.press("f EEX C RCL CHS B 2 *") == "C     2  1")
        #expect(m.press("2 ENTER 1 RCL g C") == "-44.2000")
        #expect(m.press("f EEX D RCL CHS A RCL CHS B *") == "d     2  1")
        // 3.8 × 16.5 + 7.2 × −22.1.
        #expect(m.press("1 ENTER 1 RCL g D") == "-96.4200")
        #expect(m.press("RCL CHS B RCL CHS A *") == "Error 11")
    }

    @Test func storingByTheStack() {
        var m = system()
        #expect(m.press("9 ENTER 2 ENTER 1 STO g A") == "9.0000")
        #expect(m.press("2 ENTER 1 RCL g A") == "9.0000")
        #expect(m.press("3 ENTER 1 RCL g A") == "Error  3")
    }

    @Test func copyingAndFilling() {
        var m = system()
        m.press("RCL CHS A STO CHS D")
        #expect(m.press("RCL CHS D") == "d     2  2")
        #expect(m.press("1 ENTER 2 RCL g D") == "7.2000")
        m.press("5 STO CHS D")
        #expect(m.press("2 ENTER 2 RCL g D") == "5.0000")
    }

    @Test func transposeProduct() {
        var m = system()
        // AᵀA for the system's A.
        #expect(m.press("f EEX C RCL CHS A ENTER f CHS 5") == "C     2  2")
        #expect(m.press("1 ENTER 1 RCL g C") == "16.1300")
        #expect(m.press("1 ENTER 2 RCL g C") == "26.1900")
    }

    @Test func complexMatrixTransformations() {
        var m = Machine()
        // One complex number, 1 + 2i, as a 1 × 2 matrix.
        m.press("1 ENTER 2 f SIN A f CHS 1 f RCL 1 STO A 2 STO A f RCL")
        #expect(m.press("RCL CHS A f +") == "A     2  1")
        #expect(m.press("2 ENTER 1 RCL g A") == "2.0000")
        #expect(m.press("RCL CHS A f CHS 2") == "A     2  2")
        #expect(m.press("1 ENTER 2 RCL g A") == "-2.0000")
        #expect(m.press("RCL CHS A f CHS 3") == "A     2  1")
        #expect(m.press("RCL CHS A g +") == "A     1  2")
    }

    @Test func runningOutOfMemory() {
        var m = Machine()
        #expect(m.press("8 ENTER 8 f SIN A") == "Error 10")
        m.press("bsp")
        #expect(m.press("6 ENTER 7 f SIN A") == "7.0000")
        #expect(m.hold("g RCL") == "19  4  0-0")
    }
}

/// Behaviour taken from the HP-15C's own firmware, by way of sn15c-firmware.
@Suite struct FirmwareBehaviourTests {
    @Test func randomNumbers() {
        var m = Machine()
        #expect(m.press("f ENTER") == "0.1018")
        #expect(m.hold("f bsp") == "1017980433")
        #expect(m.press("f ENTER") == "0.7365")
        #expect(m.hold("f bsp") == "7365289446")
        // The seed is the number's digits taken as a fraction.
        #expect(m.press("12.5 STO ENTER RCL ENTER") == "0.1250")
    }

    @Test func singularMatrix() {
        var m = Machine()
        m.press("f CHS 0 3 ENTER f SIN A f CHS 1 f RCL")
        m.press("1 STO A 2 STO A 3 STO A 4 STO A 5 STO A 6 STO A 7 STO A 8 STO A 9 STO A f RCL")
        // The result matrix's old descriptor shows while the key is held.
        #expect(m.hold("f EEX C RCL CHS A f CHS 9") == "C     0  0")
        #expect(m.display == "-2.7420  -09")
        #expect(m.hold("f bsp") == "2741999999")
        #expect(m.press("RCL CHS C") == "C--   3  3")
    }

    @Test func statisticsUseThirteenDigits() {
        var m = Machine()
        // One point gives a regression line only because of rounding in the sums.
        m.press("f GSB 2 ENTER 745.5256 S+")
        #expect(m.press("f S+") == "2.0000")
    }

    @Test func recallArithmeticLeavesLastX() {
        var m = Machine()
        m.press("5 STO 1 2 ENTER 3 + RCL + 1")
        #expect(m.press("g ENTER") == "3.0000")
    }

    @Test func prefixKeys() {
        var m = Machine()
        // STO f 5 is f 5, the exchange with a register, and not STO 5.
        m.press("7 STO 2 9")
        #expect(m.press("STO f 4 2") == "7.0000")
        #expect(m.press("RCL 2") == "9.0000")
    }

    @Test func functionsGiveTheFirmwaresLastDigits() {
        var m = Machine()
        // The real machine works to thirteen digits, and is now and then one out in the tenth.
        #expect(m.press("f 7 9 g 8 .71 g COS") == "0.781298118")
        m.press("f bsp")
        #expect(m.calculator.x == .number(DecimalFloat(mantissa: 7_812_981_175, exponent: -1)))
        #expect(m.press("g 7 78.570766 TAN") == "4.946420426")
        // A third of an hour is twenty minutes, not nineteen minutes and sixty seconds.
        #expect(m.press("f 7 4 3 1/x f 2") == "0.2000")
    }

    @Test func aNumberKeyedInTooSmallIsZero() {
        var m = Machine()
        #expect(m.press(".017 EEX 99 CHS") == "0.0000")
        #expect(m.press("5 ENTER") == "5.0000")
    }

    @Test func largeAnglesUseTheCalculatorsPi() {
        var m = Machine()
        #expect(m.press("g 8 3.141592654 SIN") == "-4.1000  -10")
    }
}

/// ON `×`, the self-test, which ends with everything on the glass lit.
struct SelfTestTests {
    /// Off, then ON held while `×` goes down, then both let go.
    private func selfTested(_ calc: inout Calculator) {
        calc.press(.on)
        calc.keyDown(.on)
        calc.keyDown(.multiply)
        calc.keyUp()
    }

    @Test func onWithMultiplyLightsEverything() {
        var calc = Calculator()
        selfTested(&calc)
        #expect(calc.lcd.text == "-8,8,8,8,8,8,8,8,8,8,")
        #expect(calc.lcd == .everythingLit)
        #expect(calc.lcd.begin && calc.lcd.dmy && calc.lcd.user && calc.lcd.prgm)
    }

    @Test func theNextKeyOnlyClearsIt() {
        var calc = Calculator()
        calc.press(.d7)
        calc.press(.enter)
        let before = calc.lcd
        selfTested(&calc)
        calc.press(.d5)
        #expect(calc.lcd == before)
        calc.press(.d5)
        #expect(calc.lcd != before)
    }

    @Test func onSwitchesOffFromIt() {
        var calc = Calculator()
        selfTested(&calc)
        calc.press(.on)
        #expect(!calc.isOn)
        calc.press(.on)
        #expect(calc.lcd != .everythingLit)
    }

    @Test func multiplyWithoutOnHeldIsOrdinary() {
        var calc = Calculator()
        calc.press(.on)
        calc.press(.on)
        calc.press(.multiply)
        #expect(calc.lcd != .everythingLit)
    }
}
