// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import Foundation

/// Executing instructions: the stack, the numeric functions, storage and flags.
extension Calculator {
    private static let math = CalcError(code: 0)

    /// Executes one instruction, from the keyboard or as a line of a running program.
    /// `user` says whether a matrix-element instruction steps R0 and R1.
    mutating func perform(_ op: Op, inProgram: Bool, user: Bool) throws {
        switch op {
        case .digit(let digit):
            enterDigit(digit)
            return
        case .dot:
            enterPoint()
            return
        case .eex:
            enterExponent()
            return
        case .chs where entering:
            if entry.exponent != nil {
                entry.exponentNegative.toggle()
            } else if !entry.value.isZero {
                entry.negative.toggle()
            }
            updateEntry()
            return
        case .enter:
            endEntry()
            lift()
            liftEnabled = false
            keepsImaginary = false
            return
        case .clx:
            clearX()
            return
        default:
            break
        }

        endEntry()
        switch op {
        case .chs:
            switch x {
            case .number(let number):
                // Changing the sign of zero does nothing at all, stack lift included.
                if number.isZero { return }
                x = .number(number.negated)
            case .matrix(let index): negateMatrix(index)
            }
        case .fn(let fn):
            if try function(fn, inProgram: inProgram) { return }
        case .sto(let register, let arithmetic):
            try store(register, arithmetic, user: user, inProgram: inProgram)
        case .rcl(let register, let arithmetic):
            try recall(register, arithmetic, user: user, inProgram: inProgram)
        case .stoElement(let matrix):
            // From the keyboard, the element's name shows while the key is held.
            let shown = try storeElementByStack(matrix, inProgram: inProgram)
            if !inProgram, let shown { transient = shown }
        case .rclElement(let matrix):
            let shown = try recallElementByStack(matrix)
            if !inProgram, let shown { transient = shown }
        case .stoMatrix(let matrix):
            try storeMatrix(matrix)
        case .rclMatrix(let matrix):
            push(.matrix(matrix))
        case .stoResult:
            guard case .matrix(let index) = x else { throw CalcError(code: 11) }
            resultMatrix = index
        case .rclResult:
            push(.matrix(resultMatrix))
        case .stoRandom:
            // The seed is the number's ten digits taken as a fraction: 12.5 gives 0.125. A
            // number below one is used as it is, to ten decimal places.
            let seed = try number(x)
            randomSeed = seed.exponent >= 0
                ? seed.mantissa
                : (seed.exponent < -10 ? 0 : seed.mantissa / UInt64(DecimalFloat.pow10(-seed.exponent - 1)))
        case .rclRandom:
            push(.number(DecimalFloat.make(negative: false, coefficient: UInt128(randomSeed), scale: -10).value))
        case .rclSigma:
            // Σx into X and Σy into Y.
            try checkRegister(7)
            pushPair(x: registers[3], y: registers[5])
        case .dim(let dimension):
            try setDimensions(dimension)
        case .rclDim(let dimension):
            try recallDimensions(dimension)
        case .exchange(let register):
            let location = try locate(register)
            showElement(location, inProgram: inProgram)
            let stored = read(location)
            try write(location, x)
            x = stored
        case .dse(let register):
            if try count(register, by: -1, inProgram: inProgram) { skipLine(inProgram) }
        case .isg(let register):
            if try count(register, by: 1, inProgram: inProgram) { skipLine(inProgram) }
        case .display(let newFormat, let digits):
            format = newFormat
            places = try digits ?? indexDigits()
        case .setFlag(let flag):
            try setFlag(flagNumber(flag), true)
        case .clearFlag(let flag):
            try setFlag(flagNumber(flag), false)
        case .testFlag(let flag):
            if try !flags[flagNumber(flag)] { skipLine(inProgram) }
        case .test(let test):
            if try !comparison(test) { skipLine(inProgram) }
        case .matrix(let function):
            try matrixFunction(function, inProgram: inProgram)
        case .result(let matrix):
            resultMatrix = matrix
        case .label:
            break
        case .gto(let label):
            pc = try target(of: label)
        case .gsb(let label):
            let line = try target(of: label)
            guard returnStack.filter({ $0 >= 0 }).count < 7 else {
                // A call one too deep has enabled stack lift by the time it fails.
                enableLift()
                throw CalcError(code: 5)
            }
            returnStack.append(pc)
            pc = line
        case .solve(let label):
            try beginSolve(label, inProgram: inProgram)
        case .integrate(let label):
            try beginIntegrate(label, inProgram: inProgram)
        case .hyperbolic(let trig):
            try hyperbolic(trig)
        case .inverseHyperbolic(let trig):
            try inverseHyperbolic(trig)
        default:
            break
        }
        if !op.isNeutral { enableLift() }
    }

