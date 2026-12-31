// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import Foundation

/// Keystroke programming: memory, editing, and execution.
extension Calculator {
    /// Return-stack entries marking where SOLVE and ∫ called the function they work on.
    static let solveMarker = -1
    static let integrateMarker = -2

    // MARK: - Memory allocation

    var programBytes: Int { program.reduce(0) { $0 + $1.op.byteCount(user: $1.user) } }

    /// Program lines take registers from the common pool seven bytes at a time.
    var programRegisters: Int { (programBytes + 6) / 7 }

    var matrixElements: Int { matrices.reduce(0) { $0 + $1.elements.count } }

    /// Registers taken for the time being by SOLVE and ∫: 5, or 23 with ∫ under way.
    private var advancedRegisters: Int { integrate != nil ? 23 : (solve != nil ? 5 : 0) }

    /// Registers in the common pool not yet given to programs, matrices, the imaginary
    /// stack, or SOLVE and ∫.
    var uncommittedRegisters: Int {
        65 - dataRegisters - programRegisters - matrixElements - (complexMode ? 5 : 0) - advancedRegisters
    }

    /// The MEM display, `dd uu pp-b`: the highest data register, the uncommitted registers,
    /// the registers holding program lines, and the bytes left before another is taken.
    var memoryText: String {
        func pad(_ number: Int) -> String { (number < 10 ? " " : "") + String(number) }
        return "\(pad(dataRegisters)) \(pad(uncommittedRegisters)) \(pad(programRegisters))-\(programRegisters * 7 - programBytes)"
    }

    // MARK: - Program mode: keying in and editing

    /// Records an instruction, or carries out one of the functions that edit the program.
    mutating func programEntry(_ op: Op) -> Bool {
        switch op {
        case .programMode:
            programMode = false
        case .sst:
            pc = pc >= program.count ? 0 : pc + 1
        case .bst:
            pc = pc == 0 ? program.count : pc - 1
        case .backspace:
            if pc > 0 {
                program.remove(at: pc - 1)
                pc -= 1
                // A line deleted drops pending returns, as one keyed in does.
                dropReturns()
            }
        case .clearProgram:
            program = []
            resetProgramPosition()
        case .gotoLine(let line):
            if line <= program.count {
                // GTO drops pending returns in Program mode too.
                resetProgramPosition()
                pc = line
            } else {
                error = 4
            }
        case .memory:
            transient = .text(memoryText)
        case .user:
            userMode.toggle()
        case .clearPrefix, .imaginary:
            break
        default:
            let instruction = Instruction(op: op, user: userMode && op.stepsInUserMode)
            // A line that needs another register from the pool can't go in when none is left.
            let bytes = programBytes + op.byteCount(user: instruction.user)
            guard (bytes + 6) / 7 - programRegisters <= uncommittedRegisters else {
                error = 4
                return true
            }
            // New lines go in after the one on display, which then becomes the new line.
            program.insert(instruction, at: pc)
            pc += 1
            dropReturns()
        }
        return true
    }

    // MARK: - Execution

    /// Runs the program until it stops. The app steps the program itself so it
    /// can show progress; this is for tests and anything else that wants the result.
    mutating func run(maxSteps: Int = 5_000_000) {
        var steps = 0
        while running, steps < maxSteps {
            if pausing { pausing = false }
            step()
            steps += 1
        }
    }

    /// Executes the instruction on the current line and moves to the next.
    mutating func step() {
        pausing = false
        if pc == 0 { pc = 1 }
        let line = pc
        var failed = false
        do {
            guard pc <= program.count else {
                // The end of memory acts as RTN, and like RTN it ends a number being keyed in
                // and enables stack lift.
                endEntry()
                enableLift()
                try returnFromSubroutine()
                return
            }
            pc += 1
            let instruction = program[line - 1]
            try perform(instruction.op, inProgram: true, user: instruction.user)
        } catch let failure as CalcError {
            error = failure.code
            failed = true
        } catch {}
        settleX()
        if failed {
            // Stop on the line that failed so it can be inspected in Program mode. A SOLVE
            // from the keyboard that finds no root is not a line that failed: it ends at
            // line 000 like any other.
            pc = min(line, program.count)
            running = false
            entering = false
        }
        // Stopped past the last line, the program is at the end of memory: line 000.
        if !running, pc > program.count { pc = 0 }
    }

