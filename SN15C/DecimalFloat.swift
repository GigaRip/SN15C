// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import Foundation

/// An HP-15C number: ±d.ddddddddd × 10^exponent, with a ten-digit mantissa and a
/// two-digit exponent. Arithmetic is exact decimal, rounded half-up to ten digits,
/// not IEEE binary.
struct DecimalFloat: Codable, Equatable {
    var negative = false
    /// Zero, or ten digits in 1_000_000_000...9_999_999_999.
    var mantissa: UInt64 = 0
    /// Power of ten of the leading mantissa digit, -99...99.
    var exponent = 0

    static let zero = DecimalFloat()
    static let one = DecimalFloat(mantissa: 1_000_000_000)
    static let pi = DecimalFloat(mantissa: 3_141_592_654)
    static let largest = DecimalFloat(mantissa: 9_999_999_999, exponent: 99)

    init(negative: Bool = false, mantissa: UInt64 = 0, exponent: Int = 0) {
        self.negative = negative
        self.mantissa = mantissa
        self.exponent = exponent
    }

    /// A whole number.
    init(_ value: Int) {
        self = Self.make(negative: value < 0, coefficient: UInt128(value.magnitude), scale: 0).value
    }

    var isZero: Bool { mantissa == 0 }

    var negated: DecimalFloat {
        isZero ? self : DecimalFloat(negative: !negative, mantissa: mantissa, exponent: exponent)
    }

    var magnitude: DecimalFloat {
        DecimalFloat(negative: false, mantissa: mantissa, exponent: exponent)
    }

    /// -1, 0 or 1.
    var sign: Int { isZero ? 0 : (negative ? -1 : 1) }

    static func pow10(_ n: Int) -> UInt128 {
        (0..<n).reduce(1) { result, _ in result * 10 }
    }

    /// Rounds `coefficient × 10^scale` to ten digits. Overflow clamps to
    /// ±9.999999999 × 10^99; underflow becomes zero. With `limited` false the number is
    /// left past either end of the range.
    static func make(negative: Bool, coefficient: UInt128, scale: Int, limited: Bool = true) -> (value: DecimalFloat, overflow: Bool) {
        guard coefficient != 0 else { return (.zero, false) }
        var coefficient = coefficient
        var scale = scale
        var count = 0
        var probe = coefficient
        while probe != 0 {
            probe /= 10
            count += 1
        }
        if count > 10 {
            let divisor = pow10(count - 10)
            let remainder = coefficient % divisor
            coefficient /= divisor
            if remainder * 2 >= divisor { coefficient += 1 }
            scale += count - 10
            if coefficient == pow10(10) {
                coefficient /= 10
                scale += 1
            }
        } else if count < 10 {
            coefficient *= pow10(10 - count)
            scale -= 10 - count
        }
        let exponent = scale + 9
        if !limited {
            return (DecimalFloat(negative: negative, mantissa: UInt64(coefficient), exponent: exponent), false)
        }
        if exponent > 99 {
            return (DecimalFloat(negative: negative, mantissa: 9_999_999_999, exponent: 99), true)
        }
        if exponent < -99 { return (.zero, false) }
        return (DecimalFloat(negative: negative, mantissa: UInt64(coefficient), exponent: exponent), false)
    }

    // MARK: - Arithmetic

    static func add(_ a: DecimalFloat, _ b: DecimalFloat) -> (value: DecimalFloat, overflow: Bool) {
        if a.isZero { return (b, false) }
        if b.isZero { return (a, false) }
        let (big, small) = a.exponent >= b.exponent ? (a, b) : (b, a)
        let gap = big.exponent - small.exponent
        // Beyond this the smaller operand cannot reach the rounding digit.
        guard gap <= 20 else { return (big, false) }
        let bigCoefficient = UInt128(big.mantissa) * pow10(gap)
        let smallCoefficient = UInt128(small.mantissa)
        let scale = small.exponent - 9
        if big.negative == small.negative {
            return make(negative: big.negative, coefficient: bigCoefficient + smallCoefficient, scale: scale)
        }
        if bigCoefficient >= smallCoefficient {
            return make(negative: big.negative, coefficient: bigCoefficient - smallCoefficient, scale: scale)
        }
        return make(negative: small.negative, coefficient: smallCoefficient - bigCoefficient, scale: scale)
    }

