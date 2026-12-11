// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import Foundation

/// The mathematics of the HP-15C as its firmware does it: thirteen-digit decimal
/// arithmetic, the digit-by-digit kernels built on it, and the functions that use them.
/// Everything here is integer arithmetic that follows the microcode step by step, so
/// the answers agree with the calculator in every digit.
enum Firmware {
    /// An Error display. `code` is the number shown.
    struct Failure: Error, Equatable {
        let code: Int

        /// Error 0: an improper mathematical operation.
        static let improperOperation = Failure(code: 0)
    }

    /// What a Complex-mode function leaves in X.
    struct ComplexResult: Equatable {
        var re: DecimalFloat
        var im: DecimalFloat
        /// Set when either part went past 9.999999999 × 10^99 and was held there.
        var overflow = false
        /// The number of the Error shown, if any. The parts are then X as it was.
        var error: Int?
    }

    /// The unit of angles.
    enum AngleMode {
        case degrees, radians, grads
    }

    /// A number as the firmware holds it part-way through a calculation: a sign, a
    /// thirteen-digit mantissa and a power of ten. A ten-digit number is the same with
    /// the last three digits zero. The sign and the exponent of a zero are kept as the
    /// firmware leaves them, because a few routines look at them.
    struct Number: Equatable {
        var negative = false
        /// Zero, or thirteen digits in 1_000_000_000_000...9_999_999_999_999.
        var mantissa: UInt64 = 0
        /// Power of ten of the leading mantissa digit.
        var exponent = 0

        static let zero = Number()
        static let one = Number(mantissa: tenTo12)
        static let minusOne = Number(negative: true, mantissa: tenTo12)
        static let two = Number(mantissa: 2 * tenTo12)
        static let four = Number(mantissa: 4 * tenTo12)
        static let half = Number(mantissa: 5 * tenTo12, exponent: -1)
        static let ninety = Number(mantissa: 9 * tenTo12, exponent: 1)
        /// Ninety with its exponent one lower, as the degree conversions use it.
        static let nine = Number(mantissa: 9 * tenTo12, exponent: -1)

        init(negative: Bool = false, mantissa: UInt64 = 0, exponent: Int = 0) {
            self.negative = negative
            self.mantissa = mantissa
            self.exponent = exponent
        }

        /// A ten-digit number, exactly.
        init(_ value: DecimalFloat) {
            guard !value.isZero else { return }
            negative = value.negative
            mantissa = value.mantissa * 1000
            exponent = value.exponent
        }

        var isZero: Bool { mantissa == 0 }

        /// The ten leading digits as a stored number. The last three digits are dropped,
        /// not rounded, and the exponent must already be in range.
        var decimalFloat: DecimalFloat {
            let digits = mantissa / 1000
            guard digits != 0 else { return .zero }
            return DecimalFloat(negative: negative, mantissa: digits, exponent: exponent)
        }

        /// The sign changed, even that of a zero.
        var signFlipped: Number {
            Number(negative: !negative, mantissa: mantissa, exponent: exponent)
        }

        /// The number with the opposite sign. Zero stays a plain zero.
        var negated: Number {
            isZero ? .zero : signFlipped
        }

        /// The sign cleared.
        var magnitude: Number {
            Number(negative: false, mantissa: mantissa, exponent: exponent)
        }

        /// The same digits and exponent with the sign given.
        func withSign(_ negative: Bool) -> Number {
            Number(negative: negative, mantissa: mantissa, exponent: exponent)
        }
    }

    static let tenTo12: UInt64 = 1_000_000_000_000
    static let tenTo13: UInt64 = 10_000_000_000_000
    static let tenTo14: UInt64 = 100_000_000_000_000

    /// Powers of ten that fit in 64 bits.
    static let powersOfTen: [UInt64] = (0..<19).reduce(into: [1]) { powers, _ in powers.append(powers.last! * 10) }

    /// `value` with its last `count` digits dropped.
    static func droppingDigits(_ value: UInt64, _ count: Int) -> UInt64 {
        count < powersOfTen.count ? value / powersOfTen[count] : 0
    }

    /// `a - b` in a fourteen-digit register, where a borrow off the top is lost.
    static func subtractIn14Digits(_ a: UInt64, _ b: UInt64) -> UInt64 {
        (a % tenTo14 + tenTo14 - b % tenTo14) % tenTo14
    }

    /// Division rounding toward minus infinity.
    static func floorDivide(_ a: Int, _ b: Int) -> Int {
        let quotient = a / b
        return a % b != 0 && (a < 0) != (b < 0) ? quotient - 1 : quotient
    }
}

// MARK: - Thirteen-digit arithmetic

extension Firmware.Number {
    private static let tenTo12 = Firmware.tenTo12
    private static let tenTo13 = Firmware.tenTo13

    /// Exponents live in a three-digit ten's complement field, so they wrap around
    /// outside -500...499.
    static func wrapExponent(_ exponent: Int) -> Int {
        let shifted = (exponent + 500) % 1000
        return (shifted < 0 ? shifted + 1000 : shifted) - 500
    }

    /// Turns the raw result of an operation, of up to fourteen digits, into a number
    /// of thirteen digits: one digit is dropped from the right if there are fourteen,
    /// and leading zeros are shifted out. A zero result keeps the exponent it has.
    static func normalized(negative: Bool, raw: UInt64, exponent: Int) -> Firmware.Number {
        var value = raw
        var exponent = exponent
        if value >= tenTo13 {
            value /= 10
            exponent += 1
        }
        if value == 0 {
            return Firmware.Number(negative: false, mantissa: 0, exponent: wrapExponent(exponent))
        }
        while value < tenTo12 {
            value *= 10
            exponent -= 1
        }
        return Firmware.Number(negative: negative, mantissa: value, exponent: wrapExponent(exponent))
    }

    /// Rounded half up to ten digits, the value every arithmetic routine also leaves
    /// for storing. The exponent is not checked.
    var roundedToTen: Firmware.Number {
        var digits = mantissa / 1000
        var exponent = exponent
        if mantissa % 1000 >= 500 {
            digits += 1
            if digits == 10_000_000_000 {
                digits = 1_000_000_000
                exponent += 1
            }
        }
        if digits == 0 { return .zero }
        return Firmware.Number(negative: negative, mantissa: digits * 1000, exponent: exponent)
    }

    /// The range check of a ten-digit result: past the largest number it becomes the
    /// largest number with `overflow` set, and too small to hold it becomes zero.
    func rangeChecked(overflow: inout Bool) -> Firmware.Number {
        if mantissa == 0 { return .zero }
        if exponent > 99 {
            overflow = true
            return Firmware.Number(negative: negative, mantissa: 9_999_999_999_000, exponent: 99)
        }
        if exponent < -99 { return .zero }
        return self
    }

    /// The sum. The smaller number is shifted right to line up with the larger one and
    /// loses the digits that fall off. When the signs differ the larger number first
    /// gains a fourteenth digit, and the smaller one is rounded away from zero as it
    /// is shifted.
    static func add(_ x: Firmware.Number, _ y: Firmware.Number) -> Firmware.Number {
        if x.mantissa == 0 { return normalized(negative: y.negative, raw: y.mantissa, exponent: y.exponent) }
        if y.mantissa == 0 { return normalized(negative: x.negative, raw: x.mantissa, exponent: x.exponent) }
        let small: Firmware.Number
        let big: Firmware.Number
        if y.exponent < x.exponent {
            (small, big) = (y, x)
        } else if x.exponent < y.exponent {
            (small, big) = (x, y)
        } else if x.mantissa < y.mantissa {
            (small, big) = (x, y)
        } else {
            (small, big) = (y, x)
        }
        var shift = big.exponent - small.exponent
        let exponent = big.exponent
        if small.negative == big.negative {
            let shifted = shift < 13 ? small.mantissa / Firmware.powersOfTen[shift] : 0
            return normalized(negative: big.negative, raw: big.mantissa + shifted, exponent: exponent)
        }
        if shift == 0 {
            return normalized(negative: big.negative, raw: big.mantissa - small.mantissa, exponent: exponent)
        }
        shift -= 1
        var taken: UInt64 = 0
        if shift < 13 {
            let divisor = Firmware.powersOfTen[shift]
            taken = (small.mantissa + divisor - 1) / divisor
        }
        return normalized(negative: big.negative, raw: 10 * big.mantissa - taken, exponent: exponent - 1)
    }

    /// The product before it is brought to thirteen digits. The firmware multiplies by
    /// one digit of `y` at a time, from the last, and drops a digit of the running
    /// total at every step, so the last digit can depend on the order of the operands.
    static func multiplyRaw(
        _ x: Firmware.Number, _ y: Firmware.Number
    ) -> (negative: Bool, raw: UInt64, exponent: Int) {
        var total: UInt64 = 0
        var multiplier = y.mantissa
        for _ in 0..<13 {
            total = total / 10 + x.mantissa * (multiplier % 10)
            multiplier /= 10
        }
        return (x.negative != y.negative, total, x.exponent + y.exponent)
    }

    /// The product, with `x` the multiplicand and `y` the multiplier.
    static func multiply(_ x: Firmware.Number, _ y: Firmware.Number) -> Firmware.Number {
        let product = multiplyRaw(x, y)
        return normalized(negative: product.negative, raw: product.raw, exponent: product.exponent)
    }

    /// Thirteen quotient digits of `a / b`, found a digit at a time. Each digit is the
    /// count of subtractions kept in one decimal digit, so only its last digit stays
    /// if the dividend is ten or more times the divisor.
    static func quotientDigits(_ a: UInt64, _ b: UInt64) -> UInt64 {
        var remainder = a
        var quotient: UInt64 = 0
        for _ in 0..<13 {
            quotient = quotient * 10 + remainder / b % 10
            remainder = remainder % b * 10
        }
        return quotient
    }