    /// Executes a function that takes no further keys. Returns true if it has already
    /// settled stack lift itself.
    private mutating func function(_ fn: Fn, inProgram: Bool) throws -> Bool {
        switch fn {
        // Stack.
        case .rollDown:
            (x, y, z, t) = (y, z, t, x)
            (xi, yi, zi, ti) = (yi, zi, ti, xi)
        case .rollUp:
            (x, y, z, t) = (t, x, y, z)
            (xi, yi, zi, ti) = (ti, xi, yi, zi)
        case .swap:
            swap(&x, &y)
            swap(&xi, &yi)
        case .lastX:
            push(lastX, imaginary: lastXi)
            // LSTx brings its own imaginary part, even after CLx or ←.
            xi = lastXi
        case .pi:
            push(.number(.pi))

        // Arithmetic.
        case .add: try arithmetic(.add)
        case .subtract: try arithmetic(.subtract)
        case .multiply: try arithmetic(.multiply)
        case .divide: try arithmetic(.divide)

        // One-number functions.
        case .sqrt:
            try oneNumber(Firmware.realSqrt, firmware: Firmware.complexSqrt)
        case .square:
            try oneNumber(Firmware.realSquare, firmware: Firmware.complexSquare)
        case .reciprocal:
            if case .matrix(let index) = x {
                try invertMatrix(index)
            } else {
                try oneNumber(Firmware.realReciprocal, firmware: Firmware.complexReciprocal)
            }
        case .exp:
            try oneNumber(Firmware.realExp, firmware: Firmware.complexExp)
        case .ln:
            try oneNumber(Firmware.realLn, firmware: Firmware.complexLn)
        case .tenX:
            try oneNumber(Firmware.realTenToX, firmware: Firmware.complexTenToX)
        case .log:
            try oneNumber(Firmware.realLog, firmware: Firmware.complexLog)
        case .abs:
            if complexMode {
                let (size, imaginary) = try taken(Firmware.complexAbs(re: try number(x), im: xi))
                unary(.number(size), imaginary: imaginary)
            } else {
                unary(.number(try number(x).magnitude))
            }
        case .int:
            unary(.number(try number(x).integerPart))
        case .frac:
            unary(.number(try number(x).fractionalPart))
        case .round:
            unary(.number(roundedToDisplay(try number(x))))
        case .factorial:
            unary(.number(try taken(Firmware.realFactorial(try number(x)))))
        case .sin:
            try oneNumber({ [mode = firmwareAngleMode] in Firmware.realSin($0, mode: mode) }, firmware: Firmware.complexSin)
        case .cos:
            try oneNumber({ [mode = firmwareAngleMode] in Firmware.realCos($0, mode: mode) }, firmware: Firmware.complexCos)
        case .tan:
            try oneNumber({ [mode = firmwareAngleMode] in Firmware.realTan($0, mode: mode) }, firmware: Firmware.complexTan)
        case .asin:
            try oneNumber({ [mode = firmwareAngleMode] in Firmware.realAsin($0, mode: mode) }, firmware: Firmware.complexAsin)
        case .acos:
            try oneNumber({ [mode = firmwareAngleMode] in Firmware.realAcos($0, mode: mode) }, firmware: Firmware.complexAcos)
        case .atan:
            try oneNumber({ [mode = firmwareAngleMode] in Firmware.realAtan($0, mode: mode) }, firmware: Firmware.complexAtan)
        case .toHMS:
            unary(.number(try taken(Firmware.realToHMS(try number(x)))))
        case .toHours:
            unary(.number(try taken(Firmware.realToHours(try number(x)))))
        case .toRadians:
            unary(.number(try taken(Firmware.realToRadians(try number(x)))))
        case .toDegrees:
            unary(.number(try taken(Firmware.realToDegrees(try number(x)))))

        // Two-number functions.
        case .power:
            try power()
        case .percent:
            unary(.number(try taken(Firmware.realPercent(y: try number(y), x: try number(x)))))
        case .deltaPercent:
            unary(.number(try taken(Firmware.realPercentChange(y: try number(y), x: try number(x)))))
        case .toPolar:
            try toPolar()
        case .toRectangular:
            try toRectangular()
        case .permutations:
            if case .matrix(let index) = x {
                try complexToPartitioned(index)
            } else {
                try counting(combinations: false)
            }
        case .combinations:
            if case .matrix(let index) = x {
                try partitionedToComplex(index)
            } else {
                try counting(combinations: true)
            }

        // Complex mode.
        case .complexI:
            // The number in X becomes the imaginary part of the number in Y.
            let imaginary = try number(x)
            _ = try number(y)
            try setFlag(Self.complexFlag, true)
            x = y
            xi = imaginary
            y = z
            z = t
            yi = zi
            zi = ti
        case .reIm:
            let real = try number(x)
            try setFlag(Self.complexFlag, true)
            x = .number(xi)
            xi = real

        // Modes.
        case .deg: trigMode = .degrees
        case .rad: trigMode = .radians
        case .grad: trigMode = .grads

        // Statistics.
        case .sigmaPlus, .sigmaMinus:
            try accumulate(removing: fn == .sigmaMinus)
            return true
        case .mean:
            let n = Extended(try statistic(2))
            guard !n.isZero else { throw CalcError(code: 2) }
            let meanX = checked((Extended(try statistic(3)) / n).result)
            let meanY = checked((Extended(try statistic(5)) / n).result)
            pushPair(x: meanX, y: meanY)
        case .standardDeviation:
            let sums = try sums()
            let less = sums.n - Extended(.one)
            guard !sums.n.isZero, !less.isZero else { throw CalcError(code: 2) }
            // Divided by n and then by n - 1, as the HP-15C does it: one division by their
            // product can end in another last digit.
            let varianceX = sums.m / sums.n / less, varianceY = sums.nn / sums.n / less
            guard !varianceX.negative, !varianceY.negative else { throw CalcError(code: 2) }
            pushPair(x: checked(varianceX.squareRoot.result), y: checked(varianceY.squareRoot.result))
        case .linearRegression:
            let sums = try sums()
            guard !sums.m.isZero else { throw CalcError(code: 2) }
            // The slope goes to Y as it comes, even past either end of the range.
            let slope = (sums.p / sums.m).unchecked
            let divisor = sums.n * sums.m
            guard !divisor.isZero else {
                // The HP-15C has made room in the stack and put the slope in Y by the time
                // it finds it can't work out the intercept.
                // X keeps its real part, and its imaginary part as a number arriving would
                // leave it: only after CLx or ←.
                if liftEnabled {
                    lift()
                    xi = .zero
                } else if !keepsImaginary {
                    xi = .zero
                }
                lift()
                y = .number(slope)
                throw CalcError(code: 2)
            }
            let above: Extended = sums.m * sums.sumY
            let below: Extended = sums.p * sums.sumX
            // Divided by M and then by n, as the HP-15C does it.
            let intercept: Extended = (above - below) / sums.m / sums.n
            pushPair(x: checked(intercept.result), y: slope)
        case .yHat:
            let value = Extended(try number(x))
            let sums = try sums()
            let divisor = sums.n * sums.m
            let product = sums.nn * sums.m
            guard !divisor.isZero, !product.isZero, !product.negative else { throw CalcError(code: 2) }
            // The order of each product and of the two divisions is the HP-15C's, which
            // can decide the last digit.
            let estimate = (sums.m * sums.sumY + sums.p * (value * sums.n - sums.sumX)) / sums.m / sums.n
            let correlation = sums.p / product.squareRoot
            // The estimate replaces X, and the correlation coefficient goes in above it.
            // LSTx gets the number alone, without an imaginary part.
            lastX = x
            lastXi = .zero
            t = z
            z = y
            ti = zi
            zi = yi
            y = .number(checked(correlation.result))
            yi = .zero
            x = .number(checked(estimate.result))
            xi = .zero
        case .clearSigma:
            try checkRegister(7)
            for index in 2...7 { registers[index] = .zero }
            x = .zero
            y = .zero
            z = .zero
            t = .zero
            xi = .zero
            yi = .zero
            zi = .zero
            ti = .zero
        case .clearReg:
            registers = [Value](repeating: .zero, count: registers.count)
            indexRegister = .zero
        case .random:
            // The HP-15C's own generator, with the full period of 10¹⁰ whatever the seed.
            randomSeed = UInt64((UInt128(randomSeed) * 1_574_352_261 + 1_017_980_433) % 10_000_000_000)
            push(.number(DecimalFloat.make(negative: false, coefficient: UInt128(randomSeed), scale: -10).value))

        // Tests.
        case .xLessEqualY:
            if try DecimalFloat.compare(number(x), number(y)) > 0 { skipLine(inProgram) }
        case .xEqualZero:
            if try !comparison(-1) { skipLine(inProgram) }

        // Program control.
        case .runStop:
            if inProgram { running = false }
        case .pse:
            if inProgram { pausing = true }
        case .rtn:
            if inProgram {
                try returnFromSubroutine()
            } else {
                resetProgramPosition()
            }
        }
        return false
    }

