// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import Foundation

/// A function that takes no further keys: one press, or a prefix and one press.
enum Fn: String, Codable, CaseIterable {
    case sqrt, exp, tenX, power, reciprocal, sin, cos, tan, add, subtract, multiply, divide
    case rollDown, swap, sigmaPlus, runStop
    case pse, clearSigma, clearReg, random, toRectangular, toHMS, toRadians, reIm, frac
    case factorial, yHat, linearRegression, permutations, complexI
    case square, ln, log, percent, deltaPercent, abs, deg, rad, grad, xLessEqualY
    case asin, acos, atan, pi, xEqualZero, rtn, rollUp, round, lastX, toPolar, toHours
    case toDegrees, int, mean, standardDeviation, sigmaMinus, combinations

    static let plain: [Key: Fn] = [
        .sqrt: .sqrt, .ex: .exp, .tenx: .tenX, .yx: .power, .inv: .reciprocal,
        .sin: .sin, .cos: .cos, .tan: .tan, .add: .add, .subtract: .subtract,
        .multiply: .multiply, .divide: .divide, .rollDown: .rollDown, .swap: .swap,
        .sigmaPlus: .sigmaPlus, .rs: .runStop,
    ]
    static let gold: [Key: Fn] = [
        .rs: .pse, .gsb: .clearSigma, .swap: .clearReg, .enter: .random, .d1: .toRectangular,
        .d2: .toHMS, .d3: .toRadians, .subtract: .reIm, .sto: .frac, .d0: .factorial,
        .dot: .yHat, .sigmaPlus: .linearRegression, .add: .permutations, .tan: .complexI,
    ]
    static let blue: [Key: Fn] = [
        .sqrt: .square, .ex: .ln, .tenx: .log, .yx: .percent, .inv: .deltaPercent, .chs: .abs,
        .d7: .deg, .d8: .rad, .d9: .grad, .divide: .xLessEqualY, .sin: .asin, .cos: .acos,
        .tan: .atan, .eex: .pi, .multiply: .xEqualZero, .gsb: .rtn, .rollDown: .rollUp,
        .swap: .round, .enter: .lastX, .d1: .toPolar, .d2: .toHours, .d3: .toDegrees,
        .sto: .int, .d0: .mean, .dot: .standardDeviation, .sigmaPlus: .sigmaMinus,
        .add: .combinations,
    ]

    private static let allCodes: [Fn: [String]] = {
        var codes: [Fn: [String]] = [:]
        for (key, fn) in plain { codes[fn] = [key.keycode] }
        for (key, fn) in gold { codes[fn] = ["42", key.keycode] }
        for (key, fn) in blue { codes[fn] = ["43", key.keycode] }
        return codes
    }()

    var codes: [String] { Self.allCodes[self] ?? [] }

    /// The functions that leave stack lift as it was.
    var isNeutral: Bool {
        switch self {
        case .deg, .rad, .grad, .runStop, .pse, .clearReg, .clearSigma: true
        default: false
        }
    }
}

/// How a storage instruction names where the number is kept.
enum Register: Codable, Equatable {
    /// R0 to R9, and R.0 to R.9 as 10 to 19.
    case direct(Int)
    /// The Index register itself.
    case index
    /// The register, or matrix, that the Index register points to.
    case indirect
    /// The element of matrix A to E that R0 and R1 point to.
    case matrix(Int)

    var code: String {
        switch self {
        case .direct(let number): Op.digitCode(number)
        case .index: "25"
        case .indirect: "24"
        case .matrix(let index): String(11 + index)
        }
    }
}

/// What DIM and RCL DIM are applied to.
enum Dimension: Codable, Equatable {
    case matrix(Int)
    /// The matrix whose descriptor is in the Index register.
    case index
    /// DIM (i): the number of data storage registers.
    case registers

    var code: String {
        switch self {
        case .matrix(let index): String(11 + index)
        case .index: "25"
        case .registers: "24"
        }
    }
}

enum Arithmetic: String, Codable {
    case add, subtract, multiply, divide

    var code: String {
        switch self {
        case .add: "40"
        case .subtract: "30"
        case .multiply: "20"
        case .divide: "10"
        }
    }
}

enum Trig: String, Codable {
    case sin, cos, tan

    var code: String {
        switch self {
        case .sin: "23"
        case .cos: "24"
        case .tan: "25"
        }
    }
}