    /// RTN: back to the line after the GSB, or to SOLVE or ∫ if they made the call. With
    /// nothing to return to, the program stops at line 000. A GSB on the last line returns
    /// to the end of memory, which is a return again at once, whether the program is
    /// running or being stepped.
    mutating func returnFromSubroutine() throws {
        while let line = returnStack.popLast() {
            switch line {
            case Self.solveMarker: return try solveReturned()
            case Self.integrateMarker: return try integrateReturned()
            default:
                if line <= program.count {
                    pc = line
                    return
                }
            }
        }
        pc = 0
        running = false
    }

    /// The line a GTO or GSB goes to. `nil` takes it from the Index register: a label
    /// if the number there is positive, a line number if it is negative, and the label
    /// of the same letter if it holds a matrix descriptor.
    func target(of label: Int?) throws -> Int {
        if let label { return try findLabel(label) }
        if case .matrix(let matrix) = indexRegister { return try findLabel(20 + matrix) }
        guard let number = try number(indexRegister).integerValue else { throw CalcError(code: 4) }
        if number < 0 {
            guard -number <= program.count else { throw CalcError(code: 4) }
            return -number
        }
        guard number <= 24 else { throw CalcError(code: 4) }
        return try findLabel(number)
    }

    /// Searches downward from the current line, wrapping at the end of memory, for a label.
    func findLabel(_ label: Int) throws -> Int {
        let count = program.count
        for offset in 0..<count {
            let line = (max(pc, 1) - 1 + offset) % count + 1
            if program[line - 1].op == .label(label) { return line }
        }
        throw CalcError(code: 4)
    }

    /// Calls the function SOLVE or ∫ is working on, with the stack filled with `argument`.
    private mutating func call(line: Int, argument: DecimalFloat, marker: Int) {
        let value = Value.number(argument)
        x = value
        y = value
        z = value
        t = value
        xi = .zero
        yi = .zero
        zi = .zero
        ti = .zero
        returnStack.append(marker)
        pc = line
        running = true
        enableLift()
    }

    // MARK: - SOLVE

    /// A search for a root in progress, done the way the HP-15C's own firmware does it,
    /// step for step and digit for digit. The function is called once for each sample;
    /// the state here is what carries the search from one call to the next.
    struct SolveState: Codable, Equatable {
        var line: Int
        /// The line to carry on from, and whether the search was started from the keyboard.
        var resume: Int
        var fromKeyboard: Bool
        /// The sample being taken.
        var sample: DecimalFloat
        /// The newest point kept and the function's value there. Until the function is
        /// seen to change sign this is the best point so far.
        var near: DecimalFloat
        var nearValue = DecimalFloat.zero
        /// The other point and its value. Zero for the value means there is none yet.
        var far: DecimalFloat
        var farValue = DecimalFloat.zero
        /// How many more samples may fail to improve before the search gives up.
        var allowance = 3
        /// Whether two samples of opposite sign are known, and whether the far value
        /// has been replaced by an estimate.
        var bracketed = false
        var bent = false
    }

    private enum SolveOutcome {
        case sample, root, exactRoot, noRoot
    }