    // MARK: - One-number functions

    /// Applies a one-number function to X, real or complex as the mode is. Both are worked
    /// out as the HP-15C's own firmware works them out, to the last digit.
    private mutating func oneNumber(
        _ real: (DecimalFloat) -> Firmware.RealResult,
        firmware: (DecimalFloat, DecimalFloat) -> Firmware.ComplexResult
    ) throws {
        let value = try number(x)
        guard complexMode else {
            unary(.number(try taken(real(value))))
            return
        }
        let (realPart, imaginaryPart) = try taken(firmware(value, xi))
        unary(.number(realPart), imaginary: imaginaryPart)
    }

    /// Takes an answer from the firmware's arithmetic: an error stops the function, and an
    /// overflow sets flag 9.
    private mutating func taken(_ result: Firmware.ComplexResult) throws -> (DecimalFloat, DecimalFloat) {
        if let code = result.error { throw CalcError(code: code) }
        if result.overflow { flags[Self.overflowFlag] = true }
        return (result.re, result.im)
    }

    /// Takes a real answer from the firmware's arithmetic in the same way.
    private mutating func taken(_ result: Firmware.RealResult) throws -> DecimalFloat {
        if let code = result.error { throw CalcError(code: code) }
        if result.overflow { flags[Self.overflowFlag] = true }
        return result.value
    }

