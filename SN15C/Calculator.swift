// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import Foundation

/// The 39 physical keys, named by their primary legend.
enum Key: String, CaseIterable, Codable, Hashable {
    case sqrt, ex, tenx, yx, inv, chs, d7, d8, d9, divide
    case sst, gto, sin, cos, tan, eex, d4, d5, d6, multiply
    case rs, gsb, rollDown, swap, bsp, enter, d1, d2, d3, subtract
    case on, shiftF, shiftG, sto, rcl, d0, dot, sigmaPlus, add

    /// Keycode shown in Program mode: the digit for digit keys, otherwise row then column.
    var keycode: String {
        if let digit { return String(digit) }
        switch self {
        case .sqrt: return "11"
        case .ex: return "12"
        case .tenx: return "13"
        case .yx: return "14"
        case .inv: return "15"
        case .chs: return "16"
        case .divide: return "10"
        case .sst: return "21"
        case .gto: return "22"
        case .sin: return "23"
        case .cos: return "24"
        case .tan: return "25"
        case .eex: return "26"
        case .multiply: return "20"
        case .rs: return "31"
        case .gsb: return "32"
        case .rollDown: return "33"
        case .swap: return "34"
        case .bsp: return "35"
        case .enter: return "36"
        case .subtract: return "30"
        case .on: return "41"
        case .shiftF: return "42"
        case .shiftG: return "43"
        case .sto: return "44"
        case .rcl: return "45"
        case .dot: return "48"
        case .sigmaPlus: return "49"
        default: return "40"
        }
    }

    /// Value of the key when used as a digit.
    var digit: Int? {
        switch self {
        case .d0: 0
        case .d1: 1
        case .d2: 2
        case .d3: 3
        case .d4: 4
        case .d5: 5
        case .d6: 6
        case .d7: 7
        case .d8: 8
        case .d9: 9
        default: nil
        }
    }

    /// 0–4 for the five keys whose gold legends are the letters A to E.
    var letter: Int? {
        switch self {
        case .sqrt: 0
        case .ex: 1
        case .tenx: 2
        case .yx: 3
        case .inv: 4
        default: nil
        }
    }
}

/// What the LCD shows: a sign position plus ten digit positions, and annunciators.
struct LCD: Equatable {
    struct Cell: Equatable {
        var char: Character = " "
        var dot = false
        var comma = false
    }

    static let cellCount = 11

    var cells = [Cell](repeating: Cell(), count: LCD.cellCount)
    var user = false
    var f = false
    var g = false
    var rad = false
    var grad = false
    var complex = false
    var prgm = false
    /// On the glass, which all the Voyager calculators share, and lit only by the self-test.
    var begin = false
    var dmy = false

    /// What the self-test ends on: every segment, comma and annunciator.
    static var everythingLit: LCD {
        var display = LCD()
        display.cells[0].char = "-"
        for index in 1..<cellCount {
            display.cells[index] = Cell(char: "8", dot: false, comma: true)
        }
        display.user = true
        display.f = true
        display.g = true
        display.begin = true
        display.grad = true
        display.dmy = true
        display.complex = true
        display.prgm = true
        return display
    }

    /// Plain-text rendering with surrounding blanks trimmed, such as `"-1.2346"` or `"A      2  3"`.
    var text: String {
        var s = ""
        for cell in cells {
            if cell.dot && cell.char == " " {
                s += " ."
            } else {
                s.append(cell.char)
                if cell.dot { s += "." }
                if cell.comma { s += "," }
            }
        }
        return s.trimmingCharacters(in: .whitespaces)
    }
}

/// What a stack or storage register holds: a number, or the descriptor of one of the five matrices.
enum Value: Codable, Equatable {
    case number(DecimalFloat)
    case matrix(Int)

    static let zero = Value.number(.zero)
}

/// HP-15C calculator engine.
struct Calculator: Codable, Equatable {
    enum TrigMode: String, Codable { case degrees, radians, grads }