    /// SOLVE: the two initial guesses are in X and Y.
    mutating func beginSolve(_ label: Int, inProgram: Bool) throws {
        guard solve == nil else { throw CalcError(code: 7) }
        var first = try number(y)
        let second = try number(x)
        let line = try findLabel(label)
        guard uncommittedRegisters >= (integrate == nil ? 5 : 0) else { throw CalcError(code: 10) }
        if first == second {
            // Equal guesses are parted at the seventh digit.
            if first.isZero {
                first = DecimalFloat(mantissa: 1_000_000_000, exponent: -7)
            } else if first.mantissa / 1000 % 10 == 9 {
                first.mantissa -= 1000
            } else {
                first.mantissa += 1000
            }
        }
        solve = SolveState(line: line, resume: pc, fromKeyboard: !inProgram, sample: first, near: first, far: second)
        call(line: line, argument: first, marker: Self.solveMarker)
    }

    /// The function has returned its value for the sample asked for: decide on the next
    /// sample, or finish.
    mutating func solveReturned() throws {
        guard var state = solve else { return }
        let value: DecimalFloat
        do {
            value = try number(x)
        } catch {
            solve = nil
            throw error
        }
        let outcome = Self.advance(&state, value: value)
        if outcome == .sample {
            solve = state
            return call(line: state.line, argument: state.sample, marker: Self.solveMarker)
        }
        // The root is left in X, the other point in Y and the function's value in Z; T
        // keeps what the function left in Y. With no root found, the keyboard shows
        // Error 8 and a program skips its next line.
        solve = nil
        t = y
        ti = yi
        if outcome == .exactRoot {
            x = .number(state.sample)
            y = .number(state.sample)
            z = .number(.zero)
        } else {
            x = .number(state.near)
            y = .number(state.far)
            z = .number(state.nearValue)
        }
        xi = .zero
        yi = .zero
        zi = .zero
        enableLift()
        pc = state.resume
        if state.fromKeyboard {
            running = false
            if outcome == .noRoot { error = 8 }
        } else if outcome == .noRoot {
            skipLine(true)
        }
    }

    private static let onePlus = Extended(DecimalFloat(mantissa: 1_000_000_001))
    private static let oneMinus = Extended(DecimalFloat(mantissa: 9_999_999_999, exponent: -1))
    private static let extendedOne = Extended(DecimalFloat.one)
    private static let half = Extended(DecimalFloat(mantissa: 5_000_000_000, exponent: -1))
    private static let hundred = Extended(DecimalFloat(100))
    private static let thousand = Extended(DecimalFloat(1000))
    private static let thousandth = Extended(DecimalFloat(mantissa: 1_000_000_000, exponent: -3))

    /// Takes the search one sample further. Sums, products and quotients carry thirteen
    /// digits; what is kept is rounded to ten.
    private static func advance(_ state: inout SolveState, value: DecimalFloat) -> SolveOutcome {
        var value = value
        var fresh = false
        if value.isZero { return .exactRoot }
        if !state.bracketed {
            if state.nearValue.isZero {
                // The first sample: take the other guess next.
                state.nearValue = value
                state.farValue = .zero
                state.sample = state.far
                return .sample
            }
            if value.negative != state.nearValue.negative {
                state.bracketed = true
                fresh = true
            } else {
                if DecimalFloat.compare(value.magnitude, state.nearValue.magnitude) < 0 {
                    if !state.farValue.isZero { state.allowance = min(state.allowance + 1, 3) }
                    state.farValue = state.nearValue
                    state.far = state.near
                    state.near = state.sample
                    state.nearValue = value
                } else if state.farValue.isZero {
                    state.farValue = value
                } else {
                    return turn(&state, value: value)
                }
                return secant(&state)
            }
        } else if value.negative != state.nearValue.negative {
            fresh = true
        } else {
            bend(&state, value: value)
        }

        while true {
            if fresh {
                state.farValue = state.nearValue
                state.far = state.near
                state.bent = false
            }
            state.nearValue = value
            state.near = state.sample
            let near = Extended(state.near)
            let span = near - Extended(state.far)
            let ratio = Extended(state.farValue) / Extended(state.nearValue) - onePlus
            // The ratio is never zero: it is one value over another of the opposite sign.
            let move = (span / ratio).roundedToTen
            state.sample = (move + near).rounded
            if state.sample == state.near {
                // The step is too small to show: move one unit in the last digit instead.
                state.sample = neighbour(of: state.near, upward: !(Extended(state.far) - near).negative)
                if state.sample == state.far { return .root }
            }
            if state.sample == state.far, !state.bent {
                value = state.farValue
                fresh = true
                continue
            }
            return .sample
        }
    }