    private var firmwareAngleMode: Firmware.AngleMode {
        switch trigMode {
        case .degrees: .degrees
        case .radians: .radians
        case .grads: .grads
        }
    }

    private mutating func hyperbolic(_ trig: Trig) throws {
        try oneNumber({ value in
            switch trig {
            case .sin: Firmware.realSinh(value)
            case .cos: Firmware.realCosh(value)
            case .tan: Firmware.realTanh(value)
            }
        }, firmware: { re, im in
            switch trig {
            case .sin: Firmware.complexSinh(re: re, im: im)
            case .cos: Firmware.complexCosh(re: re, im: im)
            case .tan: Firmware.complexTanh(re: re, im: im)
            }
        })
    }

    private mutating func inverseHyperbolic(_ trig: Trig) throws {
        try oneNumber({ value in
            switch trig {
            case .sin: Firmware.realAsinh(value)
            case .cos: Firmware.realAcosh(value)
            case .tan: Firmware.realAtanh(value)
            }
        }, firmware: { re, im in
            switch trig {
            case .sin: Firmware.complexAsinh(re: re, im: im)
            case .cos: Firmware.complexAcosh(re: re, im: im)
            case .tan: Firmware.complexAtanh(re: re, im: im)
            }
        })
    }

    /// RND: the number as the display shows it.
    private func roundedToDisplay(_ value: DecimalFloat) -> DecimalFloat {
        switch format {
        case .fix:
            // Rounded to the decimal places of FIX even where the display has gone over to
            // scientific notation: a large number is left alone, and a small one becomes zero.
            return value.rounded(decimalPlaces: places)
        case .sci, .eng:
            return value.rounded(significantDigits: places + 1)
        }
    }

    // MARK: - Two-number functions

    /// + − × ÷ on numbers, complex numbers and matrices.
    private mutating func arithmetic(_ operation: Arithmetic) throws {
        if case .matrix = x { return try matrixArithmetic(operation) }
        if case .matrix = y { return try matrixArithmetic(operation) }
        let a = try number(y), b = try number(x)
        if complexMode {
            let result = switch operation {
            case .add: Firmware.complexAdd(yRe: a, yIm: yi, xRe: b, xIm: xi)
            case .subtract: Firmware.complexSubtract(yRe: a, yIm: yi, xRe: b, xIm: xi)
            case .multiply: Firmware.complexMultiply(yRe: a, yIm: yi, xRe: b, xIm: xi)
            case .divide: Firmware.complexDivide(yRe: a, yIm: yi, xRe: b, xIm: xi)
            }
            let (real, imaginary) = try taken(result)
            binary(.number(real), imaginary: imaginary)
            return
        }
        binary(.number(try combine(operation, a, b)))
    }