    /// The quotient, cut off after thirteen digits. A zero divisor is Error 0.
    static func divide(_ x: Firmware.Number, _ y: Firmware.Number) throws -> Firmware.Number {
        if y.mantissa == 0 { throw Firmware.Failure.improperOperation }
        var dividend = x.mantissa
        var exponent = x.exponent - y.exponent
        if dividend < y.mantissa {
            dividend *= 10
            exponent -= 1
        }
        return normalized(
            negative: x.negative != y.negative, raw: quotientDigits(dividend, y.mantissa), exponent: exponent)
    }

    /// Twice the number, dropping the digit that falls off the end.
    var doubled: Firmware.Number {
        var result = self
        result.mantissa *= 2
        if result.mantissa >= Self.tenTo13 {
            result.mantissa /= 10
            result.exponent += 1
        }
        return result
    }
}

// MARK: - Exponential

extension Firmware {
    /// ln 10.
    static let ln10: UInt64 = 2_302_585_092_994
    /// ln(1 + 10^-j) × 10^(13 + j) for j = 0...6.
    static let lnOnePlusPowers: [UInt64] = [
        6_931_471_805_600, 9_531_017_980_433, 9_950_330_853_168, 9_995_003_330_835,
        9_999_500_033_331, 9_999_950_000_333, 9_999_995_000_003,
    ]

    /// Turns a small remainder r, with mantissa `a` and exponent `exponent`, into
    /// r / (1 - r/2). It is left alone when r/2 is too small to change 1 in its
    /// thirteenth digit.
    static func secondOrder(_ a: UInt64, _ exponent: Int) -> (mantissa: UInt64, exponent: Int) {
        let half = droppingDigits(5 * a, -exponent)
        guard half != 0 else { return (a, exponent) }
        let divisor = tenTo13 - half
        var a = a
        var exponent = exponent + 1
        if a < divisor {
            a *= 10
            exponent -= 1
        }
        return (Number.quotientDigits(a, divisor), exponent)
    }

    /// e^x for a thirteen-digit x. The exponent of the result is not range-checked:
    /// past the range of the machine the result is 9.999999999999 with exponent 199
    /// or -200.
    static func exponential(_ x: Number) throws -> Number {
        try exponentialPair(x, minusOne: false).power
    }

    /// e^x together with e^x - 1 kept accurate for small x.
    static func exponentialAndMinusOne(_ x: Number) throws -> (power: Number, powerMinusOne: Number) {
        try exponentialPair(x, minusOne: true)
    }

    /// The body of e^x. The argument is split into a multiple of ln 10, counts of
    /// ln(1 + 10^-j) for j = 0...6 and a small remainder; the result is then built up
    /// by multiplying by (1 + 10^-j) that many times, which takes only shifts and
    /// adds. With `minusOne` the remainder gets a second-order correction, and
    /// e^x - 1 is returned as well.
    private static func exponentialPair(_ x: Number, minusOne: Bool) throws -> (power: Number, powerMinusOne: Number) {
        let negative = x.negative
        var a = x.mantissa
        var e = x.exponent
        var counts = [Int](repeating: 0, count: 7)
        var tens = 0
        // A fourteen-digit argument is cut to thirteen digits when it is below 1.
        while e < 0 && a >= tenTo13 {
            a /= 10
            e += 1
        }
        var j: Int
        var cx: Int
        if e >= 0 {
            // The whole part of x / ln 10, a digit for each step of the exponent.
            while true {
                while a >= ln10 {
                    a -= ln10
                    tens += 1
                }
                a *= 10
                e -= 1
                if e < 0 { break }
                tens *= 10
                if tens >= 1000 { return exponentialOverflow(negative) }
            }
            if tens >= 200 { return exponentialOverflow(negative) }
            j = 0
            cx = -1
        } else {
            cx = e
            j = -e - 1
        }
        // Pseudo-division: x is the sum of counts[j] × ln(1 + 10^-j) and a remainder.
        if j <= 6 {
            while true {
                while a >= lnOnePlusPowers[j] {
                    a -= lnOnePlusPowers[j]
                    counts[j] += 1
                }
                if j == 6 { break }
                a *= 10
                cx -= 1
                j += 1
            }
        }
        if minusOne {
            (a, cx) = secondOrder(a, cx)
        }
        // Pseudo-multiplication: a holds (y - 1) × 10^(13 + j).
        j = 6
        while true {
            if tens == 0 && counts.allSatisfy({ $0 == 0 }) {
                return try exponentialNearOne(negative: negative, a: a, exponent: cx)
            }
            while counts[j] > 0 {
                counts[j] -= 1
                a = (a + a / powersOfTen[j] + tenTo13) % tenTo14
            }
            cx += 1
            a /= 10
            j -= 1
            if j < 0 { break }
        }
        var y = Number(mantissa: a + tenTo12, exponent: tens)
        if negative {
            y = try Number.divide(.one, y)
        }
        return (y, Number.add(y, .minusOne))
    }

    /// The result of e^x when it is out of range.
    private static func exponentialOverflow(_ negative: Bool) -> (power: Number, powerMinusOne: Number) {
        let y = Number(mantissa: tenTo13 - 1, exponent: negative ? -200 : 199)
        return (y, Number.add(y, .minusOne))
    }

    /// The end of e^x when the result is 1 + v with v = e^|x| - 1 small. For a negative
    /// x, v becomes -v / (1 + v), or just -v when 1 + v would not differ from 1.
    private static func exponentialNearOne(
        negative: Bool, a: UInt64, exponent: Int
    ) throws -> (power: Number, powerMinusOne: Number) {
        var v = Number(mantissa: a, exponent: exponent)
        if negative {
            let shifted = droppingDigits(a, -exponent)
            if shifted != 0 {
                let divisor = shifted + tenTo12
                var a = a
                var e = exponent
                if a < divisor {
                    a *= 10
                    e -= 1
                }
                v = Number(negative: true, mantissa: Number.quotientDigits(a, divisor), exponent: e)
            } else {
                v = Number(negative: true, mantissa: a, exponent: exponent)
            }
        }
        return (Number.add(v, .one), v)
    }

    /// e^(u × v), using all fourteen digits of the product when it has them.
    static func exponentialOfProduct(_ u: Number, _ v: Number) throws -> Number {
        let product = Number.multiplyRaw(u, v)
        if product.raw >= tenTo13 {
            return try exponential(
                Number(negative: product.negative, mantissa: product.raw, exponent: product.exponent))
        }
        return try exponential(
            Number.normalized(negative: product.negative, raw: product.raw, exponent: product.exponent))
    }

    /// y^x for a thirteen-digit y that is not negative, as e^(x ln y). The exponent of
    /// the result is not range-checked. Zero to a power that is not positive is Error 0.
    static func power(_ y: Number, _ x: Number) throws -> Number {
        if y.mantissa == 0 {
            if x.mantissa == 0 || x.negative { throw Failure.improperOperation }
            return .zero
        }
        return try exponentialOfProduct(naturalLog(y), x)
    }
}

// MARK: - Square root

extension Firmware {
    /// The square root to thirteen digits, a digit at a time: the trial value is
    /// subtracted from five times the number for as long as it fits, growing by one in
    /// the digit being found each time. A negative number is Error 0.
    static func squareRoot(_ x: Number) throws -> Number {
        if x.negative && x.mantissa != 0 { throw Failure.improperOperation }
        if x.mantissa == 0 { return .zero }
        var a = 5 * x.mantissa
        if x.exponent % 2 == 0 { a /= 10 }
        var c = 5 * powersOfTen[11]
        var place = 12
        while true {
            while a >= c {
                a -= c
                c += powersOfTen[place]
            }
            a *= 10
            if place == 0 { break }
            // The trailing 5 of the trial value moves one place right, and is lost at the end.
            let unit = powersOfTen[place]
            c = c / unit * unit + c % unit / 10
            place -= 1
        }
        return Number(mantissa: c, exponent: floorDivide(x.exponent, 2))
    }
}

// MARK: - Natural logarithm

extension Firmware {
    /// ln x for a thirteen-digit x. Zero or a negative number is Error 0.
    static func naturalLog(_ x: Number) throws -> Number {
        let m = x.mantissa
        let e = x.exponent
        if x.negative || m == 0 { throw Failure.improperOperation }
        if e != 0 {
            // ln x = e ln 10 + ln m: the mantissa is driven up to 10.
            return logSeries(tenTo13 - m, firstStep: 0, tens: e < 0 ? -e - 1 : e, negative: e < 0)
        }
        var a = m - tenTo12
        if a == 0 { return .zero }
        // 1 <= x < 10: ln x = -ln(1 - u) with u = (x - 1) / x.
        var ux = 0
        while a < tenTo12 {
            a *= 10
            ux -= 1
        }
        if a < m {
            a *= 10
            ux -= 1
        }
        return logOfComplement(Number.quotientDigits(a, m), ux, negative: false)
    }

    /// ln(1 + x) for a thirteen-digit x, accurate when x is small.
    static func naturalLogOnePlus(_ x: Number) throws -> Number {
        var m = x.mantissa
        var e = x.exponent
        if e >= -1 { return try naturalLog(Number.add(x, .one)) }
        if x.negative { return logOfComplement(m, e, negative: true) }
        let shifted = droppingDigits(m, -e)
        if shifted != 0 {
            // u = x / (1 + x).
            let divisor = shifted + tenTo12
            if m < divisor {
                m *= 10
                e -= 1
            }
            m = Number.quotientDigits(m, divisor)
        }
        return logOfComplement(m, e, negative: false)
    }