    /// The secant through the two points kept, taken no more than a hundred times their
    /// distance and then a little further.
    private static func secant(_ state: inout SolveState) -> SolveOutcome {
        let nearValue = Extended(state.nearValue)
        let near = Extended(state.near)
        let difference = Extended(state.farValue) - nearValue
        var factor = hundred
        if !difference.roundedToTen.isZero {
            let slope = Extended(((nearValue * onePlus) / difference).rounded)
            if (slope - hundred).roundedToTen.negative { factor = slope }
        }
        let span = near - Extended(state.far)
        var next = factor * span + near
        next = next * (span.negative == next.negative ? onePlus : oneMinus)
        state.sample = next.rounded
        if state.sample == state.near {
            state.sample = (span + near).rounded
            if state.sample == state.near { return .noRoot }
        }
        return .sample
    }

    /// A sample that is no better than the best: unless too many have failed, go to the
    /// turning point of the parabola through the three points.
    private static func turn(_ state: inout SolveState, value: DecimalFloat) -> SolveOutcome {
        if state.allowance == 0 { return .noRoot }
        state.allowance -= 1
        let sample = Extended(state.sample), near = Extended(state.near), far = Extended(state.far)
        let nearValue = Extended(state.nearValue)
        let reach = sample - near
        let farSpan = far - near
        let farGap = sample - far
        // Coincident points cannot happen with samples that differ, but a zero divisor
        // must not be divided by.
        guard !reach.isZero, !farSpan.isZero, !farGap.isZero else { return .noRoot }
        let newSlope = (Extended(value) - nearValue) / reach
        let oldSlope = (Extended(state.farValue) - nearValue) / farSpan
        let curve = (newSlope - oldSlope) / farGap
        let width = curve.isZero ? reach : reach - newSlope / curve
        state.far = (width * half + near).rounded
        if state.far == state.near {
            state.far = (reach * half + near).rounded
            if state.far == state.near {
                state.far = state.sample
                return .noRoot
            }
        }
        if state.far == state.sample { return .noRoot }
        state.farValue = .zero
        state.sample = state.far
        return .sample
    }

    /// A sample on the same side of the root as the last one: the value kept for the far
    /// end is replaced by one on the line through the two newest points, held between a
    /// thousandth and a thousand times the new value.
    private static func bend(_ state: inout SolveState, value: DecimalFloat) {
        let sample = Extended(state.sample)
        let new = Extended(value)
        let opposite = new.negated
        let limit = (opposite * thousand).rounded
        state.bent = true
        let gap = sample - Extended(state.near)
        guard !gap.isZero else {
            state.farValue = limit
            return
        }
        let rise = Extended(state.nearValue) / new - extendedOne
        let quotient = (rise * (Extended(state.far) - sample)) / gap
        var scale = (Extended(quotient.rounded) - extendedOne).roundedToTen
        if (scale - thousandth).roundedToTen.negative {
            scale.negative = false
            let eased = (scale + thousandth) / (scale + extendedOne)
            state.farValue = (eased - thousand).roundedToTen.negative ? (eased * opposite).rounded : limit
        } else if (scale - thousand).roundedToTen.negative {
            state.farValue = (scale * opposite).rounded
        } else {
            state.farValue = limit
        }
    }