/// One whole instruction, decoded from the keys that make it up.
///
/// Labels are numbered 0–9, then 10–19 for .0 to .9, then 20–24 for A to E, the same
/// numbering the Index register uses for indirect branching. Where an instruction can
/// take its number from the Index register instead, that is `nil`.
enum Op: Codable, Equatable {
    case digit(Int), dot, eex, chs, enter, clx
    case fn(Fn)
    case sto(Register, Arithmetic?), rcl(Register, Arithmetic?)
    /// STO g and RCL g: the element whose row and column are in Y and X. `nil` is the matrix in the Index register.
    case stoElement(Int?), rclElement(Int?)
    case stoMatrix(Int), rclMatrix(Int)
    case stoResult, rclResult, stoRandom, rclRandom, rclSigma
    case dim(Dimension), rclDim(Dimension)
    case exchange(Register), dse(Register), isg(Register)
    case display(DecimalFloat.Format, Int?)
    case setFlag(Int?), clearFlag(Int?), testFlag(Int?)
    case test(Int)
    case matrix(Int)
    case result(Int)
    case label(Int), gto(Int?), gsb(Int?)
    case solve(Int), integrate(Int)
    case hyperbolic(Trig), inverseHyperbolic(Trig)

    // The rest cannot be recorded in a program.
    case backspace, gotoLine(Int), sst, bst, programMode, clearProgram, clearPrefix, memory, user, imaginary

    enum Parse {
        case incomplete
        case invalid
        case op(Op)
    }

    var isProgrammable: Bool {
        switch self {
        case .backspace, .gotoLine, .sst, .bst, .programMode, .clearProgram, .clearPrefix, .memory, .user, .imaginary:
            false
        default: true
        }
    }

    /// True for the instructions that leave stack lift as it was.
    var isNeutral: Bool {
        switch self {
        case .fn(let fn): fn.isNeutral
        case .display: true
        default: false
        }
    }

    /// True for the matrix-element instructions that step R0 and R1 in User mode.
    var stepsInUserMode: Bool {
        switch self {
        case .sto(.matrix, nil), .rcl(.matrix, nil), .sto(.indirect, nil), .rcl(.indirect, nil): true
        default: false
        }
    }

    // MARK: - Decoding keys

    /// Decides whether the keys pressed so far form a whole instruction or only the start of one.
    static func classify(_ keys: [Key], user: Bool) -> Parse {
        let rest = keys.dropFirst()
        switch keys[0] {
        case .shiftF:
            guard let key = rest.first else { return .incomplete }
            return gold(key, rest.dropFirst(), user: user)
        case .shiftG:
            guard let key = rest.first else { return .incomplete }
            return blue(key, rest.dropFirst())
        default:
            return plain(keys[0], rest, user: user)
        }
    }

    private static func plain(_ key: Key, _ rest: ArraySlice<Key>, user: Bool) -> Parse {
        if let digit = key.digit { return .op(.digit(digit)) }
        if let letter = key.letter, user { return .op(.gsb(20 + letter)) }
        switch key {
        case .dot: return .op(.dot)
        case .eex: return .op(.eex)
        case .chs: return .op(.chs)
        case .enter: return .op(.enter)
        case .bsp: return .op(.backspace)
        case .sst: return .op(.sst)
        case .gto:
            guard let next = rest.first else { return .incomplete }
            if next == .chs {
                // GTO CHS nnn goes to a line number.
                var line = 0
                for digitKey in rest.dropFirst() {
                    guard let digit = digitKey.digit else { return .invalid }
                    line = line * 10 + digit
                }
                return rest.count == 4 ? .op(.gotoLine(line)) : .incomplete
            }
            if next == .tan { return .op(.gto(nil)) }
            return label(rest) { .gto($0) }
        case .gsb:
            guard let next = rest.first else { return .incomplete }
            if next == .tan { return .op(.gsb(nil)) }
            return label(rest) { .gsb($0) }
        case .sto, .rcl:
            return storage(storing: key == .sto, rest)
        default:
            guard let fn = Fn.plain[key] else { return .invalid }
            return .op(.fn(fn))
        }
    }

    private static func storage(storing: Bool, _ rest: ArraySlice<Key>) -> Parse {
        guard let next = rest.first else { return .incomplete }
        let tail = rest.dropFirst()
        switch next {
        case .add, .subtract, .multiply, .divide:
            let arithmetic: Arithmetic =
                next == .add ? .add : next == .subtract ? .subtract : next == .multiply ? .multiply : .divide
            return register(tail) { storing ? .sto($0, arithmetic) : .rcl($0, arithmetic) }
        case .shiftG:
            guard let key = tail.first else { return .incomplete }
            if let letter = key.letter { return .op(storing ? .stoElement(letter) : .rclElement(letter)) }
            if key == .cos { return .op(storing ? .stoElement(nil) : .rclElement(nil)) }
            return .invalid
        case .chs:
            guard let key = tail.first else { return .incomplete }
            guard let letter = key.letter else { return .invalid }
            return .op(storing ? .stoMatrix(letter) : .rclMatrix(letter))
        case .eex:
            return .op(storing ? .stoResult : .rclResult)
        case .enter:
            return .op(storing ? .stoRandom : .rclRandom)
        case .sin where !storing:
            return dimension(tail) { .rclDim($0) }
        case .sigmaPlus where !storing:
            return .op(.rclSigma)
        default:
            return register(rest) { storing ? .sto($0, nil) : .rcl($0, nil) }
        }
    }