    /// -ln(1 - u) for u with mantissa `a` and exponent `ux`, which is below zero; the
    /// result is negated if `negative`.
    private static func logOfComplement(_ a: UInt64, _ ux: Int, negative: Bool) -> Number {
        if ux <= -8 {
            let (mantissa, exponent) = secondOrder(a, ux)
            return Number.normalized(negative: negative, raw: mantissa, exponent: exponent)
        }
        return logSeries(a, firstStep: -ux - 1, tens: 0, negative: negative)
    }

    /// The body of the logarithm. `start` is the distance of the mantissa from 10, or
    /// of 1 - u from 1, times 10^firstStep. It is multiplied by (1 + 10^-j) for as long
    /// as the distance stays positive, and the logarithms of those factors are then
    /// added up. `tens` is the number of times ln 10 is to be added.
    private static func logSeries(_ start: UInt64, firstStep: Int, tens: Int, negative: Bool) -> Number {
        var a = start
        var tens = tens
        var counts = [UInt64](repeating: 0, count: 7)
        var j = firstStep
        while j < 7 {
            while true {
                let next = a + a / powersOfTen[j]
                if next < tenTo13 { break }
                a = next - tenTo13
                counts[j] += 1
            }
            a *= 10
            j += 1
        }
        var cx = -7
        a /= 10
        if tens == 0 {
            (a, cx) = secondOrder(a, cx)
        }
        j = 6
        while true {
            a += counts[j] * lnOnePlusPowers[j]
            counts[j] = 0
            cx += 1
            if tens == 0 && counts.allSatisfy({ $0 == 0 }) { break }
            if j == 0 {
                // Round to thirteen digits and bring in the exponent, a decimal digit at a time.
                a = (a + a % 10) / 10
                if !negative {
                    a = subtractIn14Digits(ln10, a)
                }
                while true {
                    a += UInt64(tens % 10) * ln10
                    tens /= 10
                    cx += 1
                    if tens == 0 { break }
                    a /= 10
                }
                break
            }
            j -= 1
            a /= 10
        }
        if a >= tenTo13 {
            a /= 10
        } else {
            cx -= 1
        }
        return Number.normalized(negative: negative, raw: a, exponent: cx)
    }
}

// MARK: - Trigonometry

extension Firmware {
    /// π/4.
    static let quarterPi: UInt64 = 7_853_981_633_975
    /// π/2, 1.570796326795.
    static let halfPi: UInt64 = 2 * quarterPi / 10
    /// 2π, 6.283185307180.
    static let twoPi: UInt64 = 8 * quarterPi / 10
    static let halfPiNumber = Number(mantissa: halfPi)
    /// π as twice the mantissa of π/2.
    static let piNumber = Number(mantissa: 2 * halfPi)
    /// atan(10^-j) × 10^(13 + j) for j = 1...6. There is no entry for j = 0.
    static let arcTangentOfPowers: [UInt64] = [
        0, 9_966_865_249_116, 9_999_666_686_665, 9_999_996_666_669,
        9_999_999_966_667, 9_999_999_999_667, 9_999_999_999_997,
    ]

    /// The status bits the trigonometric routines are entered with.
    struct TrigStatus: OptionSet {
        let rawValue: Int

        /// The angle is in radians.
        static let radians = TrigStatus(rawValue: 1 << 4)
        /// Without `radians`, the angle is in grads. With neither, it is in degrees.
        static let grads = TrigStatus(rawValue: 1 << 5)
        /// The result is to be negative.
        static let negate = TrigStatus(rawValue: 1 << 6)
        /// A quarter turn is to be added to the result.
        static let addQuarterTurn = TrigStatus(rawValue: 1 << 7)
        /// The result is to be taken from a quarter turn.
        static let complement = TrigStatus(rawValue: 1 << 10)
        /// The arc sine is wanted, not the arc tangent.
        static let arcSine = TrigStatus(rawValue: 1 << 12)
        /// Status bit 13, which changes how a negative argument is treated.
        static let bit13 = TrigStatus(rawValue: 1 << 13)

        /// The bits that give the unit of angles.
        init(_ mode: AngleMode) {
            switch mode {
            case .degrees: self = []
            case .radians: self = [.radians, .grads]
            case .grads: self = [.grads]
            }
        }

        init(rawValue: Int) {
            self.rawValue = rawValue
        }
    }

    /// The cosine and sine of a thirteen-digit angle in radians or in degrees.
    static func cosineAndSine(_ x: Number, degrees: Bool = false) throws -> (cosine: Number, sine: Number) {
        let parts = try rectangular(angle: x, radius: nil, mode: degrees ? .degrees : .radians)
        return (parts.first, parts.second)
    }

    /// The quadrant bookkeeping of an angle while it is being reduced.
    struct Quadrant {
        /// The result, or the first of two results, is to be negative.
        var negate = false
        /// The second of two results is to be negative.
        var negateSecond = false
        /// The complement of the angle is in use: sine and cosine change places.
        var exchange = false
        /// Two results are wanted, or one whose sign follows the sine and cosine.
        /// Without it the function has a period of half a turn, like the tangent.
        var twoSigns = true

        /// One quarter turn has been taken off the angle.
        mutating func quarterTurn() {
            if !exchange {
                exchange = true
                negate.toggle()
            } else {
                exchange = false
                if twoSigns {
                    negateSecond.toggle()
                } else {
                    negate.toggle()
                }
            }
        }
    }

    /// The magnitude of an angle, given as a mantissa and an exponent in the unit of
    /// `mode`, reduced to between 0 and π/4 radians. It is taken modulo a full turn,
    /// exactly, a digit at a time; then quarter turns are taken off, each one noted
    /// in `quadrant`; and above an eighth of a turn the complement is used.
    static func reducedAngle(
        mantissa: UInt64, exponent: Int, mode: AngleMode, quadrant: inout Quadrant
    ) throws -> Number {
        var a = mantissa
        var e = exponent
        let full: UInt64
        let quarter: UInt64
        let eighth: UInt64
        let turns: Int
        let radians = mode == .radians
        if radians {
            (full, quarter, eighth) = (twoPi, halfPi, quarterPi)
            turns = e >= 0 ? e + 1 : 0
        } else {
            // Grads become degrees by taking off a tenth.
            if mode == .grads { a -= a / 10 }
            // The mantissa of 360 is 3.6 here; the reduced angle is degrees / 100.
            (full, quarter, eighth) = (3_600_000_000_000, 9_000_000_000_000, 4_500_000_000_000)
            if e >= 2 {
                turns = e - 1
            } else if e == 1 {
                a /= 10
                turns = 1
            } else {
                turns = 0
                e -= 2
            }
        }
        let fold: Bool
        if turns > 0 {
            for _ in 0..<turns {
                a %= full
                a *= 10
            }
            if radians { a /= 10 }
            while a >= quarter {
                a -= quarter
                quadrant.quarterTurn()
            }
            if radians { a *= 10 }
            e = -1
            fold = true
        } else {
            fold = radians && e == -1
        }
        // Above an eighth of a turn the complement is used and the parts change places.
        if fold && a >= eighth {
            a = 2 * eighth - a
            quadrant.exchange.toggle()
        }
        var theta = Number.normalized(negative: false, raw: a, exponent: e)
        if !radians {
            theta = Number.multiply(try Number.divide(theta, .nine), halfPiNumber)
        }
        return theta
    }

    /// r cos(angle) and r sin(angle) to thirteen digits; r is left out when `radius`
    /// is nil. The angle is reduced to an eighth of a turn, noting the quadrant, and
    /// the two parts are made from the tangent t of what is left, as r / sqrt(1 + t²)
    /// and t times that.
    static func rectangular(
        angle: Number, radius: Number?, mode: AngleMode
    ) throws -> (first: Number, second: Number) {
        var quadrant = Quadrant()
        quadrant.negateSecond = angle.negative
        let theta = try reducedAngle(
            mantissa: angle.mantissa, exponent: angle.exponent, mode: mode, quadrant: &quadrant)
        let tangent = try reducedTangent(theta)
        // A tangent below the range of the machine counts as zero under the root.
        let squared = tangent.exponent < -99 ? Number.zero : Number.multiply(tangent, tangent)
        let secant = try squareRoot(Number.add(squared, .one))
        var first = try Number.divide(radius ?? .one, secant)
        var second = Number.multiply(first, tangent)
        if quadrant.exchange { swap(&first, &second) }
        if quadrant.negateSecond { second = second.signFlipped }
        if quadrant.negate { first = first.signFlipped }
        return (first, second)
    }

    /// The two parts of the vector whose slope is the tangent of a reduced angle
    /// with mantissa `mantissa` and exponent `exponent`, which is from -7 to -1. The
    /// angle is split into counts of atan(10^-j) and a remainder, and a vector is
    /// turned back through those angles with shifts and adds. The tangent is then
    /// `sine` / `cosine` × 10^-j, where `cosine` already has the 1 taken off that the
    /// firmware removes from its top digit.
    private static func tangentParts(
        mantissa: UInt64, exponent: Int
    ) -> (sine: UInt64, cosine: UInt64, j: Int) {
        var a = mantissa
        // Pseudo-division by atan(10^-j).
        var first: Int
        if exponent == -1 {
            first = 1
            a *= 10
        } else {
            first = -exponent - 1
        }
        var counts = [Int](repeating: 0, count: 7)
        while first < 7 {
            while a >= arcTangentOfPowers[first] {
                a -= arcTangentOfPowers[first]
                counts[first] += 1
            }
            a *= 10
            first += 1
        }
        // Pseudo-multiplication: xx is the sine part times 10^j, yy the cosine part.
        var xx = a / 100
        var yy = tenTo12
        var j = 6
        while true {
            while counts[j] > 0 {
                counts[j] -= 1
                (xx, yy) = (xx + yy, subtractIn14Digits(yy, xx / powersOfTen[2 * j]))
            }
            if counts[..<j].allSatisfy({ $0 == 0 }) { break }
            j -= 1
            xx /= 10
        }
        return (xx, subtractIn14Digits(yy, 1), j)
    }

