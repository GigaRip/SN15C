// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------


import Foundation

/// A number as the HP-15C holds it part-way through a calculation: thirteen digits,
/// with whatever falls off the end dropped, not rounded. Answers are rounded to ten
/// digits only when they are stored.
struct Extended: Codable, Equatable {
    var negative = false
    /// Zero, or thirteen digits in 1_000_000_000_000...9_999_999_999_999.
    var mantissa: UInt64 = 0
    /// Power of ten of the leading mantissa digit.
    var exponent = 0

    static let zero = Extended()
    private static let low: UInt64 = 1_000_000_000_000
    private static let high: UInt64 = 10_000_000_000_000

    init() {}

    init(_ value: DecimalFloat) {
        negative = value.negative
        mantissa = value.mantissa * 1000
        exponent = value.exponent
    }

    var isZero: Bool { mantissa == 0 }

    var negated: Extended {
        var result = self
        if !isZero { result.negative.toggle() }
        return result
    }

    /// Rounded to the ten digits of a stored number.
    var rounded: DecimalFloat {
        DecimalFloat.make(negative: negative, coefficient: UInt128(mantissa), scale: exponent - 12).value
    }

    /// Rounded to ten digits but kept as it is otherwise, with no limit on its size.
    var roundedToTen: Extended {
        var result = self
        result.mantissa = (mantissa + 500) / 1000 * 1000
        if result.mantissa >= Self.high {
            result.mantissa /= 10
            result.exponent += 1
        }
        return result
    }

    /// Rounded to ten digits, with whether that overflowed.
    var result: (value: DecimalFloat, overflow: Bool) {
        DecimalFloat.make(negative: negative, coefficient: UInt128(mantissa), scale: exponent - 12)
    }

    /// Rounded to ten digits and left past either end of the range if that is where it is.
    var unchecked: DecimalFloat {
        DecimalFloat.make(negative: negative, coefficient: UInt128(mantissa), scale: exponent - 12, limited: false).value
    }

    /// The square root, to thirteen digits, by the HP-15C's own method. The number must
    /// not be negative. The last digit of a mantissa with an even exponent is dropped
    /// before the root is taken, and the root is found a digit at a time and cut off, so
    /// its thirteenth digit can be one short of the true root's.
    var squareRoot: Extended {
        guard !isZero, let root = try? Firmware.squareRoot(Firmware.Number(mantissa: mantissa, exponent: exponent)) else {
            return .zero
        }
        var result = Extended()
        result.mantissa = root.mantissa
        result.exponent = root.exponent
        return result
    }

    static func + (a: Extended, b: Extended) -> Extended {
        if a.isZero { return b }
        if b.isZero { return a }
        let aIsLarger = a.exponent != b.exponent ? a.exponent > b.exponent : a.mantissa >= b.mantissa
        let (large, small) = aIsLarger ? (a, b) : (b, a)
        let shift = large.exponent - small.exponent
        var result = Extended()
        result.negative = large.negative
        result.exponent = large.exponent
        if large.negative == small.negative {
            // The smaller number is shifted down to line up, losing digits.
            result.mantissa = large.mantissa + (shift < 13 ? small.mantissa / UInt64(DecimalFloat.pow10(shift)) : 0)
        } else if shift == 0 {
            result.mantissa = large.mantissa - small.mantissa
        } else {
            // The larger number gains a fourteenth digit, and the smaller one is rounded
            // away from zero as it is shifted down.
            let divisor = UInt64(DecimalFloat.pow10(min(shift - 1, 13)))
            let taken = shift - 1 < 13 ? (small.mantissa + divisor - 1) / divisor : 0
            result.mantissa = large.mantissa * 10 - taken
            result.exponent -= 1
        }
        if result.mantissa == 0 { return .zero }
        while result.mantissa >= high {
            result.mantissa /= 10
            result.exponent += 1
        }
        while result.mantissa < low {
            result.mantissa *= 10
            result.exponent -= 1
        }
        return result
    }

    static func - (a: Extended, b: Extended) -> Extended { a + b.negated }

    /// The machine multiplies one digit of `b` at a time, from the last, dropping a digit
    /// of the running total at every step, so the last digit can depend on the order.
    static func * (a: Extended, b: Extended) -> Extended {
        if a.isZero || b.isZero { return .zero }
        var result = Extended()
        result.negative = a.negative != b.negative
        result.exponent = a.exponent + b.exponent
        var total: UInt64 = 0
        var multiplier = b.mantissa
        for _ in 0..<13 {
            total = total / 10 + a.mantissa * (multiplier % 10)
            multiplier /= 10
        }
        if total >= high {
            total /= 10
            result.exponent += 1
        }
        result.mantissa = total
        return result
    }

    /// The divisor must not be zero.
    static func / (a: Extended, b: Extended) -> Extended {
        if a.isZero { return .zero }
        var result = Extended()
        result.negative = a.negative != b.negative
        result.exponent = a.exponent - b.exponent
        let quotient = UInt128(a.mantissa) * DecimalFloat.pow10(13) / UInt128(b.mantissa)
        if quotient >= UInt128(high) {
            result.mantissa = UInt64(quotient / 10)
        } else {
            result.mantissa = UInt64(quotient)
            result.exponent -= 1
        }
        return result
    }
}