    private static func gold(_ key: Key, _ rest: ArraySlice<Key>, user: Bool) -> Parse {
        if let letter = key.letter {
            // In User mode the gold shift gives these five keys their primary functions back.
            if user, let fn = Fn.plain[key] { return .op(.fn(fn)) }
            return .op(.gsb(20 + letter))
        }
        switch key {
        case .chs: return digit(rest) { .matrix($0) }
        case .d7: return digitOrIndex(rest) { .display(.fix, $0) }
        case .d8: return digitOrIndex(rest) { .display(.sci, $0) }
        case .d9: return digitOrIndex(rest) { .display(.eng, $0) }
        case .divide: return label(rest) { .solve($0) }
        case .multiply: return label(rest) { .integrate($0) }
        case .sst: return label(rest) { .label($0) }
        case .gto: return trig(rest) { .hyperbolic($0) }
        case .sin: return dimension(rest) { .dim($0) }
        case .cos: return .op(.imaginary)
        case .eex:
            guard let next = rest.first else { return .incomplete }
            guard let letter = next.letter else { return .invalid }
            return .op(.result(letter))
        case .d4: return register(rest) { .exchange($0) }
        case .d5: return register(rest) { .dse($0) }
        case .d6: return register(rest) { .isg($0) }
        case .rollDown: return .op(.clearProgram)
        case .bsp: return .op(.clearPrefix)
        case .rcl: return .op(.user)
        default:
            guard let fn = Fn.gold[key] else { return .invalid }
            return .op(.fn(fn))
        }
    }

    private static func blue(_ key: Key, _ rest: ArraySlice<Key>) -> Parse {
        switch key {
        case .gto: return trig(rest) { .inverseHyperbolic($0) }
        case .d4: return digitOrIndex(rest) { .setFlag($0) }
        case .d5: return digitOrIndex(rest) { .clearFlag($0) }
        case .d6: return digitOrIndex(rest) { .testFlag($0) }
        case .subtract: return digit(rest) { .test($0) }
        case .sst: return .op(.bst)
        case .rs: return .op(.programMode)
        case .rcl: return .op(.memory)
        case .bsp: return .op(.clx)
        default:
            guard let fn = Fn.blue[key] else { return .invalid }
            return .op(.fn(fn))
        }
    }

    /// A label: a digit, a point and a digit, or a letter key.
    private static func label(_ keys: ArraySlice<Key>, _ make: (Int) -> Op) -> Parse {
        guard let key = keys.first else { return .incomplete }
        if let digit = key.digit { return .op(make(digit)) }
        if let letter = key.letter { return .op(make(20 + letter)) }
        guard key == .dot else { return .invalid }
        guard let next = keys.dropFirst().first else { return .incomplete }
        guard let digit = next.digit else { return .invalid }
        return .op(make(10 + digit))
    }

    /// A storage register: a digit, a point and a digit, I, (i), or a matrix's letter.
    private static func register(_ keys: ArraySlice<Key>, _ make: (Register) -> Op) -> Parse {
        guard let key = keys.first else { return .incomplete }
        if let digit = key.digit { return .op(make(.direct(digit))) }
        if let letter = key.letter { return .op(make(.matrix(letter))) }
        if key == .tan { return .op(make(.index)) }
        if key == .cos { return .op(make(.indirect)) }
        guard key == .dot else { return .invalid }
        guard let next = keys.dropFirst().first else { return .incomplete }
        guard let digit = next.digit else { return .invalid }
        return .op(make(.direct(10 + digit)))
    }

    private static func dimension(_ keys: ArraySlice<Key>, _ make: (Dimension) -> Op) -> Parse {
        guard let key = keys.first else { return .incomplete }
        if let letter = key.letter { return .op(make(.matrix(letter))) }
        if key == .tan { return .op(make(.index)) }
        if key == .cos { return .op(make(.registers)) }
        return .invalid
    }

    private static func digit(_ keys: ArraySlice<Key>, _ make: (Int) -> Op) -> Parse {
        guard let key = keys.first else { return .incomplete }
        guard let digit = key.digit else { return .invalid }
        return .op(make(digit))
    }