    enum Transient: Codable, Equatable {
        case text(String)
        /// A program line shown in Run mode while SST or BST is held.
        case line(Int)
        /// The imaginary part of X, shown while (i) is held.
        case imaginary
        /// A matrix element's name, row and column, shown while its letter key is held.
        case element(Int, Int, Int)
        /// The result matrix's descriptor as it stood before a matrix operation, shown
        /// while the key is held: its number, rows, columns, and whether it was in LU form.
        case descriptor(Int, Int, Int, Bool)
    }

    /// What a key held in Run mode will do when it is released.
    enum HeldAction: String, Codable {
        /// SST: execute the line on display.
        case step
        /// R/S, GSB or a label key: start the program.
        case run
    }

    /// One program line.
    struct Instruction: Codable, Equatable {
        var op: Op
        /// Keyed in User mode, for the matrix-element instructions that step R0 and R1.
        var user = false
    }

    struct CalcError: Error {
        let code: Int
    }

    /// Flag 8 is Complex mode and flag 9 is overflow.
    static let complexFlag = 8
    static let overflowFlag = 9

    var x = Value.zero
    var y = Value.zero
    var z = Value.zero
    var t = Value.zero
    var lastX = Value.zero
    /// The imaginary stack. It exists only in Complex mode.
    var xi = DecimalFloat.zero
    var yi = DecimalFloat.zero
    var zi = DecimalFloat.zero
    var ti = DecimalFloat.zero
    var lastXi = DecimalFloat.zero

    /// R0 to R65. R.0 to R.9 are 10 to 19. Only those up to `dataRegisters` exist.
    var registers = [Value](repeating: .zero, count: 66)
    var indexRegister = Value.zero
    /// The number of the highest data storage register.
    var dataRegisters = 19
    var matrices = [Matrix](repeating: Matrix(), count: 5)
    var resultMatrix = 0

    var flags = [Bool](repeating: false, count: 10)
    var trigMode = TrigMode.degrees
    var format = DecimalFloat.Format.fix
    var places = 4
    var userMode = false
    var randomSeed: UInt64 = 0

    /// Program memory. Line 000 is the top of memory; line n holds `program[n - 1]`.
    var program: [Instruction] = []
    /// The current line: shown in Program mode, and the next to execute in Run mode.
    var pc = 0
    /// Lines to return to. The negative entries mark where SOLVE and ∫ called their function.
    var returnStack: [Int] = []
    var programMode = false
    var running = false
    /// Set by PSE so the app can hold the display for a moment before continuing.
    var pausing = false
    var solve: SolveState?
    var integrate: IntegrateState?

    /// Keys pressed so far towards the instruction being keyed in.
    var entryKeys: [Key] = []
    /// Set when f is pressed after another prefix key.
    var fAfterPrefix: Bool?
    /// The keys a prefix takes by their gold legends: A to E, MATRIX, DIM, (i), I, RESULT and RAN#.
    static let goldOperands: Set<Key> = [.sqrt, .ex, .tenx, .yx, .inv, .chs, .sin, .cos, .tan, .eex, .enter]
    var entering = false
    var entry = NumberEntry()
    var liftEnabled = true
    /// Set by ← and CLx: the next number keyed in leaves the imaginary part of X alone.
    var keepsImaginary = false

    var error: Int?
    /// Continuous Memory has just been reset.
    var powerError = false
    /// What the display shows only while a key is down.
    var transient: Transient?
    var heldAction: HeldAction?
    var isOn = true
    /// Set by ON `.`: the decimal point shows as a comma and the digit separators as points.
    var marksSwapped = false
    /// Set while the ON press that switched the calculator on is still down: true until
    /// another key has been pressed with it, false after.
    var wakingWithOn: Bool?
    /// Set by ON `×`, the self-test: every segment and annunciator shows until a key is
    /// pressed. Optional so that states saved before it existed still load.
    var selfTest: Bool?
    /// Whether the display blinks while a key is held, where that is not what flag 9 says:
    /// a matrix answer is worked out once the key's own display has shown, so an overflow
    /// in it starts the blinking only when the key is let go.
    var heldBlink: Bool?