    /// The tangent of a reduced angle, from 0 to π/4, to thirteen digits. A very
    /// small angle is its own tangent.
    static func reducedTangent(_ theta: Number) throws -> Number {
        let e = theta.exponent
        if theta.mantissa == 0 || e <= -8 || e >= 0 { return theta }
        var (xx, divisor, j) = tangentParts(mantissa: theta.mantissa, exponent: e)
        if divisor < 1000 { throw Failure.improperOperation }
        var exponent = -j
        if xx < divisor {
            xx *= 10
            exponent -= 1
        }
        return Number(mantissa: Number.quotientDigits(xx, divisor), exponent: exponent)
    }

    /// What the cotangent of a zero angle comes to: a number past the range of the machine.
    static let infiniteTangent = Number(mantissa: 9_999_999_999_100, exponent: 100)

    /// The cotangent of a reduced angle, from 0 to π/4. A very small angle gives its
    /// reciprocal, and a zero angle a number past the range of the machine.
    static func reducedCotangent(_ theta: Number) throws -> Number {
        if theta.mantissa == 0 { return infiniteTangent }
        if theta.exponent <= -8 { return try Number.divide(.one, theta) }
        var (divisor, dividend, exponent) = tangentParts(mantissa: theta.mantissa, exponent: theta.exponent)
        if divisor / 1000 == 0 { return infiniteTangent }
        if dividend < divisor {
            dividend *= 10
            exponent -= 1
        }
        let quotient = UInt128(dividend) * UInt128(tenTo12) / UInt128(divisor)
        return Number(mantissa: UInt64(clamping: quotient), exponent: exponent)
    }

    /// The arc tangent as the argument of a complex number needs it. `ratio` is
    /// |im / re|; the result is negative with `negate`, and `addQuarterTurn` and
    /// `complement` are both set when the real part is negative.
    static func arcTangent(
        _ ratio: Number, negate: Bool, addQuarterTurn: Bool, complement: Bool, degrees: Bool
    ) throws -> Number {
        var status: TrigStatus = degrees ? [] : [.radians, .grads]
        if negate { status.insert(.negate) }
        if addQuarterTurn { status.insert(.addQuarterTurn) }
        if complement { status.insert(.complement) }
        return try arcTangent(ratio, status: status)
    }

    /// The arc tangent, or with `.arcSine` the arc sine, of the magnitude of a
    /// thirteen-digit number, in the unit and with the fix-ups the status bits ask
    /// for. `signInC` is the sign of the argument as the caller left it, for the entry
    /// point that sets the fix-up bits from it.
    ///
    /// An argument above 1 is replaced by its reciprocal and the result taken from a
    /// quarter turn. A vector is turned toward the axis through atan(10^-j), counting
    /// the turns, and the angle is the sum of those angles and of what is left.
    static func arcTangent(_ t: Number, status: TrigStatus, signInC: Bool = false) throws -> Number {
        var status = status
        if signInC {
            status.insert(.negate)
            if status.contains(.bit13) && status.contains(.complement) {
                status.remove(.complement)
                status.remove(.negate)
                status.insert(.addQuarterTurn)
            }
        }
        var a = t.mantissa
        var e = t.exponent
        var theta: Number?
        if a == 0 {
            theta = .zero
        } else if e < 0 {
            if status.contains(.arcSine) {
                // asin x = atan(x / sqrt((1 - x)(1 + x))).
                let product = Number.multiply(Number.add(t, .minusOne), Number.add(t, .one))
                var ratio = try Number.divide(t.magnitude, squareRoot(product.magnitude))
                if ratio.exponent >= 0 {
                    ratio = try Number.divide(.one, ratio)
                    status.formSymmetricDifference(.complement)
                    if ratio.exponent == 0 { theta = Number(mantissa: quarterPi, exponent: -1) }
                }
                (a, e) = (ratio.mantissa, ratio.exponent)
            }
        } else if e == 0 && a == tenTo12 {
            if status.contains(.arcSine) {
                status.formSymmetricDifference(.complement)
                theta = .zero
            } else {
                theta = Number(mantissa: quarterPi, exponent: -1)
            }
        } else {
            if status.contains(.arcSine) { throw Failure.improperOperation }
            // atan x = π/2 - atan(1/x).
            let reciprocal = try Number.divide(.one, Number(mantissa: a, exponent: e))
            status.formSymmetricDifference(.complement)
            if reciprocal.exponent == 0 { theta = Number(mantissa: quarterPi, exponent: -1) }
            (a, e) = (reciprocal.mantissa, reciprocal.exponent)
        }
        var result: Number
        if let theta {
            result = theta
        } else if e <= -7 {
            // A very small number is its own arc tangent.
            result = Number(mantissa: a, exponent: e)
        } else {
            // Vectoring: yy is the sine part times 10^i, xc the cosine part.
            var counts = [UInt64](repeating: 0, count: 7)
            var yy = a
            var xc = tenTo12
            var i = -e
            while i < 7 {
                while yy >= xc {
                    (yy, xc) = (yy - xc, xc + yy / powersOfTen[2 * i])
                    counts[i] += 1
                }
                yy *= 10
                i += 1
            }
            var sum = Number.quotientDigits(yy, xc)
            i = 6
            while true {
                sum = (sum + counts[i] * arcTangentOfPowers[i]) / 10
                counts[i] = 0
                if counts.allSatisfy({ $0 == 0 }) { break }
                i -= 1
            }
            result = Number.normalized(negative: false, raw: sum, exponent: -i)
        }
        if status.contains(.complement) {
            result = Number.add(result.signFlipped, halfPiNumber)
        }
        if status.contains(.addQuarterTurn) {
            result = Number.add(result, halfPiNumber)
        }
        if !status.contains(.radians) {
            // A quarter turn is 100 grads, and nine tenths of that in degrees.
            result = try Number.divide(
                Number(negative: result.negative, mantissa: result.mantissa, exponent: result.exponent + 2),
                halfPiNumber)
            if !status.contains(.grads) {
                result = Number.multiply(result, .nine)
            }
        }
        if status.contains(.negate) {
            result.negative = true
        }
        return result
    }

    /// The angle of x + iy, for thirteen-digit parts, in the unit the status bits give.
    static func argument(_ x: Number, _ y: Number, status: TrigStatus) throws -> Number {
        var status = status.subtracting([.negate, .addQuarterTurn, .complement])
        if x.mantissa < 1000 {
            if y.mantissa < 1000 { return .zero }
            if status.contains(.radians) { return Number(negative: y.negative, mantissa: halfPi) }
            if status.contains(.grads) { return Number(negative: y.negative, mantissa: tenTo12, exponent: 2) }
            return Number.ninety.withSign(y.negative)
        }
        if x.negative { status.formUnion([.addQuarterTurn, .complement]) }
        let ratio = try Number.divide(y, x.magnitude)
        if ratio.negative { status.insert(.negate) }
        status.insert(.bit13)
        return try arcTangent(ratio, status: status)
    }
}

// MARK: - Complex results

extension Firmware {
    /// Both parts are range-checked, and either overflowing sets the flag.
    static func complexResult(_ re: Number, _ im: Number) -> ComplexResult {
        var overflow = false
        let imaginary = im.rangeChecked(overflow: &overflow)
        let real = re.rangeChecked(overflow: &overflow)
        return ComplexResult(re: real.decimalFloat, im: imaginary.decimalFloat, overflow: overflow, error: nil)
    }

    /// Runs a function of X. An Error leaves X as it was.
    private static func guarded(
        _ xRe: DecimalFloat, _ xIm: DecimalFloat, _ body: (Number, Number) throws -> (Number, Number)
    ) -> ComplexResult {
        do {
            let (re, im) = try body(Number(xRe), Number(xIm))
            return complexResult(re, im)
        } catch let failure as Failure {
            return ComplexResult(re: xRe, im: xIm, overflow: false, error: failure.code)
        } catch {
            return ComplexResult(re: xRe, im: xIm, overflow: false, error: 0)
        }
    }

    /// (u + iv)(a + ib) with thirteen-digit parts.
    static func complexProduct(_ u: Number, _ v: Number, _ a: Number, _ b: Number) -> (re: Number, im: Number) {
        let re = Number.add(Number.multiply(u, a), Number.multiply(v, b.signFlipped))
        let im = Number.add(Number.multiply(u, b), Number.multiply(v, a))
        return (re, im)
    }

    /// a² + b², with the square of b the first operand of the addition.
    static func sumOfSquares(_ a: Number, _ b: Number) -> Number {
        Number.add(Number.multiply(b, b), Number.multiply(a, a))
    }

    /// sqrt(a² + b²) to thirteen digits.
    static func modulus(_ a: Number, _ b: Number) throws -> Number {
        try squareRoot(sumOfSquares(a, b))
    }

    /// ln|z| and arg z to thirteen digits for a ten-digit z = re + i im. Below 0.7 in
    /// the real part it is half the logarithm of re² + im²; otherwise half of
    /// ln(1 + u) with u = (re + 1)(re - 1) + im², which keeps its accuracy near 1.
    static func logModulusAndArgument(
        _ re: Number, _ im: Number, status: TrigStatus
    ) throws -> (logModulus: Number, argument: Number) {
        let threshold = Number(negative: true, mantissa: 6_999_999_999_000, exponent: -1)
        let logOfSquare: Number
        if Number.add(threshold, re.magnitude).negative {
            logOfSquare = try naturalLog(sumOfSquares(im, re))
        } else {
            let u = Number.add(
                Number.multiply(Number.add(re, .one), Number.add(re, .minusOne)), Number.multiply(im, im))
            logOfSquare = try naturalLogOnePlus(u)
        }
        let angle = try argument(re, im, status: status)
        return (Number.multiply(logOfSquare, .half), angle)
    }
}