    /// The ten-digit number next to `value`, above it or below it.
    private static func neighbour(of value: DecimalFloat, upward: Bool) -> DecimalFloat {
        if value.isZero { return DecimalFloat(negative: !upward, mantissa: 1_000_000_000, exponent: -99) }
        var result = value
        if upward != value.negative {
            result.mantissa += 1
            if result.mantissa == 10_000_000_000 {
                result.mantissa = 1_000_000_000
                result.exponent += 1
            }
        } else if result.mantissa == 1_000_000_000 {
            result.mantissa = 9_999_999_999
            result.exponent -= 1
        } else {
            result.mantissa -= 1
        }
        if result.exponent > 99 { return DecimalFloat(negative: value.negative, mantissa: 9_999_999_999, exponent: 99) }
        if result.exponent < -99 { return .zero }
        return result
    }

    // MARK: - Integration

    /// An integration in progress, done the way the HP-15C's own firmware does it, step
    /// for step and digit for digit. The interval is sampled in pairs that close in on its
    /// ends, each level doubling the count, and the levels are extrapolated in a Romberg
    /// table. What is worked on is the function's mean value; the width of the interval is
    /// multiplied in at the end. As with SOLVE, the state carries the work from one call of
    /// the function to the next.
    struct IntegrateState: Codable, Equatable {
        var line: Int
        var resume: Int
        var fromKeyboard: Bool
        var lower: DecimalFloat
        var upper: DecimalFloat
        /// Which sample is awaited: 0 for the one at the middle, then 1 and 2 for the two
        /// of a pair.
        var awaiting = 0
        /// The mean value so far, what was lost in rounding it, and its uncertainty.
        var estimate = Extended.zero
        var correction = Extended.zero
        var uncertainty = Extended.zero
        /// Twice the number of pairs in the level, and the odd number of the pair.
        var count = Extended.zero
        var pair = Extended.zero
        /// The level's weighted sums of the function's values and of their uncertainties.
        var sum = Extended.zero
        var uncertaintySum = Extended.zero
        /// The second sample point of the pair, and what the first one gave.
        var second = DecimalFloat.zero
        var firstValue = Extended.zero
        var firstUncertainty = Extended.zero
        /// The Romberg table's corrections from the level before, and the level's number.
        var table = [Extended](repeating: .zero, count: 7)
        var level = 0
        /// The integral as the level before left it, which each sample puts in LAST X.
        var current = DecimalFloat.zero
    }

    private static let quarter = Extended(DecimalFloat(mantissa: 2_500_000_000, exponent: -1))
    private static let two = Extended(DecimalFloat(2))
    private static let three = Extended(DecimalFloat(3))
    private static let four = Extended(DecimalFloat(4))
    private static let minusOne = Extended(DecimalFloat(-1))
    private static let minusOneAndAHalf = Extended(DecimalFloat(negative: true, mantissa: 1_500_000_000))

    /// ∫: the lower limit is in Y and the upper limit in X.
    mutating func beginIntegrate(_ label: Int, inProgram: Bool) throws {
        guard integrate == nil else { throw CalcError(code: 7) }
        let lower = try number(y), upper = try number(x)
        let line = try findLabel(label)
        guard uncommittedRegisters >= (solve == nil ? 23 : 18) else { throw CalcError(code: 10) }
        let state = IntegrateState(line: line, resume: pc, fromKeyboard: !inProgram, lower: lower, upper: upper)
        let low = Extended(lower)
        let span = Extended(upper) - low
        guard !span.isZero else {
            return finishIntegrate(state, result: (.zero, false), uncertainty: (.zero, false))
        }
        integrate = state
        lastX = .number(.zero)
        lastXi = .zero
        call(line: line, argument: (span * Self.half + low).rounded, marker: Self.integrateMarker)
    }

    /// How uncertain a value of the function is taken to be: half a unit in the last
    /// digit the display format shows.
    private func uncertainty(of value: Extended) -> Extended {
        let size = value.isZero ? -99 : value.exponent
        var result = Extended()
        result.mantissa = 5_000_000_000_000
        if format != .fix {
            result.exponent = size - places - 1
        } else if size + places - 9 < 0 {
            result.exponent = -(places + 1)
        } else {
            result.exponent = size - 10
        }
        return result
    }