    /// One arithmetic operation in exact decimal.
    mutating func combine(_ operation: Arithmetic, _ a: DecimalFloat, _ b: DecimalFloat) throws -> DecimalFloat {
        switch operation {
        case .add: return checked(DecimalFloat.add(a, b))
        case .subtract: return checked(DecimalFloat.subtract(a, b))
        case .multiply: return checked(DecimalFloat.multiply(a, b))
        case .divide:
            guard let result = DecimalFloat.divide(a, b) else { throw Self.math }
            return checked(result)
        }
    }

    /// y^x.
    private mutating func power() throws {
        let base = try number(y), exponent = try number(x)
        if complexMode {
            let (real, imaginary) = try taken(Firmware.complexPower(yRe: base, yIm: yi, xRe: exponent, xIm: xi))
            binary(.number(real), imaginary: imaginary)
            return
        }
        binary(.number(try taken(Firmware.realPower(y: base, x: exponent))))
    }

    /// →P: rectangular x, y to magnitude r in X and angle θ in Y. In Complex mode it works
    /// on the real and imaginary parts of X instead.
    private mutating func toPolar() throws {
        let a = try number(x)
        if complexMode {
            let (size, angle) = try taken(Firmware.complexToPolar(re: a, im: xi, mode: firmwareAngleMode))
            return setPair(size, angle)
        }
        let result = Firmware.realToPolar(x: a, y: try number(y), mode: firmwareAngleMode)
        let size = try taken(result)
        setPair(size, result.second ?? .zero)
    }

    /// →R: magnitude r in X and angle θ in Y to rectangular x and y.
    private mutating func toRectangular() throws {
        let size = try number(x)
        if complexMode {
            let (first, second) = try taken(Firmware.complexToRectangular(re: size, im: xi, mode: firmwareAngleMode))
            return setPair(first, second)
        }
        let result = Firmware.realToRectangular(x: size, y: try number(y), mode: firmwareAngleMode)
        let first = try taken(result)
        setPair(first, result.second ?? .zero)
    }

    /// Stores a pair of results in X and Y, or in the two parts of X in Complex mode.
    private mutating func setPair(_ first: DecimalFloat, _ second: DecimalFloat) {
        lastX = x
        lastXi = xi
        x = .number(first)
        if complexMode { xi = second } else { y = .number(second) }
    }

    /// Py,x and Cy,x.
    private mutating func counting(combinations: Bool) throws {
        let total = try number(y), chosen = try number(x)
        let result = combinations ? Firmware.realCombinations(y: total, x: chosen) : Firmware.realPermutations(y: total, x: chosen)
        binary(.number(try taken(result)))
    }

    // MARK: - Statistics

    private func statistic(_ index: Int) throws -> DecimalFloat {
        try checkRegister(7)
        return try number(registers[index])
    }

    /// The sums in R2 to R7 and the combinations of them the formulas use.
    /// They are worked out to thirteen digits from the ten-digit sums, as the HP-15C does.
    private func sums() throws -> (n: Extended, sumX: Extended, sumY: Extended, m: Extended, nn: Extended, p: Extended) {
        let n = Extended(try statistic(2)), sumX = Extended(try statistic(3)), sumX2 = Extended(try statistic(4))
        let sumY = Extended(try statistic(5)), sumY2 = Extended(try statistic(6)), sumXY = Extended(try statistic(7))
        return (n, sumX, sumY, n * sumX2 - sumX * sumX, n * sumY2 - sumY * sumY, n * sumXY - sumX * sumY)
    }

    /// Σ+ and Σ−: adds the point in X and Y to the sums, or takes it out, and shows n.
    private mutating func accumulate(removing: Bool) throws {
        let a = try number(x), b = try number(y)
        try checkRegister(7)
        for index in 2...7 { _ = try number(registers[index]) }
        // Each product goes into its sum with thirteen digits, and the sum is then rounded to ten.
        let ea = Extended(a), eb = Extended(b)
        let terms: [Extended] = [Extended(.one), ea, ea * ea, eb, eb * eb, ea * eb]
        for (offset, term) in terms.enumerated() {
            let current = Extended(try number(registers[2 + offset]))
            registers[2 + offset] = .number(checked((removing ? current - term : current + term).result))
        }
        lastX = x
        lastXi = xi
        x = registers[2]
        liftEnabled = false
        keepsImaginary = false
    }