// MARK: - Complex exponentials and powers

extension Firmware {
    /// e^u (cos v + i sin v) for thirteen-digit u and v, both parts rounded to ten digits.
    private static func exponentialPolar(_ u: Number, _ v: Number) throws -> (Number, Number) {
        let size = try exponential(u)
        let (cosine, sine) = try cosineAndSine(v)
        return (Number.multiply(size, cosine).roundedToTen, Number.multiply(sine, size).roundedToTen)
    }

    /// e^z.
    static func complexExp(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { x, y in try exponentialPolar(x, y) }
    }

    /// 10^z, as e^(z ln 10). With a zero imaginary part the real routine is used.
    static func complexTenToX(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { x, y in
            let ln10Number = Number(mantissa: ln10)
            if y.mantissa == 0 {
                return (try exponentialOfProduct(ln10Number, x).roundedToTen, .zero)
            }
            let product = complexProduct(ln10Number, .zero, x, y)
            return try exponentialPolar(product.re, product.im)
        }
    }

    /// y^x for complex y and x.
    static func complexPower(
        yRe: DecimalFloat, yIm: DecimalFloat, xRe: DecimalFloat, xIm: DecimalFloat
    ) -> ComplexResult {
        guarded(xRe, xIm) { xre, xim in
            let yre = Number(yRe)
            let yim = Number(yIm)
            if (yre.mantissa != 0 || yim.mantissa != 0) && xim.mantissa != 0 {
                // A complex exponent: e^(x ln y), with angles in radians.
                let log = try logModulusAndArgument(yre, yim, status: TrigStatus(.radians))
                let product = complexProduct(log.logModulus, log.argument, xre, xim)
                return try exponentialPolar(product.re, product.im)
            }
            if yim.mantissa != 0 {
                // A complex base and a real exponent: the same with the angle kept in degrees.
                let log = try logModulusAndArgument(yre, yim, status: TrigStatus(.degrees))
                let product = complexProduct(log.logModulus, log.argument, xre, xim)
                let size = try exponential(product.re)
                let (cosine, sine) = try cosineAndSine(product.im, degrees: true)
                return (Number.multiply(size, cosine).roundedToTen, Number.multiply(sine, size).roundedToTen)
            }
            // A real base, zero included; the imaginary part of the exponent is then ignored.
            let angle = try argument(yre, yim, status: TrigStatus(.degrees))
            let size = try power(yre.magnitude, xre)
            let (cosine, sine) = try cosineAndSine(Number.multiply(xre, angle), degrees: true)
            return (Number.multiply(size, cosine).roundedToTen, Number.multiply(size, sine).roundedToTen)
        }
    }
}

// MARK: - Complex trigonometric and hyperbolic functions

extension Firmware {
    /// sinh y and cosh y to thirteen digits for a ten-digit y. The sine comes from
    /// e^|y| - 1 = w as (w + w / (w + 1)) / 2, and the cosine from it as sqrt(1 + sinh²).
    private static func sinhAndCosh(_ y: Number) throws -> (sinh: Number, cosh: Number) {
        var sinh = y
        if y.mantissa != 0 && y.exponent > -8 {
            let (power, powerMinusOne) = try exponentialAndMinusOne(y.magnitude)
            let sum = Number.add(powerMinusOne, try Number.divide(powerMinusOne, power))
            sinh = Number.multiply(sum, .half).withSign(y.negative)
        }
        return (sinh, try hypotenuseWithOne(sinh))
    }

    /// sqrt(1 + v²), or |v| when v is beyond the range of the machine.
    private static func hypotenuseWithOne(_ v: Number) throws -> Number {
        if v.mantissa / 1000 != 0 && v.exponent > 99 { return v.magnitude }
        if v.mantissa / 1000 != 0 && v.exponent < -99 { return .one }
        return try squareRoot(Number.add(Number.multiply(v, v), .one))
    }

    /// sin(x + iy) for ten-digit x and y, the parts rounded but not range-checked.
    private static func sine(_ x: Number, _ y: Number) throws -> (Number, Number) {
        let (sinh, cosh) = try sinhAndCosh(y)
        let (cosine, sine) = try cosineAndSine(x)
        return (Number.multiply(sine, cosh).roundedToTen, Number.multiply(cosine, sinh).roundedToTen)
    }

    /// cos(x + iy).
    private static func cosine(_ x: Number, _ y: Number) throws -> (Number, Number) {
        let (sinh, cosh) = try sinhAndCosh(y)
        let (cosine, sine) = try cosineAndSine(x)
        return (Number.multiply(cosine, cosh).roundedToTen, Number.multiply(sinh, sine).roundedToTen.signFlipped)
    }

    /// tan(x + iy).
    private static func tangent(_ x: Number, _ y: Number) throws -> (Number, Number) {
        let (sinh, cosh) = try sinhAndCosh(y)
        let (cosine, sine) = try cosineAndSine(x)
        let p = Number.multiply(cosine, sine)
        let q = Number.multiply(sinh, cosh)
        let d = Number.add(Number.multiply(sinh, sinh), Number.multiply(cosine, cosine))
        return (try Number.divide(p, d).roundedToTen, try Number.divide(q, d).roundedToTen)
    }

    static func complexSin(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { x, y in try sine(x, y) }
    }

    static func complexCos(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { x, y in try cosine(x, y) }
    }

    static func complexTan(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { x, y in try tangent(x, y) }
    }

    /// The hyperbolic functions work on iz = -im + i re; sinh and tanh then multiply by -i.
    static func complexSinh(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { x, y in
            let (real, imaginary) = try sine(y.signFlipped, x)
            return (imaginary, real.signFlipped)
        }
    }

    static func complexCosh(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { x, y in try cosine(y.signFlipped, x) }
    }

    static func complexTanh(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { x, y in
            let (real, imaginary) = try tangent(y.signFlipped, x)
            return (imaginary, real.signFlipped)
        }
    }
}

// MARK: - Complex arithmetic and roots

extension Firmware {
    /// y + x.
    static func complexAdd(
        yRe: DecimalFloat, yIm: DecimalFloat, xRe: DecimalFloat, xIm: DecimalFloat
    ) -> ComplexResult {
        guarded(xRe, xIm) { xre, xim in
            (Number.add(xre, Number(yRe)).roundedToTen, Number.add(xim, Number(yIm)).roundedToTen)
        }
    }

    /// y - x, as (-x) + y.
    static func complexSubtract(
        yRe: DecimalFloat, yIm: DecimalFloat, xRe: DecimalFloat, xIm: DecimalFloat
    ) -> ComplexResult {
        guarded(xRe, xIm) { xre, xim in
            (Number.add(xre.negated, Number(yRe)).roundedToTen, Number.add(xim.negated, Number(yIm)).roundedToTen)
        }
    }

    /// y × x.
    static func complexMultiply(
        yRe: DecimalFloat, yIm: DecimalFloat, xRe: DecimalFloat, xIm: DecimalFloat
    ) -> ComplexResult {
        guarded(xRe, xIm) { xre, xim in
            let product = complexProduct(xre, xim, Number(yRe), Number(yIm))
            return (product.re.roundedToTen, product.im.roundedToTen)
        }
    }

    /// x².
    static func complexSquare(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { x, y in
            let product = complexProduct(x, y, x, y)
            return (product.re.roundedToTen, product.im.roundedToTen)
        }
    }

    /// y / x, as y times the conjugate of x over |x|². A zero divisor is Error 0.
    static func complexDivide(
        yRe: DecimalFloat, yIm: DecimalFloat, xRe: DecimalFloat, xIm: DecimalFloat
    ) -> ComplexResult {
        guarded(xRe, xIm) { a, b in
            if Number.add(b.magnitude, a.magnitude).mantissa == 0 { throw Failure.improperOperation }
            let product = complexProduct(a, b.negated, Number(yRe), Number(yIm))
            let d = sumOfSquares(b, a)
            return (try Number.divide(product.re, d).roundedToTen, try Number.divide(product.im, d).roundedToTen)
        }
    }

    /// 1/x, as the conjugate of x over |x|². Zero is Error 0.
    static func complexReciprocal(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { a, b in
            if Number.add(b.magnitude, a.magnitude).mantissa == 0 { throw Failure.improperOperation }
            let d = sumOfSquares(b, a)
            return (try Number.divide(a, d).roundedToTen, try Number.divide(b.negated, d).roundedToTen)
        }
    }

    /// |x|, with a zero imaginary part.
    static func complexAbs(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { a, b in (try modulus(a, b).roundedToTen, .zero) }
    }

    /// The square root with a real part that is not negative: u = sqrt((|z| + |a|) / 2)
    /// and v = b / 2u, which change places when the real part a is negative.
    static func complexSqrt(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { a, b in
            let u = try squareRoot(Number.multiply(Number.add(try modulus(a, b), a.magnitude), .half))
            let rounded = u.roundedToTen
            if rounded.mantissa == 0 { return (.zero, .zero) }
            let v = try Number.divide(b, u.doubled).roundedToTen
            if !a.negative { return (rounded, v) }
            return (v.magnitude, rounded.withSign(v.negative))
        }
    }
}

// MARK: - Complex logarithms and polar form