    mutating func integrateReturned() throws {
        guard var state = integrate else { return }
        let value: Extended
        do {
            value = Extended(try number(x))
        } catch {
            integrate = nil
            throw error
        }
        let size = uncertainty(of: value)
        switch state.awaiting {
        case 0:
            state.estimate = value
            state.uncertainty = size
            state.count = Self.two
            beginLevel(&state)
        case 1:
            state.firstValue = value
            state.firstUncertainty = size
            state.awaiting = 2
            return sample(state, at: state.second)
        default:
            let sizes = (size + state.firstUncertainty).roundedToTen
            let position = state.pair / state.count
            let weight = (position * position + Self.minusOne) * Self.minusOneAndAHalf
            state.uncertaintySum = (weight * sizes + state.uncertaintySum).roundedToTen
            state.sum = weight * (state.firstValue + value) + state.sum
            state.pair = (Self.two + state.pair).roundedToTen
        }
        while true {
            let left = state.count - state.pair
            if !left.roundedToTen.negative {
                // The next pair, the same distance in from each end.
                let low = Extended(state.lower), high = Extended(state.upper)
                let inward = left / state.count
                let square = (inward * inward).roundedToTen
                var part = (state.count + state.count + state.pair) * square
                part = ((part / state.count) * Self.quarter).roundedToTen
                let offset = ((high - low) * part).roundedToTen
                state.second = (high - offset).rounded
                state.awaiting = 1
                return sample(state, at: (offset + low).rounded)
            }
            if let (result, uncertainty) = endLevel(&state) {
                return finishIntegrate(state, result: result, uncertainty: uncertainty)
            }
            beginLevel(&state)
        }
    }

    /// Calls the function at a sample point, with the integral so far in LAST X.
    private mutating func sample(_ state: IntegrateState, at point: DecimalFloat) {
        integrate = state
        lastX = .number(state.current)
        lastXi = .zero
        call(line: state.line, argument: point, marker: Self.integrateMarker)
    }

    private func beginLevel(_ state: inout IntegrateState) {
        state.sum = .zero
        state.uncertaintySum = .zero
        let mean = (state.correction + state.estimate).roundedToTen
        state.current = ((Extended(state.upper) - Extended(state.lower)) * mean).rounded
        state.pair = Self.extendedOne
    }

    /// A ten-digit number times a small whole number, cut to ten digits.
    private static func scaled(_ value: Extended, by factor: UInt64) -> Extended {
        var result = value
        var digits = value.mantissa / 1000 * factor
        if digits >= 10_000_000_000 {
            digits /= 10
            result.exponent += 1
        }
        result.mantissa = digits * 1000
        return result
    }