    var complexMode: Bool { flags[Self.complexFlag] }

    // MARK: - Key handling

    /// A key pressed and released at once. Displays that exist only while a key is held
    /// are gone afterwards; use `keyDown` and `keyUp` to see them.
    @discardableResult
    mutating func press(_ key: Key) -> Bool {
        let handled = keyDown(key)
        keyUp()
        return handled
    }

    /// The key is released: held displays go away, and SST, R/S and GSB now act.
    mutating func keyUp() {
        wakingWithOn = nil
        transient = nil
        heldBlink = nil
        switch heldAction {
        case .step:
            // Passing line 000 is the whole of the step.
            if !leaveEndOfMemory() {
                let line = pc == 0 ? 1 : pc
                var beginsSearch = false
                if line <= program.count {
                    switch program[line - 1].op {
                    case .solve, .integrate: beginsSearch = true
                    default: break
                    }
                }
                step()
                // Stepped onto SOLVE or ∫, the first sample starts on the line after the label.
                if beginsSearch, error == nil, running, pc >= 1, pc <= program.count, case .label = program[pc - 1].op {
                    pc += 1
                }
            }
            // SST takes one line and stops, even where the line is SOLVE or ∫, or the RTN
            // that hands a sample back to one of them: the next sample waits at its label.
            // A PSE that was stepped is over with it.
            running = false
            pausing = false
            // Past the last line is the end of memory, which shows as line 000.
            if pc > program.count { pc = 0 }
        case .run:
            // Returns that ran out at line 000 leave the program stopped there.
            let returned = leaveEndOfMemory()
            running = !(returned && pc == 0)
        case nil: break
        }
        heldAction = nil
    }

    /// SST or R/S at the end of memory, which is where line 000 is: the end is a return, so
    /// digit entry ends and a pending return is taken before anything runs. With none
    /// pending, line 001 is next.
    ///
    /// A GSB on the last line leaves a return to the end of memory itself. Taking that one
    /// arrives at the end of memory again, which is a return again at once, and so on until
    /// a return to a line is taken or none is left. That is all the key does: SST stops on
    /// the line returned to without carrying it out, and with no return left both SST and
    /// R/S stop at line 000. Returns true when that has happened.
    @discardableResult
    private mutating func leaveEndOfMemory() -> Bool {
        guard pc == 0 || pc > program.count else { return false }
        endEntry()
        guard let pending = returnStack.last else {
            pc = 0
            return false
        }
        guard pending >= 0 else {
            // A return to SOLVE or ∫, which the step itself makes.
            pc = program.count + 1
            return false
        }
        returnStack.removeLast()
        guard pending > program.count else {
            pc = pending
            return false
        }
        // A return, like RTN, enables stack lift.
        enableLift()
        while let next = returnStack.last, next > program.count { returnStack.removeLast() }
        guard let next = returnStack.last else {
            pc = 0
            return true
        }
        guard next >= 0 else {
            pc = program.count + 1
            return false
        }
        returnStack.removeLast()
        pc = next
        return true
    }