extension Firmware {
    /// ln x: ln|x| and the argument in radians. Zero is Error 0.
    static func complexLn(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { a, b in
            let log = try logModulusAndArgument(a, b, status: TrigStatus(.radians))
            return (log.logModulus.roundedToTen, log.argument.roundedToTen)
        }
    }

    /// log x: both parts of ln x divided by ln 10 at thirteen digits.
    static func complexLog(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { a, b in
            let log = try logModulusAndArgument(a, b, status: TrigStatus(.radians))
            let ln10Number = Number(mantissa: ln10)
            return (
                try Number.divide(log.logModulus, ln10Number).roundedToTen,
                try Number.divide(log.argument, ln10Number).roundedToTen
            )
        }
    }

    /// To polar form: the magnitude in the real part and the angle in the imaginary part.
    static func complexToPolar(re: DecimalFloat, im: DecimalFloat, mode: AngleMode) -> ComplexResult {
        guarded(re, im) { a, b in
            (try modulus(a, b).roundedToTen, try argument(a, b, status: TrigStatus(mode)).roundedToTen)
        }
    }

    /// To rectangular form: `re` is the magnitude and `im` the angle.
    static func complexToRectangular(re: DecimalFloat, im: DecimalFloat, mode: AngleMode) -> ComplexResult {
        guarded(re, im) { radius, angle in
            let parts = try rectangular(angle: angle, radius: radius, mode: mode)
            return (parts.first.roundedToTen, parts.second.roundedToTen)
        }
    }
}

// MARK: - Complex inverse trigonometric and hyperbolic functions

extension Firmware {
    /// The arc sine, or with `arcCosine` the arc cosine, of a + ib, as ten-digit parts.
    ///
    /// With p = |z + 1| and q = |z - 1|, the imaginary part is the logarithm of a
    /// quantity built from p + q and the real part an arc sine or arc tangent of one
    /// built from 2a / (p + q). The differences p - (|a| + 1) and q - ||a| - 1| are
    /// found as b² over the matching sums, so that nothing is lost to cancellation.
    private static func arcSine(_ a: Number, _ b: Number, arcCosine: Bool) throws -> (re: Number, im: Number) {
        let aPlusOne = Number.add(a.magnitude, .one)
        let bSquared = Number.multiply(b, b)
        let p = try squareRoot(Number.add(bSquared, Number.multiply(aPlusOne, aPlusOne)))
        let t1 = try Number.divide(bSquared, Number.add(p, aPlusOne))
        let aMinusOne = Number.add(a.magnitude, .minusOne)
        let q = try squareRoot(Number.add(bSquared, Number.multiply(aMinusOne, aMinusOne)))
        let s2 = Number.add(aMinusOne.magnitude, q)
        let t2 = s2.mantissa >= 1000 ? try Number.divide(bSquared, s2) : s2
        let u = Number.add(t1, t2)
        let v = Number.add(t1, s2)
        let (w, other) = aMinusOne.negative ? (u, v) : (v, u)
        let wPlusTwo = Number.add(w, .two)
        let h = Number.multiply(w, .half)
        var root = try squareRoot(Number.multiply(h, Number.add(h, .two)).magnitude)
        var im = try naturalLogOnePlus(Number.add(root, h)).roundedToTen
        var imNegative = b.mantissa != 0 ? b.negative : !a.negative
        if arcCosine { imNegative.toggle() }
        im = im.mantissa != 0 ? im.withSign(imNegative) : .zero

        var status: TrigStatus = [.arcSine, .bit13, .radians, .grads]
        if arcCosine { status.insert(.complement) }
        let g = try Number.divide(other, wPlusTwo)
        var re: Number
        if !Number.add(g, Number(negative: true, mantissa: 2_999_999_999_000, exponent: -1)).negative {
            let x = try Number.divide(a.doubled, wPlusTwo)
            re = try arcTangent(x, status: status, signInC: x.roundedToTen.negative)
        } else {
            var addPi = false
            if arcCosine {
                addPi = true
                status.remove(.complement)
            } else {
                status.insert(.complement)
            }
            root = try squareRoot(Number.multiply(g.negated, Number.add(g.negated, .two)).magnitude)
            re = try arcTangent(root, status: status)
            if a.negative {
                re = re.negated
                if addPi { re = Number.add(re, piNumber) }
            }
        }
        return (re.roundedToTen, im)
    }

    static func complexAsin(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { a, b in
            let result = try arcSine(a, b, arcCosine: false)
            return (result.re, result.im)
        }
    }

    static func complexAcos(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { a, b in
            let result = try arcSine(a, b, arcCosine: true)
            return (result.re, result.im)
        }
    }

    /// asinh z = -i asin(iz).
    static func complexAsinh(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { x, y in
            let result = try arcSine(y.negated, x, arcCosine: false)
            return (result.im, result.re.negated)
        }
    }

    /// acosh z = ±i acos z, with the sign that makes the real part positive.
    static func complexAcosh(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { a, b in
            let result = try arcSine(a, b, arcCosine: true)
            if result.im.mantissa != 0 && !result.im.negative {
                return (result.im, result.re.negated)
            }
            return (result.im.negated, result.re)
        }
    }

    /// The arc tangent of a + ib, as ten-digit parts. The imaginary part is
    /// ln(1 + 4|b| / (a² + (|b| - 1)²)) / 4 and the real part half the angle of
    /// (1 - a² - b²) + 2ai. At ±i the imaginary part overflows.
    private static func arcTangentOfComplex(_ a: Number, _ b: Number) throws -> (re: Number, im: Number) {
        let bMinusOne = Number.add(b.magnitude, .minusOne)
        let aSquared = Number.multiply(a, a)
        let d = Number.add(aSquared, Number.multiply(bMinusOne, bMinusOne))
        var im: Number
        if d.roundedToTen.mantissa == 0 {
            im = Number(mantissa: 9_999_999_999_000, exponent: 100)
        } else {
            let x = Number.multiply(try Number.divide(b.magnitude, d), .four)
            im = try Number.divide(naturalLogOnePlus(x), .four).roundedToTen
        }
        im = im.withSign(b.negative)
        let bPlusOne = Number.add(bMinusOne, .two)
        let oneMinus = Number.add(aSquared, Number.multiply(bMinusOne, bPlusOne)).negated
        let twice = a.doubled
        var theta = try argument(oneMinus, twice, status: TrigStatus(.radians))
        if twice.mantissa < 1000 {
            theta = theta.withSign(b.negative)
        }
        return (Number.multiply(theta, .half).roundedToTen, im)
    }

    static func complexAtan(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { a, b in
            let result = try arcTangentOfComplex(a, b)
            return (result.re, result.im)
        }
    }

    /// atanh z = -i atan(iz).
    static func complexAtanh(re: DecimalFloat, im: DecimalFloat) -> ComplexResult {
        guarded(re, im) { x, y in
            let result = try arcTangentOfComplex(y.negated, x)
            return (result.im, result.re.negated)
        }
    }
}

// MARK: - Real results

extension Firmware {
    /// What a real function leaves in X, and for the coordinate conversions in Y.
    struct RealResult: Equatable {
        var value: DecimalFloat
        /// The second result of a conversion to polar or rectangular form, which goes to Y.
        var second: DecimalFloat?
        /// Set when a result went past 9.999999999 × 10^99 and was held there.
        var overflow = false
        /// The number of the Error shown, if any. `value` is then X as it was.
        var error: Int?
    }

    /// A thirteen-digit result rounded to ten digits and range-checked.
    static func realResult(_ value: Number) -> RealResult {
        var overflow = false
        let checked = value.roundedToTen.rangeChecked(overflow: &overflow)
        return RealResult(value: checked.decimalFloat, second: nil, overflow: overflow, error: nil)
    }

    /// Two results, for X and Y. Y is range-checked first, and either overflowing sets the flag.
    static func realResult(_ x: Number, _ y: Number) -> RealResult {
        var overflow = false
        let second = y.roundedToTen.rangeChecked(overflow: &overflow)
        let first = x.roundedToTen.rangeChecked(overflow: &overflow)
        return RealResult(value: first.decimalFloat, second: second.decimalFloat, overflow: overflow, error: nil)
    }

    /// Runs a function of X. An Error leaves X as it was.
    private static func real(_ x: DecimalFloat, _ body: (Number) throws -> Number) -> RealResult {
        do {
            return realResult(try body(Number(x)))
        } catch let failure as Failure {
            return RealResult(value: x, second: nil, overflow: false, error: failure.code)
        } catch {
            return RealResult(value: x, second: nil, overflow: false, error: 0)
        }
    }

    /// Runs a function of X with two results.
    private static func realPair(_ x: DecimalFloat, _ body: (Number) throws -> (Number, Number)) -> RealResult {
        do {
            let (first, second) = try body(Number(x))
            return realResult(first, second)
        } catch let failure as Failure {
            return RealResult(value: x, second: nil, overflow: false, error: failure.code)
        } catch {
            return RealResult(value: x, second: nil, overflow: false, error: 0)
        }
    }
}

extension Firmware.Number {
    /// The quotient as the divide routine leaves it, cut off after thirteen digits but
    /// with any leading zeros still in place: when `x` is not normalized, neither is
    /// the result. A divisor with nothing in its ten leading digits is Error 0.
    static func divideRaw(_ x: Firmware.Number, _ y: Firmware.Number) throws -> Firmware.Number {
        if y.mantissa / 1000 == 0 { throw Firmware.Failure.improperOperation }
        var dividend = x.mantissa
        var exponent = x.exponent - y.exponent
        if dividend < y.mantissa {
            dividend *= 10
            exponent -= 1
        }
        return Firmware.Number(
            negative: x.negative != y.negative, mantissa: quotientDigits(dividend, y.mantissa), exponent: exponent)
    }