    /// Two results placed in X and Y, lifting the stack for each as stack lift allows.
    private mutating func pushPair(x first: DecimalFloat, y second: DecimalFloat) {
        pushPair(x: .number(first), y: .number(second))
    }

    mutating func pushPair(x first: Value, y second: Value) {
        push(second)
        // The second number lifts the first with its imaginary part, which X keeps a copy of.
        lift()
        x = first
        enableLift()
    }

    // MARK: - Tests

    /// The conditional tests: TEST 0 to 9, and −1 for x = 0. Only x = 0, x ≠ 0, x = y and
    /// x ≠ y take complex numbers and matrix descriptors.
    private func comparison(_ test: Int) throws -> Bool {
        switch test {
        case -1, 0:
            let isZero: Bool
            switch x {
            case .matrix: isZero = false
            case .number(let value): isZero = value.isZero && (!complexMode || xi.isZero)
            }
            return test == -1 ? isZero : !isZero
        case 5, 6:
            let equal = x == y && (!complexMode || xi == yi)
            return test == 5 ? equal : !equal
        default:
            let a = try number(x)
            let againstZero = a.sign
            let againstY = try test >= 7 ? DecimalFloat.compare(a, number(y)) : 0
            switch test {
            case 1: return againstZero > 0
            case 2: return againstZero < 0
            case 3: return againstZero >= 0
            case 4: return againstZero <= 0
            case 7: return againstY > 0
            case 8: return againstY < 0
            default: return againstY >= 0
            }
        }
    }

    // MARK: - Flags

    private func flagNumber(_ flag: Int?) throws -> Int {
        if let flag { return flag }
        let number = try indexMagnitude()
        guard number <= 9 else { throw CalcError(code: 6) }
        return number
    }

    /// Sets or clears a flag. Flag 8 is Complex mode, which takes five registers for the imaginary stack.
    mutating func setFlag(_ flag: Int, _ value: Bool) throws {
        if flag == Self.complexFlag, value != flags[flag] {
            if value {
                guard uncommittedRegisters >= 5 else { throw CalcError(code: 10) }
            }
            xi = .zero
            yi = .zero
            zi = .zero
            ti = .zero
            lastXi = .zero
        }
        flags[flag] = value
    }

    // MARK: - Storage registers

    /// The whole part of the number in the Index register, with its sign.
    func indexInteger() throws -> Int {
        guard let value = try number(indexRegister).integerValue else { throw CalcError(code: 3) }
        return value
    }

    func indexMagnitude() throws -> Int { abs(try indexInteger()) }

    /// The number of display digits the Index register asks for: its whole part, held to 0 to 9.
    func indexDigits() throws -> Int {
        let value = try number(indexRegister)
        if value.negative { return 0 }
        return min(value.integerValue ?? 9, 9)
    }

    /// Error 3 if the storage register doesn't exist.
    func checkRegister(_ index: Int) throws {
        guard index >= 0, index <= dataRegisters else { throw CalcError(code: 3) }
    }

    /// Where an instruction's register is: a storage register, the Index register, or a matrix element.
    private enum Location {
        case register(Int)
        case index
        case element(Int, Int, Int)
    }

    private func locate(_ register: Register) throws -> Location {
        switch register {
        case .direct(let number):
            try checkRegister(number)
            return .register(number)
        case .index:
            return .index
        case .indirect:
            if case .matrix(let matrix) = indexRegister { return try elementLocation(matrix) }
            let number = try indexMagnitude()
            try checkRegister(number)
            return .register(number)
        case .matrix(let matrix):
            return try elementLocation(matrix)
        }
    }

    /// The matrix element that R0 (row) and R1 (column) point to.
    private func elementLocation(_ matrix: Int) throws -> Location {
        // The whole parts of R0 and R1 count, whatever their signs.
        guard let row = try number(registers[0]).integerMagnitude, let column = try number(registers[1]).integerMagnitude,
              row >= 1, column >= 1, row <= matrices[matrix].rows, column <= matrices[matrix].columns
        else { throw CalcError(code: 3) }
        return .element(matrix, row, column)
    }