    /// The key goes down. Returns false if the key did nothing.
    @discardableResult
    mutating func keyDown(_ key: Key) -> Bool {
        transient = nil
        heldBlink = nil
        heldAction = nil
        pausing = false
        if key == .on {
            isOn.toggle()
            entryKeys = []
            fAfterPrefix = nil
            error = nil
            powerError = false
            entering = false
            programMode = false
            flags[Self.overflowFlag] = false
            wakingWithOn = isOn
            selfTest = nil
            return true
        }
        guard isOn else { return true }
        if wakingWithOn != nil {
            if wakingWithOn == true {
                // ON `.` swaps the point and the comma, ON `×` shows the self-test's
                // display, and ON `−` resets Continuous Memory.
                if key == .dot { marksSwapped.toggle() }
                if key == .multiply { selfTest = true }
                if key == .subtract {
                    self = Calculator()
                    powerError = true
                }
            }
            wakingWithOn = false
            return true
        }
        if selfTest == true {
            // The key that ends the self-test's display does nothing else.
            selfTest = nil
            return true
        }
        if powerError {
            powerError = false
            return true
        }
        if error != nil {
            error = nil
            entryKeys = []
            fAfterPrefix = nil
            return true
        }
        if running {
            // Any key halts a running program. The original does not look at the keyboard
            // while a program is keying a number in: the number is finished, by the line
            // after it, before the program stops.
            var lines = 0
            while running, entering, error == nil, lines < 100 {
                step()
                lines += 1
            }
            running = false
            if pc > program.count { pc = 0 }
            return true
        }
        let wasBlinking = flags[Self.overflowFlag]
        let handled = handle(key)
        if !wasBlinking, flags[Self.overflowFlag] {
            switch transient {
            case .element, .descriptor: heldBlink = false
            default: break
            }
        }
        return handled
    }

    /// Adds a key to the sequence being keyed in, and acts once it makes a whole instruction.
    private mutating func handle(_ key: Key) -> Bool {
        if key == .shiftF {
            // After another prefix, f is kept to one side until the next key shows what it is for.
            if entryKeys.isEmpty || entryKeys.last == .shiftF || entryKeys.last == .shiftG || fAfterPrefix == true {
                // A second f, or f after g, drops whatever came before.
                entryKeys = [.shiftF]
                fAfterPrefix = nil
            } else {
                fAfterPrefix = true
            }
            return true
        }
        if key == .shiftG {
            // STO g and RCL g address a matrix element by the stack. Anywhere else g starts afresh.
            if (entryKeys == [.sto] || entryKeys == [.rcl]) && fAfterPrefix != true {
                entryKeys.append(.shiftG)
            } else {
                entryKeys = [.shiftG]
            }
            fAfterPrefix = nil
            return true
        }
        if fAfterPrefix == true {
            // The f is unnecessary before a key the prefix takes by its gold legend, as in
            // STO f A. Before any other key it starts afresh, as in STO f 5, which is f 5.
            fAfterPrefix = nil
            // GTO CHS takes CHS by its own name. HYP takes COS and TAN by their gold legends
            // like any other prefix, so the f is unnecessary there too, but not SIN.
            // The f also takes the place of the g of HYP⁻¹, which makes it HYP.
            let hyperbolic = entryKeys.count == 2 && entryKeys.last == .gto
            let plain = (entryKeys == [.gto] && key == .chs) || (hyperbolic && key != .cos && key != .tan)
            if hyperbolic, !plain { entryKeys = [.shiftF, .gto] }
            var kept = Self.goldOperands.contains(key) && !plain
            if kept, case .invalid = Op.classify(entryKeys + [key], user: userMode) { kept = false }
            if !kept { entryKeys = [.shiftF] }
        }
        entryKeys.append(key)
        switch Op.classify(entryKeys, user: userMode) {
        case .incomplete:
            return true
        case .invalid:
            // A key that doesn't belong to the sequence ends it and acts on its own, or
            // with the shift key that came just before it.
            let hadPrefix = entryKeys.count > 1
            let shift = entryKeys.dropLast().last.flatMap { $0 == .shiftF || $0 == .shiftG ? $0 : nil }
            let hadMoreThanShift = entryKeys.count > 2
            entryKeys = []
            if key == .bsp, hadPrefix, !programMode {
                // ← after a prefix that does not take it clears X, even when a number is
                // still being keyed in, and leaves a blinking display blinking.
                clearX()
                return true
            }
            if let shift, hadMoreThanShift {
                entryKeys = [shift]
                return handle(key)
            }
            return hadPrefix ? handle(key) : false
        case .op(let op):
            entryKeys = []
            if programMode { return programEntry(op) }
            keyboard(op)
            return true
        }
    }

