// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import Foundation

/// A number held as the unevaluated sum of two doubles, good for about 31 decimal digits.
///
/// The calculator's numbers have ten digits. Working out a function with three times
/// that many, then rounding once, plays the part of the extra digits the real machine
/// carries internally: the ten digits that come out are the right ones even where a
/// plain double would lose them, such as the sine of a number very close to π.
struct DD {
    var hi: Double
    var lo: Double

    init(_ value: Double) {
        hi = value
        lo = 0
    }

    init(hi: Double, lo: Double) {
        self.hi = hi
        self.lo = lo
    }

    static let zero = DD(0)
    static let one = DD(1)
    static let pi = DD(hi: 3.141592653589793, lo: 1.2246467991473532e-16)
    static let halfPi = DD(hi: 1.5707963267948966, lo: 6.123233995736766e-17)
    /// A right angle as the calculator knows it, from π to 13 digits. Reducing radians by
    /// this rather than the true value is what makes the sine of 3.141592654 come out as
    /// −4.1 × 10⁻¹⁰, as it does on the real machine.
    static let calculatorHalfPi = DD(1_570_796_326_795) / DD(1e12)
    static let ln10 = DD(hi: 2.302585092994046, lo: -2.1707562233822494e-16)
    static let radiansPerDegree = pi / DD(180)
    static let radiansPerGrad = pi / DD(200)

    /// Powers of ten from 10^0 to 10^130.
    static let powersOfTen: [DD] = {
        var powers = [DD.one]
        for _ in 0..<130 { powers.append(powers[powers.count - 1] * DD(10)) }
        return powers
    }()

    var isZero: Bool { hi == 0 }
    var isNegative: Bool { hi < 0 }
    var negated: DD { DD(hi: -hi, lo: -lo) }
    var magnitude: DD { hi < 0 ? negated : self }
    var value: Double { hi + lo }

    /// The exact sum of two doubles.
    private static func twoSum(_ a: Double, _ b: Double) -> DD {
        let sum = a + b
        let virtual = sum - a
        return DD(hi: sum, lo: (a - (sum - virtual)) + (b - virtual))
    }

    /// The exact sum of two doubles, where the first is the larger in magnitude.
    private static func quickTwoSum(_ a: Double, _ b: Double) -> DD {
        let sum = a + b
        return DD(hi: sum, lo: b - (sum - a))
    }

    /// The exact product of two doubles.
    private static func twoProduct(_ a: Double, _ b: Double) -> DD {
        let product = a * b
        return DD(hi: product, lo: (-product).addingProduct(a, b))
    }

    static func + (a: DD, b: DD) -> DD {
        var sum = twoSum(a.hi, b.hi)
        let tail = twoSum(a.lo, b.lo)
        sum.lo += tail.hi
        sum = quickTwoSum(sum.hi, sum.lo)
        sum.lo += tail.lo
        return quickTwoSum(sum.hi, sum.lo)
    }

    static func - (a: DD, b: DD) -> DD { a + b.negated }

    static func * (a: DD, b: DD) -> DD {
        var product = twoProduct(a.hi, b.hi)
        product.lo += a.hi * b.lo + a.lo * b.hi
        return quickTwoSum(product.hi, product.lo)
    }

    static func / (a: DD, b: DD) -> DD {
        let first = a.hi / b.hi
        var remainder = a - b * DD(first)
        let second = remainder.hi / b.hi
        remainder = remainder - b * DD(second)
        let third = remainder.hi / b.hi
        return quickTwoSum(first, second) + DD(third)
    }

    static func < (a: DD, b: DD) -> Bool { a.hi < b.hi || (a.hi == b.hi && a.lo < b.lo) }

    var squareRoot: DD {
        guard hi > 0 else { return .zero }
        let root = hi.squareRoot()
        let remainder = self - DD(root) * DD(root)
        return DD(root) + DD(remainder.hi / (2 * root))
    }

    /// The largest whole number no greater in magnitude than this one. A number that
    /// falls short of a whole number only by the error of the arithmetic counts as
    /// that whole number.
    var truncated: DD {
        let size = magnitude
        let nudged = size + DD(size.hi * 1e-25)
        var whole = nudged.hi.rounded(.down)
        if whole > nudged.hi || (whole == nudged.hi && nudged.lo < 0) { whole -= 1 }
        let result = whole == nudged.hi ? DD(hi: whole, lo: nudged.lo.rounded(.down)) : DD(whole)
        return isNegative ? result.negated : result
    }

    // MARK: - Functions

    /// The sine and cosine of an angle no bigger than about π/4.
    private var smallSineAndCosine: (sine: DD, cosine: DD) {
        let s = sin(hi), c = cos(hi)
        return (DD(s) + DD(c * lo), DD(c) + DD(-s * lo))
    }

    /// The sine and cosine of `quarterTurns` right angles plus a small `remainder` in radians.
    static func sineAndCosine(quarterTurns: Int, remainder: DD) -> (sine: DD, cosine: DD) {
        let (s, c) = remainder.smallSineAndCosine
        switch ((quarterTurns % 4) + 4) % 4 {
        case 0: return (s, c)
        case 1: return (c, s.negated)
        case 2: return (s.negated, c.negated)
        default: return (c.negated, s)
        }
    }

    /// The sine and cosine of an angle in radians.
    var sineAndCosine: (sine: DD, cosine: DD) {
        let turns = (hi / DD.calculatorHalfPi.hi).rounded()
        guard abs(turns) < 1e15 else { return (DD(sin(hi)), DD(cos(hi))) }
        let remainder = self - DD(turns) * DD.calculatorHalfPi
        return DD.sineAndCosine(quarterTurns: Int(turns.truncatingRemainder(dividingBy: 4)), remainder: remainder)
    }

    var exponential: DD {
        let e = exp(hi)
        return DD(e) + DD(e * lo)
    }

    /// The natural logarithm, taking care close to 1 where the answer is small.
    var logarithm: DD {
        let excess = self - .one
        if abs(excess.hi) < 0.25 {
            return DD(log1p(excess.hi)) + DD(excess.lo / (1 + excess.hi))
        }
        return DD(log(hi)) + DD(lo / hi)
    }

    var arcTangent: DD { DD(atan(hi)) + DD(lo / (1 + hi * hi)) }
}