    static func subtract(_ a: DecimalFloat, _ b: DecimalFloat) -> (value: DecimalFloat, overflow: Bool) {
        add(a, b.negated)
    }

    static func multiply(_ a: DecimalFloat, _ b: DecimalFloat) -> (value: DecimalFloat, overflow: Bool) {
        make(
            negative: a.negative != b.negative,
            coefficient: UInt128(a.mantissa) * UInt128(b.mantissa),
            scale: a.exponent + b.exponent - 18)
    }

    /// Returns nil when dividing by zero.
    static func divide(_ a: DecimalFloat, _ b: DecimalFloat) -> (value: DecimalFloat, overflow: Bool)? {
        guard !b.isZero else { return nil }
        return make(
            negative: a.negative != b.negative,
            coefficient: UInt128(a.mantissa) * pow10(20) / UInt128(b.mantissa),
            scale: a.exponent - b.exponent - 20)
    }

    /// Returns nil for a negative argument.
    var squareRoot: DecimalFloat? {
        guard !negative else { return nil }
        guard !isZero else { return .zero }
        var coefficient = UInt128(mantissa)
        var scale = exponent - 9
        if scale % 2 != 0 {
            coefficient *= 10
            scale -= 1
        }
        coefficient *= Self.pow10(20)
        var root = UInt128(Double(coefficient).squareRoot())
        while root * root > coefficient { root -= 1 }
        while (root + 1) * (root + 1) <= coefficient { root += 1 }
        return Self.make(negative: false, coefficient: root, scale: scale / 2 - 10).value
    }

    /// -1, 0 or 1 as `a` is less than, equal to or greater than `b`.
    static func compare(_ a: DecimalFloat, _ b: DecimalFloat) -> Int {
        if a.sign != b.sign { return a.sign < b.sign ? -1 : 1 }
        if a.isZero { return 0 }
        let larger: Int
        if a.exponent != b.exponent {
            larger = a.exponent > b.exponent ? 1 : -1
        } else if a.mantissa != b.mantissa {
            larger = a.mantissa > b.mantissa ? 1 : -1
        } else {
            return 0
        }
        return a.negative ? -larger : larger
    }

    // MARK: - Parts

    /// The whole part, keeping the sign.
    var integerPart: DecimalFloat {
        if exponent < 0 { return .zero }
        guard exponent < 9 else { return self }
        let unit = UInt64(Self.pow10(9 - exponent))
        return DecimalFloat(negative: negative, mantissa: mantissa / unit * unit, exponent: exponent)
    }

    /// What is left after the whole part is taken away, keeping the sign.
    var fractionalPart: DecimalFloat { Self.subtract(self, integerPart).value }

    var isInteger: Bool { fractionalPart.isZero }

    /// The whole part of the magnitude, or nil if it is too large for an Int.
    var integerMagnitude: Int? {
        if exponent < 0 { return 0 }
        guard exponent <= 17 else { return nil }
        if exponent <= 9 { return Int(mantissa / UInt64(Self.pow10(9 - exponent))) }
        return Int(UInt128(mantissa) * Self.pow10(exponent - 9))
    }

    /// The whole part with its sign, or nil if it is too large for an Int.
    var integerValue: Int? { integerMagnitude.map { negative ? -$0 : $0 } }

    /// The mantissa's ten digits rounded to `digits` significant ones.
    func rounded(significantDigits digits: Int) -> DecimalFloat {
        guard !isZero, digits < 10 else { return self }
        let unit = UInt64(Self.pow10(10 - max(digits, 1)))
        let rounded = (mantissa + unit / 2) / unit * unit
        return Self.make(negative: negative, coefficient: UInt128(rounded), scale: exponent - 9).value
    }

    /// Rounded to `places` digits after the decimal point.
    func rounded(decimalPlaces places: Int) -> DecimalFloat {
        guard !isZero else { return self }
        let digits = exponent + 1 + places
        if digits >= 10 { return self }
        if digits < 0 { return .zero }
        if digits == 0 {
            // Only the digit before the first one can come out of the rounding.
            return mantissa >= 5_000_000_000
                ? DecimalFloat(negative: negative, mantissa: 1_000_000_000, exponent: exponent + 1) : .zero
        }
        return rounded(significantDigits: digits)
    }

    // MARK: - Conversion

    var dd: DD {
        guard !isZero else { return .zero }
        let coefficient = DD(Double(mantissa))
        let power = exponent - 9
        let size = power >= 0 ? coefficient * DD.powersOfTen[power] : coefficient / DD.powersOfTen[-power]
        return negative ? size.negated : size
    }