    /// Executes an instruction keyed in Run mode.
    mutating func keyboard(_ op: Op) {
        do {
            switch op {
            case .backspace:
                backspace()
            case .gotoLine(let line):
                endEntry()
                guard line <= program.count else { throw CalcError(code: 4) }
                // GTO from the keyboard drops pending returns, and a SOLVE or ∫ under way.
                resetProgramPosition()
                pc = line
            case .gto:
                try perform(op, inProgram: false, user: userMode)
                let line = pc
                resetProgramPosition()
                pc = line
            case .sst:
                // A stepped digit line carries on a number being keyed in.
                transient = .line(nextLine)
                heldAction = .step
            case .bst:
                endEntry()
                pc = pc == 0 ? program.count : pc - 1
                transient = .line(pc)
            case .programMode:
                endEntry()
                programMode = true
            case .clearProgram:
                // In Run mode this only goes to line 000, and enables stack lift.
                endEntry()
                enableLift()
                resetProgramPosition()
            case .clearPrefix:
                endEntry()
                if case .number(let value) = x {
                    transient = .text(DecimalFloat.padded(value.mantissa, to: 10))
                }
            case .memory:
                endEntry()
                transient = .text(memoryText)
            case .user:
                endEntry()
                userMode.toggle()
            case .imaginary:
                endEntry()
                guard complexMode else { throw CalcError(code: 3) }
                transient = .imaginary
            case .fn(.runStop):
                endEntry()
                transient = .line(nextLine)
                heldAction = .run
            case .gsb(let label):
                endEntry()
                let line = try target(of: label)
                resetProgramPosition()
                pc = line
                transient = .line(line)
                heldAction = .run
                enableLift()
            case .solve(let label), .integrate(let label):
                endEntry()
                // One that can't start, for want of its label or of memory, leaves the
                // program where it was.
                let before = (pc, returnStack, solve, integrate)
                do {
                    // The label is looked for from the line the program is at, as GSB looks
                    // for it, and the program ends at line 000 whatever the outcome.
                    let line = try findLabel(label)
                    resetProgramPosition()
                    pc = line
                    try perform(op, inProgram: false, user: userMode)
                    solve?.resume = 0
                    integrate?.resume = 0
                    if !running { pc = 0 }
                } catch {
                    (pc, returnStack, solve, integrate) = before
                    throw error
                }
                // The line of the label shows for as long as the key is held.
                transient = .line(try target(of: label))
            default:
                try perform(op, inProgram: false, user: userMode)
            }
        } catch let failure as CalcError {
            error = failure.code
            entering = false
        } catch {}
        settleX()
    }

    /// Brings a number that has arrived in X into range. L.R. leaves its slope in Y as it
    /// comes, even past either end of the range, and it is worked with as it is while it
    /// stays up the stack. In X, past the largest number it becomes the largest and sets
    /// flag 9, and past the smallest it becomes zero.
    mutating func settleX() {
        guard case .number(let value) = x, !value.isZero else { return }
        if value.exponent > 99 {
            x = .number(DecimalFloat(negative: value.negative, mantissa: 9_999_999_999, exponent: 99))
            flags[Self.overflowFlag] = true
        } else if value.exponent < -99 {
            x = .zero
        }
    }

    /// Forgets the pending subroutine returns, and with them a SOLVE or ∫ under way.
    mutating func dropReturns() {
        returnStack = []
        solve = nil
        integrate = nil
    }

    /// Back to line 000 with no subroutine returns pending and no SOLVE or ∫ under way.
    mutating func resetProgramPosition() {
        pc = 0
        returnStack = []
        solve = nil
        integrate = nil
    }