    private static func digitOrIndex(_ keys: ArraySlice<Key>, _ make: (Int?) -> Op) -> Parse {
        guard let key = keys.first else { return .incomplete }
        if key == .tan { return .op(make(nil)) }
        guard let digit = key.digit else { return .invalid }
        return .op(make(digit))
    }

    private static func trig(_ keys: ArraySlice<Key>, _ make: (Trig) -> Op) -> Parse {
        guard let key = keys.first else { return .incomplete }
        switch key {
        case .sin: return .op(make(.sin))
        case .cos: return .op(make(.cos))
        case .tan: return .op(make(.tan))
        default: return .invalid
        }
    }

    // MARK: - Keycodes

    /// A register number or label as a keycode: `5`, or `.5` for 15.
    static func digitCode(_ number: Int) -> String {
        number < 10 ? String(number) : "." + String(number - 10)
    }

    private static func labelCode(_ label: Int?) -> String {
        guard let label else { return "25" }
        return label >= 20 ? String(11 + label - 20) : digitCode(label)
    }

    private static func numberCode(_ number: Int?) -> String {
        number.map(String.init) ?? "25"
    }

    /// The keycodes shown for the instruction in Program mode. A code that begins with
    /// a point is a digit with the point in front of it.
    var codes: [String] {
        switch self {
        case .digit(let digit): return [String(digit)]
        case .dot: return ["48"]
        case .eex: return ["26"]
        case .chs: return ["16"]
        case .enter: return ["36"]
        case .clx: return ["43", "35"]
        case .fn(let fn): return fn.codes
        case .sto(let register, let arithmetic): return ["44"] + (arithmetic.map { [$0.code] } ?? []) + [register.code]
        case .rcl(let register, let arithmetic): return ["45"] + (arithmetic.map { [$0.code] } ?? []) + [register.code]
        case .stoElement(let matrix): return ["44", "43", matrix.map { String(11 + $0) } ?? "24"]
        case .rclElement(let matrix): return ["45", "43", matrix.map { String(11 + $0) } ?? "24"]
        case .stoMatrix(let matrix): return ["44", "16", String(11 + matrix)]
        case .rclMatrix(let matrix): return ["45", "16", String(11 + matrix)]
        case .stoResult: return ["44", "26"]
        case .rclResult: return ["45", "26"]
        case .stoRandom: return ["44", "36"]
        case .rclRandom: return ["45", "36"]
        case .rclSigma: return ["45", "49"]
        case .dim(let dimension): return ["42", "23", dimension.code]
        case .rclDim(let dimension): return ["45", "23", dimension.code]
        case .exchange(let register): return ["42", "4", register.code]
        case .dse(let register): return ["42", "5", register.code]
        case .isg(let register): return ["42", "6", register.code]
        case .display(let format, let places):
            return ["42", format == .fix ? "7" : format == .sci ? "8" : "9", Self.numberCode(places)]
        case .setFlag(let flag): return ["43", "4", Self.numberCode(flag)]
        case .clearFlag(let flag): return ["43", "5", Self.numberCode(flag)]
        case .testFlag(let flag): return ["43", "6", Self.numberCode(flag)]
        case .test(let test): return ["43", "30", String(test)]
        case .matrix(let function): return ["42", "16", String(function)]
        case .result(let matrix): return ["42", "26", String(11 + matrix)]
        case .label(let label): return ["42", "21", Self.labelCode(label)]
        case .gto(let label): return ["22", Self.labelCode(label)]
        case .gsb(let label): return ["32", Self.labelCode(label)]
        case .solve(let label): return ["42", "10", Self.labelCode(label)]
        case .integrate(let label): return ["42", "20", Self.labelCode(label)]
        case .hyperbolic(let trig): return ["42", "22", trig.code]
        case .inverseHyperbolic(let trig): return ["43", "22", trig.code]
        default: return []
        }
    }

    /// Bytes of program memory the instruction takes: one, except for those the handbook lists as two.
    func byteCount(user: Bool) -> Int {
        switch self {
        case .label(let label), .gto(let label?), .gsb(let label?): return (10...19).contains(label) ? 2 : 1
        case .setFlag, .clearFlag, .testFlag, .display, .solve, .integrate, .matrix, .stoMatrix: return 2
        case .exchange(let register), .dse(let register), .isg(let register):
            if case .direct(let number) = register, number < 2 { return 1 }
            if case .direct = register { return 2 }
            if case .matrix = register { return 2 }
            return 1
        case .sto(_, .some), .rcl(_, .some): return 2
        case .sto(.matrix, nil), .rcl(.matrix, nil), .sto(.indirect, nil), .rcl(.indirect, nil): return user ? 2 : 1
        case .stoElement(nil), .rclElement(nil): return 2
        default: return 1
        }
    }
}