    var double: Double { dd.hi }

    /// The ten-digit number nearest to `value`. Past the largest number it is the
    /// largest number, with `overflow` set; too small to hold, it is zero.
    static func rounded(_ value: DD) -> (value: DecimalFloat, overflow: Bool) {
        guard !value.hi.isNaN else { return (.zero, false) }
        guard value.hi != 0 else { return (.zero, false) }
        let negative = value.hi < 0
        let largest = DecimalFloat(negative: negative, mantissa: 9_999_999_999, exponent: 99)
        guard value.hi.isFinite else { return (largest, true) }
        let size = value.magnitude
        var exponent = Int(log10(size.hi).rounded(.down))
        if exponent > 110 { return (largest, true) }
        if exponent < -110 { return (.zero, false) }

        func scaled(_ exponent: Int) -> DD {
            let power = exponent - 9
            return power >= 0 ? size / DD.powersOfTen[power] : size * DD.powersOfTen[-power]
        }
        var digits = scaled(exponent)
        if digits < DD(1e9) {
            exponent -= 1
            digits = scaled(exponent)
        } else if !(digits < DD(1e10)) {
            exponent += 1
            digits = scaled(exponent)
        }
        var whole = digits.hi.rounded()
        let fraction = (digits.hi - whole) + digits.lo
        if fraction >= 0.5 { whole += 1 } else if fraction < -0.5 { whole -= 1 }
        return make(negative: negative, coefficient: UInt128(whole), scale: exponent - 9)
    }

    static func rounded(_ value: Double) -> (value: DecimalFloat, overflow: Bool) { rounded(DD(value)) }

    // MARK: - Display

    enum Format: String, Codable { case fix, sci, eng }

    /// LCD cells for the number in FIX, SCI or ENG with `places` digits.
    func cells(format: Format, places: Int) -> [LCD.Cell] {
        switch format {
        case .fix:
            if let fixed = fixedParts(places: places) {
                return Self.layout(negative: negative, integer: fixed.integer, fraction: fixed.fraction, exponent: nil)
            }
            return scientificCells(places: places)
        case .sci:
            return scientificCells(places: places)
        case .eng:
            return engineeringCells(places: places)
        }
    }

    /// The number rounded for FIX, or nil if it needs an exponent: too large for the
    /// display, or so small that every digit shown would be zero.
    private func fixedParts(places: Int) -> (integer: String, fraction: String)? {
        if isZero { return ("0", String(repeating: "0", count: places)) }
        guard exponent < 10 else { return nil }
        var places = min(places, 10 - max(exponent + 1, 1))
        let drop = 9 - exponent - places
        guard drop <= 10 else { return nil }
        let divisor = UInt64(Self.pow10(drop))
        let rounded = (mantissa + divisor / 2) / divisor
        guard rounded != 0 else { return nil }
        var text = String(rounded)
        if text.count > 10 {
            guard places > 0 else { return nil }
            text.removeLast()
            places -= 1
        }
        if text.count < places + 1 { text = String(repeating: "0", count: places + 1 - text.count) + text }
        return (String(text.dropLast(places)), String(text.suffix(places)))
    }

    /// Scientific notation rounds to `places` decimals but has room to show only six.
    private func scientificCells(places: Int) -> [LCD.Cell] {
        guard !isZero else {
            return Self.layout(
                negative: false, integer: "0", fraction: String(repeating: "0", count: min(places, 6)),
                exponent: (false, "00"))
        }
        let (digits, exponent, unrounded) = roundedMantissa(significantDigits: places + 1)
        let text = Self.padded(digits, to: 10)
        return Self.layout(
            negative: negative,
            integer: String(text.prefix(1)),
            fraction: String(text.dropFirst().prefix(unrounded ? 6 : min(places, 6))),
            exponent: (exponent < 0, Self.padded(UInt64(abs(exponent)), to: 2)))
    }