    private func read(_ location: Location) -> Value {
        switch location {
        case .register(let number): registers[number]
        case .index: indexRegister
        case .element(let matrix, let row, let column): .number(matrices[matrix][row, column])
        }
    }

    private mutating func write(_ location: Location, _ value: Value) throws {
        switch location {
        case .register(let number): registers[number] = value
        case .index: indexRegister = value
        case .element(let matrix, let row, let column): matrices[matrix][row, column] = try number(value)
        }
    }

    private func read(_ register: Register) throws -> Value { read(try locate(register)) }

    private mutating func write(_ register: Register, _ value: Value) throws {
        try write(try locate(register), value)
    }

    /// After a matrix element is stored or recalled in User mode, R1 and then R0 step on
    /// to the next element. Returns true when they wrap round to the first.
    private mutating func stepElement(_ location: Location) -> Bool {
        guard case .element(let matrix, var row, var column) = location else { return false }
        column += 1
        if column > matrices[matrix].columns {
            column = 1
            row += 1
        }
        if row > matrices[matrix].rows { row = 1 }
        registers[0] = .number(DecimalFloat(row))
        registers[1] = .number(DecimalFloat(column))
        return row == 1 && column == 1
    }

    /// From the keyboard, the element's name, row and column show while the key is held,
    /// whatever is done with the element and even if that ends in an error.
    private mutating func showElement(_ location: Location, inProgram: Bool) {
        if !inProgram, case .element(let matrix, let row, let column) = location {
            transient = .element(matrix, row, column)
        }
    }

    private mutating func store(_ register: Register, _ arithmetic: Arithmetic?, user: Bool, inProgram: Bool) throws {
        let location = try locate(register)
        showElement(location, inProgram: inProgram)
        if let arithmetic {
            let result = try combine(arithmetic, number(read(location)), number(x))
            try write(location, .number(result))
            return
        }
        try write(location, x)
        if user, stepElement(location), inProgram { skipLine(true) }
    }

    private mutating func recall(_ register: Register, _ arithmetic: Arithmetic?, user: Bool, inProgram: Bool) throws {
        let location = try locate(register)
        showElement(location, inProgram: inProgram)
        if let arithmetic {
            // Recall arithmetic leaves LAST X as it was.
            x = .number(try combine(arithmetic, number(x), number(read(location))))
            return
        }
        push(read(location))
        if user, stepElement(location), inProgram { skipLine(true) }
    }

    /// Passes over the next line, as a test that fails does, from the keyboard as in a
    /// program. The end of memory counts as a line: a skip from the last line stops there,
    /// and a skip of the end of memory itself carries on from line 001.
    mutating func skipLine(_ inProgram: Bool) {
        if pc == 0 || pc > program.count {
            pc = program.isEmpty ? 0 : 1
        } else {
            pc += 1
            if !inProgram, pc > program.count { pc = 0 }
        }
    }

    /// DSE and ISG: steps the counter nnnnn.xxxyy by yy and reports whether the loop is over.
    private mutating func count(_ register: Register, by direction: Int, inProgram: Bool) throws -> Bool {
        let location = try locate(register)
        showElement(location, inProgram: inProgram)
        let control = try number(read(location))
        // The fraction keeps nine decimal places, cut off and not rounded.
        var fraction = control.magnitude.fractionalPart
        if fraction.exponent < 0 {
            let unit = -fraction.exponent >= 10 ? 0 : UInt64(DecimalFloat.pow10(-fraction.exponent))
            let kept = unit == 0 ? 0 : fraction.mantissa / unit * unit
            fraction = kept == 0 ? .zero : DecimalFloat(mantissa: kept, exponent: fraction.exponent)
        }
        let digits = (fraction.dd * DD(100_000)).truncated.hi
        let goal = Int(digits) / 100
        let stepSize = Int(digits) % 100 == 0 ? 1 : Int(digits) % 100
        // A number too large to count with is left as it is, and tested as it stands.
        guard let counter = control.integerValue else { return direction > 0 ? !control.negative : control.negative }
        let next = counter + direction * stepSize
        let whole = DecimalFloat(next)
        let value = next < 0 ? DecimalFloat.subtract(whole, fraction).value : DecimalFloat.add(whole, fraction).value
        try write(location, .number(value))
        return direction > 0 ? next > goal : next <= goal
    }
}