    /// The exponent changed by `shift`: the number times a power of ten.
    func scaled(by shift: Int) -> Firmware.Number {
        Firmware.Number(negative: negative, mantissa: mantissa, exponent: exponent + shift)
    }

    /// The whole part of a ten-digit number, toward zero.
    var integerPart: Firmware.Number {
        if mantissa == 0 || exponent < 0 { return .zero }
        if exponent >= 12 { return self }
        let cut = Firmware.powersOfTen[12 - exponent]
        return Firmware.Number(negative: negative, mantissa: mantissa - mantissa % cut, exponent: exponent)
    }

    /// Whether a ten-digit number has no fraction.
    var isWhole: Bool {
        if mantissa == 0 { return true }
        if exponent < 0 { return false }
        if exponent >= 12 { return true }
        return mantissa % Firmware.powersOfTen[12 - exponent] == 0
    }
}

// MARK: - Real logarithms, exponentials and powers

extension Firmware {
    /// ln x. Zero or a negative number is Error 0.
    static func realLn(_ x: DecimalFloat) -> RealResult {
        real(x) { try naturalLog($0) }
    }

    /// log x, as ln x divided by ln 10 at thirteen digits.
    static func realLog(_ x: DecimalFloat) -> RealResult {
        real(x) { try Number.divide(naturalLog($0), Number(mantissa: ln10)) }
    }

    /// e^x.
    static func realExp(_ x: DecimalFloat) -> RealResult {
        real(x) { try exponential($0) }
    }

    /// 10^x, as e^(x ln 10) with all fourteen digits of the product.
    static func realTenToX(_ x: DecimalFloat) -> RealResult {
        real(x) { try exponentialOfProduct(Number(mantissa: ln10), $0) }
    }

    /// Whether a number is an odd integer, or nil if it has a fraction.
    private static func isOddInteger(_ x: Number) -> Bool? {
        let e = x.exponent
        if e < 0 { return x.mantissa != 0 ? nil : false }
        if e >= 13 { return false }
        if e < 12 && x.mantissa % powersOfTen[12 - e] != 0 { return nil }
        return x.mantissa / powersOfTen[12 - e] % 2 == 1
    }

    /// y^x, as e^(x ln|y|). A negative y needs a whole x, and the result is then
    /// negative when x is odd. Zero to a power that is not positive is Error 0.
    static func realPower(y: DecimalFloat, x: DecimalFloat) -> RealResult {
        real(x) { x in
            let y = Number(y)
            var negate = false
            if y.negative {
                guard let odd = isOddInteger(x) else { throw Failure.improperOperation }
                negate = odd
            }
            if y.mantissa == 0 {
                if x.mantissa == 0 || x.negative { throw Failure.improperOperation }
                return .zero
            }
            let result = try exponentialOfProduct(naturalLog(y.magnitude), x)
            return negate ? result.negated : result
        }
    }

    /// The square root. A negative number is Error 0.
    static func realSqrt(_ x: DecimalFloat) -> RealResult {
        real(x) { try squareRoot($0) }
    }

    /// 1/x. Zero is Error 0.
    static func realReciprocal(_ x: DecimalFloat) -> RealResult {
        real(x) { try Number.divide(.one, $0) }
    }

    /// x².
    static func realSquare(_ x: DecimalFloat) -> RealResult {
        real(x) { Number.multiply($0, $0) }
    }

    /// x percent of y, with y the multiplicand.
    static func realPercent(y: DecimalFloat, x: DecimalFloat) -> RealResult {
        real(x) { Number.multiply(Number(y), $0.scaled(by: -2)) }
    }

    /// The percent difference of x from y: (x - y) / (y / 100). A zero y is Error 0.
    static func realPercentChange(y: DecimalFloat, x: DecimalFloat) -> RealResult {
        real(x) { x in
            let y = Number(y)
            return try Number.divide(Number.add(x, y.negated), y.scaled(by: -2))
        }
    }
}

// MARK: - Real trigonometry

extension Firmware {
    private enum Circular {
        case sine, cosine, tangent
    }

    /// The sine, cosine or tangent of a ten-digit angle, to thirteen digits. The angle
    /// is reduced to an eighth of a turn; its tangent or cotangent t, whichever the
    /// quadrant calls for, is the answer for the tangent, and 1 / sqrt(1 + t²) for the
    /// sine and cosine.
    private static func circular(_ x: Number, mode: AngleMode, function: Circular) throws -> Number {
        var quadrant = Quadrant()
        quadrant.exchange = function == .sine
        quadrant.twoSigns = function != .tangent
        if x.negative {
            quadrant.negateSecond = true
            if function != .cosine { quadrant.negate = true }
        }
        let theta = try reducedAngle(mantissa: x.mantissa, exponent: x.exponent, mode: mode, quadrant: &quadrant)
        var t = quadrant.exchange ? try reducedCotangent(theta) : try reducedTangent(theta)
        if function == .tangent {
            // The tangent of a quarter turn is left positive, to overflow.
            if t == infiniteTangent { return t }
        } else {
            t = try Number.divide(.one, hypotenuseWithOne(t.mantissa == 0 ? .zero : t))
        }
        return quadrant.negate ? t.negated : t
    }

    static func realSin(_ x: DecimalFloat, mode: AngleMode) -> RealResult {
        real(x) { try circular($0, mode: mode, function: .sine) }
    }

    static func realCos(_ x: DecimalFloat, mode: AngleMode) -> RealResult {
        real(x) { try circular($0, mode: mode, function: .cosine) }
    }

    static func realTan(_ x: DecimalFloat, mode: AngleMode) -> RealResult {
        real(x) { try circular($0, mode: mode, function: .tangent) }
    }

    /// The arc sine. Above 1 in magnitude is Error 0.
    static func realAsin(_ x: DecimalFloat, mode: AngleMode) -> RealResult {
        real(x) {
            try arcTangent($0, status: TrigStatus(mode).union([.arcSine, .bit13]), signInC: $0.negative)
        }
    }

    /// The arc cosine. Above 1 in magnitude is Error 0.
    static func realAcos(_ x: DecimalFloat, mode: AngleMode) -> RealResult {
        real(x) {
            try arcTangent($0, status: TrigStatus(mode).union([.arcSine, .bit13, .complement]), signInC: $0.negative)
        }
    }

    static func realAtan(_ x: DecimalFloat, mode: AngleMode) -> RealResult {
        real(x) { try arcTangent($0, status: TrigStatus(mode), signInC: $0.negative) }
    }

    /// To polar form: the magnitude of x + iy goes to X and its angle to Y.
    static func realToPolar(x: DecimalFloat, y: DecimalFloat, mode: AngleMode) -> RealResult {
        realPair(x) { x in
            let y = Number(y)
            return (try modulus(x, y), try argument(x, y, status: TrigStatus(mode)))
        }
    }

    /// To rectangular form: `x` is the magnitude and `y` the angle; r cos goes to X
    /// and r sin to Y.
    static func realToRectangular(x: DecimalFloat, y: DecimalFloat, mode: AngleMode) -> RealResult {
        realPair(x) { radius in
            let parts = try rectangular(angle: Number(y), radius: radius, mode: mode)
            return (parts.first, parts.second)
        }
    }

    /// Degrees to radians: x times π/2, over 90.
    static func realToRadians(_ x: DecimalFloat) -> RealResult {
        real(x) { try Number.divide(Number.multiply(halfPiNumber, $0), .ninety) }
    }

    /// Radians to degrees: x times 90, over π/2.
    static func realToDegrees(_ x: DecimalFloat) -> RealResult {
        real(x) { try Number.divide(Number.multiply($0, .ninety), halfPiNumber) }
    }
}

// MARK: - Hours, minutes and seconds

extension Firmware {
    /// The digit position where the fraction of the minutes starts, or nil when the
    /// number is too large to have minutes and seconds among its ten digits.
    private static func minutesPosition(_ exponent: Int) -> Int? {
        if exponent >= 9 { return nil }
        if exponent <= -3 { return 12 }
        return 9 - exponent
    }

    /// Decimal hours to hours, minutes and seconds as H.MMSS. Each of the two
    /// fractions is multiplied by 0.6 in place, by taking off four tenths of it, and
    /// the number is rounded to ten digits after each.
    static func toHoursMinutesSeconds(_ x: Number) -> Number {
        guard x.mantissa != 0, let position = minutesPosition(x.exponent) else { return x }
        var c = x.mantissa
        for place in [min(position + 2, 13), position] {
            let modulus = powersOfTen[place + 1]
            let fraction = c % modulus
            c = c - fraction + (fraction - 4 * (fraction / 10)) % modulus
            c = (c + c % 1000) % tenTo14
            c -= c % 1000
        }
        return Number.normalized(negative: x.negative, raw: c, exponent: x.exponent)
    }

    /// H.MMSS to decimal hours. Each of the two fractions is divided by 0.6 in place,
    /// as the sum of the series 1 + 0.6 + 0.06 + ... times it.
    static func toDecimalHours(_ x: Number) -> Number {
        guard x.mantissa != 0, let position = minutesPosition(x.exponent) else { return x }
        var c = x.mantissa
        var a: UInt64 = 0
        for place in [position, min(position + 2, 13)] {
            let modulus = powersOfTen[place + 1]
            var g = (c % modulus / 10 + a) % modulus
            c -= c % modulus
            var term = (g - 4 * (g / 10)) % modulus
            while true {
                g = (g + term) % modulus
                term /= 10
                if term == 0 { break }
            }
            a = g
        }
        a = (a * 10 + c) % tenTo14
        return Number.normalized(negative: x.negative, raw: a, exponent: x.exponent)
    }

