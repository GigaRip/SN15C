// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import Foundation

/// Legends and grid position for one key on the 4 × 10 keyboard.
///
/// Legend strings use a little markup: `{x}` is an italic serif variable,
/// `|I|` an upright serif letter, `[n]` a subscript,
/// `‹x›` an italic serif variable as tall as the capitals beside it,
/// `«x»` a heavier, sturdier italic variable for a key face,
/// a thin space (U+2009) or hair space (U+200A) a small fixed gap,
/// and `<x>` a heavy italic superscript for a key face.
struct KeySpec: Identifiable {
    let key: Key
    let label: String
    let fLabel: String?
    let gLabel: String?
    let row: Int
    let col: Int

    var id: Key { key }

    init(_ key: Key, _ label: String, f: String? = nil, g: String? = nil, row: Int, col: Int) {
        self.key = key
        self.label = label
        self.fLabel = f
        self.gLabel = g
        self.row = row
        self.col = col
    }
}

/// A gold bracket grouping several f-shifted legends (CLEAR).
struct KeyGroup: Identifiable {
    let title: String
    let row: Int
    let firstCol: Int
    let lastCol: Int
    /// True when the keys below also carry their own gold legends under the bracket.
    let hasLabelsBelow: Bool

    var id: String { title }
}

enum KeyLayout {
    static let keys: [KeySpec] = [
        KeySpec(.sqrt, "√«x»", f: "A", g: "‹x›²", row: 0, col: 0),
        KeySpec(.ex, "«e»<x>", f: "B", g: "LN", row: 0, col: 1),
        KeySpec(.tenx, "10<x>", f: "C", g: "LOG", row: 0, col: 2),
        KeySpec(.yx, "«y»<x>", f: "D", g: "%", row: 0, col: 3),
        KeySpec(.inv, "1/«x»", f: "E", g: "Δ%", row: 0, col: 4),
        KeySpec(.chs, "CHS", f: "MATRIX", g: "ABS", row: 0, col: 5),
        KeySpec(.d7, "7", f: "FIX", g: "DEG", row: 0, col: 6),
        KeySpec(.d8, "8", f: "SCI", g: "RAD", row: 0, col: 7),
        KeySpec(.d9, "9", f: "ENG", g: "GRD", row: 0, col: 8),
        KeySpec(.divide, "÷", f: "SOLVE", g: "‹x›≤‹y›", row: 0, col: 9),

        KeySpec(.sst, "SST", f: "LBL", g: "BST", row: 1, col: 0),
        KeySpec(.gto, "GTO", f: "HYP", g: "HYP⁻¹", row: 1, col: 1),
        KeySpec(.sin, "SIN", f: "DIM", g: "SIN⁻¹", row: 1, col: 2),
        KeySpec(.cos, "COS", f: "(\u{200A}i\u{200A})", g: "COS⁻¹", row: 1, col: 3),
        KeySpec(.tan, "TAN", f: "|I|", g: "TAN⁻¹", row: 1, col: 4),
        KeySpec(.eex, "EEX", f: "RESULT", g: "π", row: 1, col: 5),
        KeySpec(.d4, "4", f: "{x}≷", g: "SF", row: 1, col: 6),
        KeySpec(.d5, "5", f: "DSE", g: "CF", row: 1, col: 7),
        KeySpec(.d6, "6", f: "ISG", g: "F?", row: 1, col: 8),
        KeySpec(.multiply, "×", f: "∫[xy]", g: "‹x›=0", row: 1, col: 9),

        KeySpec(.rs, "R/S", f: "PSE", g: "P/R", row: 2, col: 0),
        KeySpec(.gsb, "GSB", f: "Σ", g: "RTN", row: 2, col: 1),
        KeySpec(.rollDown, "R↓", f: "PRGM", g: "R↑", row: 2, col: 2),
        KeySpec(.swap, "«x»≷«y»", f: "REG", g: "RND", row: 2, col: 3),
        KeySpec(.bsp, "←", f: "PREFIX", g: "CL\u{200A}‹x›", row: 2, col: 4),
        KeySpec(.enter, "ENTER", f: "RAN #", g: "LST\u{200A}‹x›", row: 2, col: 5),
        KeySpec(.d1, "1", f: "→R", g: "→P", row: 2, col: 6),
        KeySpec(.d2, "2", f: "→H.MS", g: "→H", row: 2, col: 7),
        KeySpec(.d3, "3", f: "→RAD", g: "→DEG", row: 2, col: 8),
        KeySpec(.subtract, "−", f: "Re≷Im", g: "TEST", row: 2, col: 9),

        KeySpec(.on, "ON", row: 3, col: 0),
        KeySpec(.shiftF, "f", row: 3, col: 1),
        KeySpec(.shiftG, "g", row: 3, col: 2),
        KeySpec(.sto, "STO", f: "FRAC", g: "INT", row: 3, col: 3),
        KeySpec(.rcl, "RCL", f: "USER", g: "MEM", row: 3, col: 4),
        KeySpec(.d0, "0", f: "{x}\u{2009}!", g: "{x̄}", row: 3, col: 6),
        KeySpec(.dot, "•", f: "{ŷ}\u{200A},\u{200A}{r}", g: "s", row: 3, col: 7),
        KeySpec(.sigmaPlus, "Σ+", f: "L.R.", g: "Σ−", row: 3, col: 8),
        KeySpec(.add, "+", f: "P\u{2009}{y}\u{200A},\u{200A}{x}", g: "C\u{200A}{y}\u{200A},\u{200A}{x}", row: 3, col: 9),
    ]

    static let groups: [KeyGroup] = [
        KeyGroup(title: "CLEAR", row: 2, firstCol: 1, lastCol: 4, hasLabelsBelow: true),
    ]
}