    // MARK: - Stack

    /// The line that will execute next. Line 000 is the end of memory as well as its top:
    /// from there it is the line a pending return goes back to, or line 001 if there is
    /// one. A return to SOLVE or ∫, or to the end of memory, shows as line 000.
    var nextLine: Int {
        guard pc == 0 || pc > program.count else { return pc }
        if let pending = returnStack.last { return pending > program.count ? 0 : max(pending, 0) }
        return program.isEmpty ? 0 : 1
    }

    mutating func endEntry() {
        entering = false
    }

    mutating func enableLift() {
        liftEnabled = true
        keepsImaginary = false
    }

    mutating func lift() {
        t = z
        z = y
        y = x
        ti = zi
        zi = yi
        yi = xi
    }

    /// A number keyed in or recalled: the stack lifts unless the last operation disabled it.
    mutating func push(_ value: Value, imaginary: DecimalFloat = .zero) {
        if liftEnabled {
            lift()
            xi = imaginary
        } else if !keepsImaginary {
            xi = imaginary
        }
        x = value
        enableLift()
    }

    /// The result of a one-number function replaces X.
    mutating func unary(_ result: Value, imaginary: DecimalFloat? = nil) {
        lastX = x
        lastXi = xi
        x = result
        if let imaginary { xi = imaginary }
    }

    /// The result of a two-number function replaces X and Y, and the stack drops.
    mutating func binary(_ result: Value, imaginary: DecimalFloat = .zero) {
        lastX = x
        lastXi = xi
        x = result
        xi = imaginary
        y = z
        z = t
        yi = zi
        zi = ti
    }

    /// The number in a register. A matrix descriptor where a number is needed is Error 1.
    func number(_ value: Value) throws -> DecimalFloat {
        guard case .number(let number) = value else { throw CalcError(code: 1) }
        return number
    }

    /// Notes an overflow by setting flag 9, which makes the display blink.
    mutating func checked(_ result: (value: DecimalFloat, overflow: Bool)) -> DecimalFloat {
        if result.overflow { flags[Self.overflowFlag] = true }
        return result.value
    }

    mutating func rounded(_ value: DD) -> DecimalFloat { checked(DecimalFloat.rounded(value)) }

    // MARK: - Digit entry

    mutating func beginEntry() {
        guard !entering else { return }
        push(.zero)
        entry = NumberEntry()
        entering = true
    }

    mutating func updateEntry() {
        let result = entry.evaluated
        // A zero has no sign, however it was arrived at.
        if result.value.isZero { entry.negative = false }
        x = .number(checked(result))
        liftEnabled = true
        // A number keyed past either end of the range ends digit entry there, as the
        // largest number or as zero.
        let underflowed = result.value.isZero && entry.exponent != nil && entry.mantissa.contains { $0 > "0" && $0 <= "9" }
        if result.overflow || underflowed { entering = false }
    }

    mutating func enterDigit(_ digit: Int) {
        if entering, entry.exponent == nil, entry.digitCount >= 10 { return }
        beginEntry()
        if let exponent = entry.exponent {
            entry.exponent = String((exponent + String(digit)).suffix(2))
        } else {
            entry.mantissa += String(digit)
        }
        updateEntry()
    }

    mutating func enterPoint() {
        beginEntry()
        guard entry.exponent == nil, !entry.mantissa.contains(".") else { return }
        entry.mantissa += entry.mantissa.isEmpty ? "0." : "."
        updateEntry()
    }

    /// EEX. With no number keyed in, the mantissa is taken to be 1. It is ignored when the
    /// mantissa has more than seven digits before the point.
    mutating func enterExponent() {
        if entering {
            guard entry.exponent == nil else { return }
            if entry.value.isZero {
                // An exponent with no mantissa, or a mantissa of zero, is taken to be of 1.
                entry.mantissa = "1"
            } else if entry.integerDigitCount > 7 {
                return
            }
        } else {
            beginEntry()
            entry.mantissa = "1"
        }
        entry.exponent = "00"
        updateEntry()
    }