    /// Folds a finished level into the estimate and the Romberg table. Returns the
    /// integral and its uncertainty once the table has settled.
    private func endLevel(
        _ state: inout IntegrateState
    ) -> (result: (value: DecimalFloat, overflow: Bool), uncertainty: (value: DecimalFloat, overflow: Bool))? {
        let half = Self.half
        var count = state.count
        let square = (count * count.negated).roundedToTen
        let levelUncertainty = (state.uncertaintySum / count).roundedToTen
        var change = state.uncertainty / square - state.uncertainty + levelUncertainty
        state.uncertainty = (change * half + state.uncertainty).roundedToTen

        change = state.sum / count - state.estimate + state.table[0]
        let share = (state.estimate + state.table[0]) / square
        let mean = (change + share) * half + state.estimate

        count = Self.scaled(count, by: 2)
        state.count = count
        let divisor = (count * count + Self.minusOne).roundedToTen
        state.uncertainty = (state.uncertainty / divisor + state.uncertainty).roundedToTen
        let extrapolated = mean + mean / divisor
        let estimate = extrapolated.roundedToTen
        var correction = (extrapolated - estimate).roundedToTen
        let difference = (estimate - state.estimate).roundedToTen
        state.estimate = estimate

        // Each column of the table is compared with what it was a level ago. The work is
        // done at the first column that has stopped moving after one that was settling.
        let last = min(state.level, 6)
        var settling = true, moving = true
        var power = Extended.zero
        var column = 0
        var finished = false
        while true {
            if settling {
                settling = false
            } else {
                moving = false
            }
            power = (power * Self.four + Self.three).roundedToTen
            let moved = (correction - state.table[column] + difference).roundedToTen
            var size = moved
            size.negative = false
            if (Self.scaled(state.uncertainty, by: 3) - size).roundedToTen.negative {
                settling = false
                moving = true
                if column < last, !moved.isZero {
                    let ratio = (state.table[column].negated + state.table[column + 1]) * power / moved - Self.two
                    if ratio.roundedToTen.negative { settling = true }
                } else {
                    settling = true
                }
            }
            state.table[column] = correction
            correction = (moved / power + correction).roundedToTen
            if !moving {
                finished = true
                break
            }
            column += 1
            if last < column { break }
        }
        state.correction = correction
        guard finished else {
            if state.level < 6 { state.table[column] = correction }
            state.level = min(state.level + 1, 9)
            return nil
        }

        let span = Extended(state.upper) - Extended(state.lower)
        let result = (span * (correction + state.estimate)).roundedToTen
        var width = span
        width.negative = false
        var unit = Extended.zero
        if !result.isZero {
            unit.mantissa = 5_000_000_000_000
            unit.exponent = result.exponent - 10
        }
        return (result.result, (width * state.uncertainty + unit).result)
    }

    /// Leaves the integral in X, its uncertainty in Y, and the limits in Z and T.
    private mutating func finishIntegrate(
        _ state: IntegrateState,
        result: (value: DecimalFloat, overflow: Bool),
        uncertainty: (value: DecimalFloat, overflow: Bool)
    ) {
        integrate = nil
        // The uncertainty is worked out first, so an overflow of either blinks the display.
        y = .number(checked(uncertainty))
        x = .number(checked(result))
        z = .number(state.upper)
        t = .number(state.lower)
        xi = .zero
        yi = .zero
        zi = .zero
        ti = .zero
        enableLift()
        pc = state.resume
        if state.fromKeyboard { running = false }
    }

    // MARK: - Display

    /// A program line as shown in Program mode: `001-42,21,11`.
    func lineCells(_ line: Int) -> [LCD.Cell] {
        var cells = [LCD.Cell](repeating: LCD.Cell(), count: LCD.cellCount)
        for (index, character) in (String(format: "%03d", line) + "-").enumerated() {
            cells[index + 1].char = character
        }
        guard line > 0, line <= program.count else { return cells }
        let instruction = program[line - 1]
        // A matrix-element instruction keyed in User mode shows a u in place of the dash.
        if instruction.user { cells[4].char = "u" }

        /// Writes a code so that it ends at `end`. A code with a point has it in the position before its digit.
        func place(_ code: String, endingAt end: Int) -> Int {
            var position = end
            for character in code.reversed() {
                if character == "." {
                    cells[position].dot = true
                } else {
                    cells[position].char = character
                }
                position -= 1
            }
            return position
        }

        let codes = instruction.op.codes
        if codes.count == 3 {
            // Three codes are packed into two positions each, with commas between.
            for (code, end) in zip(codes, [6, 8, 10]) {
                _ = place(code, endingAt: end)
                if end != 10 { cells[end].comma = true }
            }
        } else {
            // One or two codes sit right-justified with a single blank between them.
            var position = 10
            for code in codes.reversed() {
                position = place(code, endingAt: position)
                if !code.hasPrefix(".") { position -= 1 }
            }
        }
        return cells
    }
}