    /// Decimal hours to H.MMSS.
    static func realToHMS(_ x: DecimalFloat) -> RealResult {
        real(x) { toHoursMinutesSeconds($0) }
    }

    /// H.MMSS to decimal hours.
    static func realToHours(_ x: DecimalFloat) -> RealResult {
        real(x) { toDecimalHours($0) }
    }
}

// MARK: - Real hyperbolic functions

extension Firmware {
    /// Zero or below 10^-7 in magnitude, where the hyperbolic functions are x or 1.
    private static func isTinyForHyperbolic(_ x: Number) -> Bool {
        x.mantissa == 0 || x.exponent < -7
    }

    /// sinh|x|, or with `tangent` tanh|x|, to thirteen digits. With w = e^|x| - 1 kept
    /// accurate for a small x, e^x - e^-x is w + w / e^x.
    private static func hyperbolicSine(_ x: Number, tangent: Bool) throws -> Number {
        let (power, powerMinusOne) = try exponentialAndMinusOne(x.magnitude)
        let difference = Number.add(powerMinusOne, try Number.divideRaw(powerMinusOne, power))
        if !tangent { return Number.multiply(difference, .half) }
        return try Number.divide(difference, Number.add(power, try Number.divide(.one, power)))
    }

    static func realSinh(_ x: DecimalFloat) -> RealResult {
        real(x) { x in
            if isTinyForHyperbolic(x) { return x }
            return try hyperbolicSine(x, tangent: false).roundedToTen.withSign(x.negative)
        }
    }

    static func realTanh(_ x: DecimalFloat) -> RealResult {
        real(x) { x in
            if isTinyForHyperbolic(x) { return x }
            return try hyperbolicSine(x, tangent: true).roundedToTen.withSign(x.negative)
        }
    }

    /// cosh x, as (e^|x| + 1 / e^|x|) / 2.
    static func realCosh(_ x: DecimalFloat) -> RealResult {
        real(x) { x in
            if isTinyForHyperbolic(x) { return .one }
            let power = try exponential(x.magnitude)
            return Number.multiply(Number.add(power, try Number.divide(.one, power)), .half)
        }
    }

    /// asinh x, as ln(1 + |x| + x² / (1 + sqrt(1 + x²))).
    static func realAsinh(_ x: DecimalFloat) -> RealResult {
        real(x) { x in
            if isTinyForHyperbolic(x) { return x }
            let square = Number.multiply(x, x)
            let y = try Number.divide(square, Number.add(try squareRoot(Number.add(square, .one)), .one))
            return try naturalLogOnePlus(Number.add(y, x.magnitude)).roundedToTen.withSign(x.negative)
        }
    }

    /// acosh x, as ln(1 + (x - 1) + sqrt((x - 1)(x + 1))). Below 1 is Error 0.
    static func realAcosh(_ x: DecimalFloat) -> RealResult {
        real(x) { x in
            let less = Number.add(x, .minusOne)
            let root = try squareRoot(Number.multiply(less, Number.add(.one, x)))
            return try naturalLogOnePlus(Number.add(less, root))
        }
    }

    /// atanh x, as ln(1 + 2|x| / (1 - |x|)) / 2. At ±1 it overflows, and beyond is Error 0.
    static func realAtanh(_ x: DecimalFloat) -> RealResult {
        real(x) { x in
            if isTinyForHyperbolic(x) { return x }
            if x.mantissa == tenTo12 && x.exponent == 0 {
                return Number(negative: x.negative, mantissa: 9_999_999_999_000, exponent: 100)
            }
            let twice = Number.add(x, x).magnitude
            let ratio = try Number.divide(twice, Number.add(.one, x.magnitude.negated))
            return Number.multiply(try naturalLogOnePlus(ratio), .half).roundedToTen.withSign(x.negative)
        }
    }
}

// MARK: - Factorial, gamma, permutations and combinations

extension Firmware {
    /// n! for n from 0 to 99, by repeated addition in a twelve-digit register, as a
    /// ten-digit value. The final rounding doubles the three guard digits and then
    /// has the exponent added on top of them as well, as the firmware does, so a
    /// large exponent can round up a value below one half.
    private static func factorialOfInteger(_ n: Int) -> Number {
        var tens = n / 10
        var units = n % 10
        var product = powersOfTen[11]
        var previous = product
        var exponent = 0
        while true {
            if product >= tenTo12 {
                product /= 10
                exponent += 1
            }
            var a = UInt64(units) * product
            if tens > 0 {
                a = a / 10 + 1 + UInt64(tens) * product
                exponent += 1
            }
            previous = product
            product = a
            units -= 1
            if units < 0 {
                units = 9
                tens -= 1
                if tens < 0 { break }
            }
        }
        var a = previous * 10
        a = (a + a % 1000) % tenTo13 + UInt64(exponent)
        return Number(mantissa: a - a % 1000, exponent: exponent)
    }

    /// How many factors x + 1, x + 2, ... the argument of the gamma series is raised
    /// by: the whole part of 3 - x, and not below zero.
    private static func gammaShift(_ x: Number) -> Number {
        let distance = Number.add(x.negated, Number(mantissa: 3 * tenTo12)).roundedToTen
        return distance.negative ? .zero : distance.integerPart
    }

    /// x! = Γ(x + 1) for a ten-digit x that is not a whole number in range. The
    /// argument is raised to 3 or more, the logarithm of the gamma function is found
    /// from a continued fraction in z², and the factors it was raised by are divided out.
    private static func gamma(_ x: Number) throws -> Number {
        var k = gammaShift(x)
        let z = Number.add(Number.add(k, x), .one)
        let w = Number.multiply(Number.multiply(z, z), Number(mantissa: 1_200_000_000_000, exponent: 1))
        var t = try Number.divide(
            Number(negative: true, mantissa: 4_959_200_000_000, exponent: 2),
            Number.add(w, Number(mantissa: 5_500_000_000_000, exponent: 1)))
        t = try Number.divide(
            Number(negative: true, mantissa: 5_359_200_000_000, exponent: 2),
            Number.add(w, Number.add(t, Number(mantissa: 3_034_800_000_000, exponent: 1))))
        let p = Number.add(t, Number(mantissa: 6_535_100_000_000, exponent: 1))
        t = try Number.divide(
            Number(negative: true, mantissa: 8_480_000_000_000),
            Number.add(Number.multiply(w, Number(mantissa: 7 * tenTo12)), p))
        let d = Number.add(w, Number.add(t, Number(mantissa: 4 * tenTo12, exponent: -1)))
        // ln sqrt(2π).
        let logRootTwoPi = Number(mantissa: 9_189_385_332_070, exponent: -1)
        let s2 = Number.add(z.negated, Number.add(try Number.divide(z, d), logRootTwoPi))
        let minusHalf = Number(negative: true, mantissa: 5 * tenTo12, exponent: -1)
        let logGamma = Number.add(Number.multiply(try naturalLog(z), Number.add(z, minusHalf)), s2)
        var g = try exponential(logGamma)
        while k.mantissa != 0 {
            g = try Number.divide(g, Number.add(k, x))
            k = Number.add(k, .minusOne)
        }
        return g
    }

    /// x!, by the integer routine for whole numbers from 0 to 99 and the gamma
    /// function otherwise. A negative whole number overflows.
    static func factorial(_ x: Number) throws -> Number {
        let e = x.exponent
        if x.mantissa != 0 && e < 0 { return try gamma(x).roundedToTen }
        if x.isWhole {
            if x.negative { return Number(negative: true, mantissa: tenTo12, exponent: 100) }
            if e >= 2 { return Number(mantissa: x.mantissa, exponent: e + 100) }
            return factorialOfInteger(Int(x.mantissa / powersOfTen[12 - e]))
        }
        if e >= 2 { return x.negative ? .zero : Number(mantissa: tenTo12, exponent: 100) }
        return try gamma(x).roundedToTen
    }

    /// x!, or Γ(x + 1) when x is not a whole number.
    static func realFactorial(_ x: DecimalFloat) -> RealResult {
        real(x) { try factorial($0) }
    }

    /// Whether a number can be a count: a whole number that is not negative.
    private static func isCount(_ t: Number) -> Bool {
        !t.negative && t.isWhole
    }

    /// Permutations or combinations of y things taken x at a time, as a running
    /// product of ten-digit factors that stops once it overflows. For combinations
    /// the smaller of x and y - x is the number of factors, and each is divided by
    /// its index. Anything but whole numbers with x no more than y is Error 0.
    private static func arrangements(_ x: Number, _ y: Number, combinations: Bool) throws -> Number {
        if !isCount(x) || !isCount(y) || (y.mantissa != 0 && y.exponent >= 10) {
            throw Failure.improperOperation
        }
        var base = Number.add(y, x.negated).roundedToTen
        if base.negative { throw Failure.improperOperation }
        var count = x
        if combinations && Number.add(base, x.negated).roundedToTen.negative {
            (base, count) = (x, base)
        }
        if count.mantissa == 0 { return .one }
        var i = Number.one
        var product = Number.add(.one, base)
        while i != count {
            i = Number.add(i, .one).roundedToTen
            var factor = Number.add(i, base)
            if combinations { factor = try Number.divide(factor, i) }
            product = Number.multiply(factor, product)
            if product.roundedToTen.exponent > 99 { break }
        }
        return product.roundedToTen
    }

    /// Py,x: the permutations of y things taken x at a time.
    static func realPermutations(y: DecimalFloat, x: DecimalFloat) -> RealResult {
        real(x) { try arrangements($0, Number(y), combinations: false) }
    }

    /// Cy,x: the combinations of y things taken x at a time.
    static func realCombinations(y: DecimalFloat, x: DecimalFloat) -> RealResult {
        real(x) { try arrangements($0, Number(y), combinations: true) }
    }
}