    /// ←: takes back the last digit keyed, or clears X once digit entry has ended. With the
    /// display blinking after an overflow, it only stops the blinking.
    mutating func backspace() {
        if flags[Self.overflowFlag] {
            flags[Self.overflowFlag] = false
            return
        }
        if entering {
            if let exponent = entry.exponent {
                // The exponent's digits go first, then its sign, then the exponent itself.
                if exponent != "00" {
                    entry.exponent = "0" + exponent.prefix(1)
                } else if entry.exponentNegative {
                    entry.exponentNegative = false
                } else {
                    entry.exponent = nil
                }
            } else {
                entry.mantissa.removeLast()
            }
            if !entry.mantissa.isEmpty {
                updateEntry()
                return
            }
        }
        clearX()
    }

    mutating func clearX() {
        x = .zero
        entering = false
        liftEnabled = false
        keepsImaginary = true
    }

    // MARK: - Display

    /// Numbers and program lines with the point and the comma exchanged, after ON `.`.
    private func marked(_ cells: [LCD.Cell]) -> [LCD.Cell] {
        guard marksSwapped else { return cells }
        return cells.map { LCD.Cell(char: $0.char, dot: $0.comma, comma: $0.dot) }
    }

    private func cells(for value: Value) -> [LCD.Cell] {
        switch value {
        case .number(let number): return marked(number.cells(format: format, places: places))
        case .matrix(let index): return descriptorCells(index)
        }
    }

    /// True while the display should blink: flag 9 is set after an overflow.
    var blinking: Bool { isOn && (heldBlink ?? flags[Self.overflowFlag]) && !running && !programMode }

    var lcd: LCD {
        var display = LCD()
        // Switched on, the display stays blank until ON is let go.
        guard isOn, wakingWithOn == nil else { return display }
        if selfTest == true { return .everythingLit }
        var shownLine: Int?
        if case .line(let line) = transient { shownLine = line }
        display.user = userMode
        display.f = entryKeys.last == .shiftF || fAfterPrefix == true
        display.g = entryKeys.last == .shiftG
        display.rad = trigMode == .radians
        display.grad = trigMode == .grads
        display.complex = complexMode
        // A line shown in Run mode, by SST or by a key that starts a program, does not light PRGM.
        display.prgm = programMode

        var text: String?
        var heldDescriptor = false
        if case .descriptor = transient { heldDescriptor = true }
        if case .element = transient { heldDescriptor = true }
        if powerError {
            text = " Pr Error"
        } else if let error, !heldDescriptor {
            // An error in a matrix operation, or in one on an element, waits for the key
            // to be let go.
            text = " Error" + (error < 10 ? "  \(error)" : " \(error)")
        } else if case .text(let message) = transient {
            text = message
        }
        // "R" is the raised r of "running", a different shape from the r in "Error".
        if text == nil, running, shownLine == nil { text = " Running" }
        if let text {
            for (i, ch) in text.prefix(LCD.cellCount - 1).enumerated() { display.cells[i + 1].char = ch }
        } else if programMode || shownLine != nil {
            display.cells = marked(lineCells(shownLine ?? pc))
        } else if case .imaginary = transient {
            display.cells = marked(xi.cells(format: format, places: places))
        } else if case .element(let matrix, let row, let column) = transient {
            display.cells = elementCells(matrix, row: row, column: column)
        } else if case .descriptor(let matrix, let rows, let columns, let lu) = transient {
            display.cells = Self.descriptorCells(matrix, rows: rows, columns: columns, lu: lu)
        } else if entering {
            display.cells = marked(entry.cells)
        } else {
            display.cells = cells(for: x)
        }
        return display
    }
}