    /// Engineering notation shows `places` digits after the first, with the exponent a multiple of three.
    private func engineeringCells(places: Int) -> [LCD.Cell] {
        guard !isZero else {
            return Self.layout(
                negative: false, integer: "0", fraction: String(repeating: "0", count: min(places, 6)),
                exponent: (false, "00"))
        }
        let (digits, exponent, unrounded) = roundedMantissa(significantDigits: places + 1)
        let text = Self.padded(digits, to: 10)
        // Floor division, so that negative exponents also step down to a multiple of three.
        let shown = exponent - ((exponent % 3) + 3) % 3
        let integerDigits = exponent - shown + 1
        let total = unrounded ? 7 : min(max(places + 1, integerDigits), 7)
        return Self.layout(
            negative: negative,
            integer: String(text.prefix(integerDigits)),
            fraction: String(text.dropFirst(integerDigits).prefix(total - integerDigits)),
            exponent: (shown < 0, Self.padded(UInt64(abs(shown)), to: 2)))
    }

    /// The mantissa rounded to a number of significant digits, with the exponent that
    /// goes with it. A number that would round up out of range is left unrounded, and is
    /// then shown with all seven digits the display has room for.
    private func roundedMantissa(significantDigits: Int) -> (digits: UInt64, exponent: Int, unrounded: Bool) {
        let count = min(max(significantDigits, 1), 10)
        let unit = UInt64(Self.pow10(10 - count))
        var digits = (mantissa + unit / 2) / unit * unit
        var exponent = exponent
        if digits >= 10_000_000_000 {
            if exponent == 99 {
                return (mantissa, exponent, true)
            } else {
                digits /= 10
                exponent += 1
            }
        }
        return (digits, exponent, false)
    }

    static func padded(_ value: UInt64, to width: Int) -> String {
        let text = String(value)
        return String(repeating: "0", count: max(0, width - text.count)) + text
    }

    /// Left-justified mantissa with digit separators, plus an optional exponent in the last three cells.
    static func layout(
        negative: Bool, integer: String, fraction: String, exponent: (negative: Bool, digits: String)?,
        showsPoint: Bool = true
    ) -> [LCD.Cell] {
        var cells = [LCD.Cell](repeating: LCD.Cell(), count: LCD.cellCount)
        if negative { cells[0].char = "-" }
        let last = exponent == nil ? 10 : 7
        var position = 1
        let integerDigits = Array(integer)
        for (index, digit) in integerDigits.enumerated() where position <= last {
            cells[position].char = digit
            let remaining = integerDigits.count - 1 - index
            if remaining == 0 {
                cells[position].dot = showsPoint
            } else if remaining % 3 == 0 {
                cells[position].comma = true
            }
            position += 1
        }
        for digit in fraction where position <= last {
            cells[position].char = digit
            position += 1
        }
        if let exponent {
            if exponent.negative { cells[8].char = "-" }
            for (offset, digit) in exponent.digits.suffix(2).enumerated() { cells[9 + offset].char = digit }
        }
        return cells
    }
}

/// Keystrokes of a number while it is being keyed in.
struct NumberEntry: Codable, Equatable {
    /// Digits as typed, with at most one ".".
    var mantissa = ""
    var negative = false
    /// Two exponent digits once EEX has been pressed.
    var exponent: String?
    var exponentNegative = false

    private var parts: (integer: String, fraction: String) {
        let pieces = mantissa.split(separator: ".", omittingEmptySubsequences: false)
        let integer = pieces.first.map(String.init) ?? ""
        return (integer.isEmpty ? "0" : integer, pieces.count > 1 ? String(pieces[1]) : "")
    }

    var digitCount: Int { mantissa.filter(\.isNumber).count }
    var integerDigitCount: Int { parts.integer.count }

    var value: DecimalFloat { evaluated.value }

    /// The number keyed so far, and whether it has gone past 9.999999999 × 10^99.
    var evaluated: (value: DecimalFloat, overflow: Bool) {
        let (integer, fraction) = parts
        var scale = -fraction.count
        if let exponent {
            let power = Int(exponent) ?? 0
            scale += exponentNegative ? -power : power
        }
        let coefficient = UInt128(integer + fraction) ?? 0
        return DecimalFloat.make(negative: negative, coefficient: coefficient, scale: scale)
    }

    var cells: [LCD.Cell] {
        var (integer, fraction) = parts
        if exponent != nil {
            // Digits that would run into the exponent field are hidden but kept.
            integer = String(integer.prefix(7))
            fraction = String(fraction.prefix(7 - integer.count))
        }
        // No decimal point shows until the point key has been pressed.
        return DecimalFloat.layout(
            negative: negative, integer: integer, fraction: fraction,
            exponent: exponent.map { (exponentNegative, $0) }, showsPoint: mantissa.contains("."))
    }
}
