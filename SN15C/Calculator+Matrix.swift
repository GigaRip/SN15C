// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import Foundation

/// One of the five matrices, A to E. Elements are held row by row.
struct Matrix: Codable, Equatable {
    var rows = 0
    var columns = 0
    var elements: [DecimalFloat] = []
    /// Set when the elements are an LU decomposition, with the row exchanges that went with it.
    var pivots: [Int]?

    var isLU: Bool { pivots != nil }
    var isSquare: Bool { rows == columns }

    subscript(row: Int, column: Int) -> DecimalFloat {
        get { elements[(row - 1) * columns + column - 1] }
        set { elements[(row - 1) * columns + column - 1] = newValue }
    }
}

/// Matrix functions.
extension Calculator {
    private static let argument = CalcError(code: 11)
    private static let names: [Character] = ["A", "b", "C", "d", "E"]

    // MARK: - Dimensions and memory

    /// Changes a matrix's dimensions. Elements keep their order, row by row: extra ones are
    /// dropped from the end and new ones are zero. Error 10 if the pool hasn't the registers.
    mutating func redimension(_ index: Int, rows: Int, columns: Int) throws {
        let count = rows * columns
        guard count - matrices[index].elements.count <= uncommittedRegisters else { throw CalcError(code: 10) }
        var elements = Array(matrices[index].elements.prefix(count))
        elements += [DecimalFloat](repeating: .zero, count: count - elements.count)
        matrices[index] = Matrix(rows: count == 0 ? 0 : rows, columns: count == 0 ? 0 : columns, elements: elements)
    }

    /// Stores a whole matrix of results, redimensioning the matrix to fit.
    private mutating func assign(_ index: Int, rows: Int, columns: Int, _ values: [DD], pivots: [Int]? = nil) throws {
        try assign(index, rows: rows, columns: columns, values.map { rounded($0) }, pivots: pivots)
    }

    private mutating func assign(_ index: Int, rows: Int, columns: Int, _ elements: [DecimalFloat], pivots: [Int]? = nil) throws {
        let count = rows * columns
        guard count - matrices[index].elements.count <= uncommittedRegisters else { throw CalcError(code: 10) }
        // A matrix of one element is its own LU decomposition, and isn't marked as one.
        matrices[index] = Matrix(rows: rows, columns: columns, elements: elements, pivots: count == 1 ? nil : pivots)
    }

    private func matrixInIndex() throws -> Int {
        guard case .matrix(let index) = indexRegister else { throw Self.argument }
        return index
    }

    /// DIM: y rows and x columns for a matrix, or the number of the highest data register for DIM (i).
    mutating func setDimensions(_ dimension: Dimension) throws {
        switch dimension {
        case .matrix(let index):
            try resize(index)
        case .index:
            try resize(matrixInIndex())
        case .registers:
            guard let requested = try number(x).integerMagnitude, requested <= 65 else { throw CalcError(code: 10) }
            let highest = max(requested, 1)
            guard dataRegisters - highest + uncommittedRegisters >= 0 else { throw CalcError(code: 10) }
            // Registers that leave the data storage pool lose what they held.
            if highest < dataRegisters {
                for index in (highest + 1)...dataRegisters { registers[index] = .zero }
            }
            dataRegisters = highest
        }
    }

    private mutating func resize(_ index: Int) throws {
        // A zero for either is no matrix at all, whatever the other holds.
        for value in [x, y] {
            if case .number(let number) = value, number.isZero { return try redimension(index, rows: 0, columns: 0) }
        }
        // Otherwise each has at most two digits before the decimal point, the rows looked at first.
        guard let rows = try number(y).integerMagnitude, rows < 100 else { throw CalcError(code: 10) }
        guard let columns = try number(x).integerMagnitude, columns < 100 else { throw CalcError(code: 10) }
        try redimension(index, rows: rows, columns: columns)
    }

    /// RCL DIM: rows into Y and columns into X.
    mutating func recallDimensions(_ dimension: Dimension) throws {
        let index: Int
        switch dimension {
        case .matrix(let named): index = named
        case .index: index = try matrixInIndex()
        case .registers:
            push(.number(DecimalFloat(dataRegisters)))
            return
        }
        pushPair(x: .number(DecimalFloat(matrices[index].columns)), y: .number(DecimalFloat(matrices[index].rows)))
    }

    // MARK: - Elements

    private func elementIndex(_ matrix: Int?) throws -> (matrix: Int, row: Int, column: Int) {
        let index = try matrix ?? matrixInIndex()
        guard let row = try number(y).integerMagnitude, let column = try number(x).integerMagnitude,
              row >= 1, column >= 1, row <= matrices[index].rows, column <= matrices[index].columns
        else { throw CalcError(code: 3) }
        return (index, row, column)
    }

    /// The storage register that STO g (i) and RCL g (i) use when the Index register holds
    /// a number and not a matrix: the row and column in the stack are passed over all the same.
    private func registerInIndex(_ matrix: Int?) throws -> Int? {
        guard matrix == nil, case .number = indexRegister else { return nil }
        let register = try indexMagnitude()
        try checkRegister(register)
        return register
    }

    /// STO g: the value in Z goes to the element at row y, column x, and comes down to X.
    @discardableResult
    mutating func storeElementByStack(_ matrix: Int?, inProgram: Bool = true) throws -> Transient? {
        var shown: Transient?
        if let register = try registerInIndex(matrix) {
            registers[register] = z
        } else {
            let (index, row, column) = try elementIndex(matrix)
            shown = .element(index, row, column)
            // The name shows even if what is in Z can't be stored.
            if !inProgram { transient = shown }
            let value = try number(z)
            matrices[index][row, column] = value
        }
        x = z
        xi = zi
        y = t
        yi = ti
        z = t
        zi = ti
        return shown
    }

    /// RCL g: the element at row y, column x replaces them in X.
    @discardableResult
    mutating func recallElementByStack(_ matrix: Int?) throws -> Transient? {
        var shown: Transient?
        if let register = try registerInIndex(matrix) {
            x = registers[register]
        } else {
            let (index, row, column) = try elementIndex(matrix)
            x = .number(matrices[index][row, column])
            shown = .element(index, row, column)
        }
        // The imaginary stack drops whole: X takes the imaginary part that was in Y.
        xi = yi
        y = z
        yi = zi
        z = t
        zi = ti
        return shown
    }

    /// STO MATRIX: copies the matrix whose descriptor is in X, or stores the number in X in every element.
    mutating func storeMatrix(_ index: Int) throws {
        switch x {
        case .matrix(let source):
            guard source != index else { return }
            let copy = matrices[source]
            guard copy.elements.count - matrices[index].elements.count <= uncommittedRegisters else {
                throw CalcError(code: 10)
            }
            matrices[index] = copy
        case .number(let value):
            matrices[index].elements = [DecimalFloat](repeating: value, count: matrices[index].elements.count)
            matrices[index].pivots = nil
        }
    }

    mutating func negateMatrix(_ index: Int) {
        matrices[index].elements = matrices[index].elements.map(\.negated)
    }

    // MARK: - Arithmetic

    private func values(_ index: Int) -> [DD] { matrices[index].elements.map(\.dd) }

    /// Rounds a thirteen-digit result to the ten digits of a stored number. One past the
    /// largest number becomes the largest and sets flag 9, as an answer in X does.
    private mutating func stored(_ value: Extended) -> DecimalFloat { checked(value.result) }

    /// + − × ÷ with a matrix descriptor in X, Y or both. The answer goes to the result matrix.
    mutating func matrixArithmetic(_ operation: Arithmetic) throws {
        let result = resultMatrix
        let before = resultDescriptor
        var shown = true
        defer { if !running, shown { transient = before } }
        switch (y, x) {
        case (.matrix(let a), .number(let scalar)):
            let s = scalar.dd
            if operation == .divide, scalar.isZero {
                // Dividing by a zero number is refused before the result matrix is looked at.
                shown = false
                throw CalcError(code: 0)
            }
            let values = values(a).map { element -> DD in
                switch operation {
                case .add: element + s
                case .subtract: element - s
                case .multiply: element * s
                case .divide: element / s
                }
            }
            try assign(result, rows: matrices[a].rows, columns: matrices[a].columns, values)
        case (.number(let scalar), .matrix(let b)):
            let s = scalar.dd
            if operation == .divide {
                if matrices[b].rows == 1, matrices[b].columns == 1, matrices[b].elements[0].isZero {
                    // A single zero element is divided by as a number is. The result matrix
                    // has been given it by then.
                    try assign(result, rows: 1, columns: 1, [DecimalFloat.zero])
                    throw CalcError(code: 0)
                }
                try assign(result, rows: matrices[b].rows, columns: matrices[b].columns, try inverse(of: b, times: scalar))
            } else {
                let values = values(b).map { element -> DD in
                    switch operation {
                    case .add: s + element
                    case .subtract: s - element
                    default: s * element
                    }
                }
                try assign(result, rows: matrices[b].rows, columns: matrices[b].columns, values)
            }
        case (.matrix(let a), .matrix(let b)):
            let left = matrices[a], right = matrices[b]
            switch operation {
            case .add, .subtract:
                guard left.rows == right.rows, left.columns == right.columns else { throw Self.argument }
                let values = zip(values(a), values(b)).map { operation == .add ? $0 + $1 : $0 - $1 }
                try assign(result, rows: left.rows, columns: left.columns, values)
            case .multiply:
                guard left.columns == right.rows, result != a, result != b else { throw Self.argument }
                try assign(result, rows: left.rows, columns: right.columns, product(left, right))
            case .divide:
                // X⁻¹Y, by solving with the LU decomposition of X, which replaces X.
                guard right.isSquare, right.rows == left.rows, result != b else { throw Self.argument }
                // A single element is divided by as a number is, with no substitute for zero.
                if right.rows == 1, right.elements[0].isZero {
                    // The result matrix has been given the dividend by then, and Y the
                    // divisor's descriptor.
                    try assign(result, rows: 1, columns: left.columns, left.elements)
                    y = .matrix(b)
                    throw CalcError(code: 0)
                }
                let (lu, pivots) = decomposition(of: b)
                let n = right.rows
                var values = [DecimalFloat](repeating: .zero, count: n * left.columns)
                for column in 0..<left.columns {
                    let solution = solve(lu, pivots, (0..<n).map { left.elements[$0 * left.columns + column] }, n)
                    for row in 0..<n { values[row * left.columns + column] = solution[row] }
                }
                try assign(result, rows: n, columns: left.columns, values)
                if result != b { try assign(b, rows: n, columns: n, lu, pivots: pivots) }
            }
        default:
            return
        }
        binary(.matrix(result))
    }

    /// The product of two matrices, each sum of products accumulated to thirteen digits.
    private mutating func product(_ left: Matrix, _ right: Matrix, transposingLeft: Bool = false) -> [DecimalFloat] {
        extendedProduct(left, right, transposingLeft: transposingLeft).map { stored($0) }
    }

    /// The elements of a product as the machine has them before they are stored: each a
    /// sum of thirteen-digit products, taken in order.
    private func extendedProduct(_ left: Matrix, _ right: Matrix, transposingLeft: Bool = false) -> [Extended] {
        let rows = transposingLeft ? left.columns : left.rows
        let inner = transposingLeft ? left.rows : left.columns
        var values: [Extended] = []
        for row in 0..<rows {
            for column in 0..<right.columns {
                var sum = Extended.zero
                for k in 0..<inner {
                    let a = transposingLeft ? left.elements[k * left.columns + row] : left.elements[row * left.columns + k]
                    sum = sum + Extended(a) * Extended(right.elements[k * right.columns + column])
                }
                values.append(sum)
            }
        }
        return values
    }

    /// 1/x on a matrix descriptor: the inverse goes to the result matrix.
    mutating func invertMatrix(_ index: Int) throws {
        let before = resultDescriptor
        if matrices[index].rows == 1, matrices[index].columns == 1, matrices[index].elements[0].isZero {
            // A single zero element is divided into as a number is, with no substitute for
            // it. The result matrix has been given it by then.
            try assign(resultMatrix, rows: 1, columns: 1, [DecimalFloat.zero])
            if !running { transient = before }
            throw CalcError(code: 0)
        }
        let inverse = try inverse(of: index)
        try assign(resultMatrix, rows: matrices[index].rows, columns: matrices[index].columns, inverse)
        if !running { transient = before }
        unary(.matrix(resultMatrix))
    }

    /// The inverse, or with `times` that multiple of it. As on the HP-15C, U and L are
    /// each inverted and the two inverses multiplied, and the row exchanges are then undone
    /// as column exchanges. Every element is rounded to ten digits as it is found.
    private mutating func inverse(of index: Int, times scalar: DecimalFloat = .one) throws -> [DecimalFloat] {
        let matrix = matrices[index]
        guard matrix.isSquare else { throw Self.argument }
        let n = matrix.rows
        let (lu, pivots) = decomposition(of: index)
        // The inverse of U, a column at a time by back-substitution.
        var upper = [DecimalFloat](repeating: .zero, count: n * n)
        for k in 0..<n {
            upper[k * n + k] = stored(Extended(.one) / Extended(lu[k * n + k]))
            for row in stride(from: k - 1, through: 0, by: -1) {
                var sum = Extended.zero
                for j in (row + 1)...k { sum = sum + Extended(lu[row * n + j]) * Extended(upper[j * n + k]) }
                upper[row * n + k] = stored(sum / Extended(lu[row * n + row])).negated
            }
        }
        // The inverse of L, which like L has ones on its diagonal. A one is not multiplied
        // by: the element it would multiply is added as it stands, after the products. The
        // order matters to the last digit once there are three numbers to add.
        var lower = [DecimalFloat](repeating: .zero, count: n * n)
        for k in 0..<n {
            lower[k * n + k] = .one
            for row in (k + 1)..<max(n, k + 1) {
                var sum = Extended.zero
                for j in (k + 1)..<row { sum = sum + Extended(lu[row * n + j]) * Extended(lower[j * n + k]) }
                sum = sum + Extended(lu[row * n + k])
                lower[row * n + k] = stored(sum).negated
            }
        }
        var x = [DecimalFloat](repeating: .zero, count: n * n)
        for row in 0..<n {
            for column in 0..<n {
                var sum = Extended.zero
                // Below the diagonal of the inverse of L every term is a product.
                let first = max(row, column + 1)
                for j in first..<max(n, first) { sum = sum + Extended(upper[row * n + j]) * Extended(lower[j * n + column]) }
                if column >= row { sum = sum + Extended(upper[row * n + column]) }
                x[row * n + column] = stored(sum)
            }
        }
        for k in stride(from: n - 1, through: 0, by: -1) where pivots[k] != k {
            for row in 0..<n { x.swapAt(row * n + k, row * n + pivots[k]) }
        }
        if scalar != .one { x = x.map { stored(Extended($0) * Extended(scalar)) } }
        return x
    }

    /// The LU decomposition of a square matrix by the Doolittle method, with partial
    /// pivoting: the multipliers of L below the diagonal and U on and above it, and the
    /// row each step exchanged with. A matrix already in LU form is used as it stands.
    /// Sums of products are carried to thirteen digits and each element is rounded to ten
    /// as it is stored. A zero pivot is replaced by a very small number, so that a
    /// singular matrix still gives an answer.
    private mutating func decomposition(of index: Int) -> (lu: [DecimalFloat], pivots: [Int]) {
        let matrix = matrices[index]
        let n = matrix.rows
        var lu = matrix.elements
        if let pivots = matrix.pivots { return (lu, pivots) }
        var pivots = [Int](repeating: 0, count: n)
        // The size of the largest element of each column sets the size of its substitute pivot.
        let scales = (0..<n).map { column -> Int? in
            (0..<n).compactMap { lu[$0 * n + column].isZero ? nil : lu[$0 * n + column].exponent }.max()
        }
        /// The element less the products of the L and U elements already found for it.
        func reduced(_ row: Int, _ column: Int, _ count: Int) -> Extended {
            var sum = Extended.zero
            for j in 0..<count { sum = sum + Extended(lu[row * n + j]) * Extended(lu[j * n + column]) }
            return Extended(lu[row * n + column]) - sum
        }
        for k in 0..<n {
            var pivot = k
            var largest = DecimalFloat.zero
            for row in k..<n {
                let value = stored(reduced(row, k, k))
                lu[row * n + k] = value
                if largest.dd < value.magnitude.dd {
                    largest = value.magnitude
                    pivot = row
                }
            }
            pivots[k] = pivot
            if pivot != k {
                for column in 0..<n { lu.swapAt(k * n + column, pivot * n + column) }
            }
            if lu[k * n + k].isZero {
                lu[k * n + k] = DecimalFloat(mantissa: 1_000_000_000, exponent: max((scales[k] ?? -89) - 10, -99))
            }
            for row in (k + 1)..<max(n, k + 1) {
                lu[row * n + k] = stored(Extended(lu[row * n + k]) / Extended(lu[k * n + k]))
            }
            for column in (k + 1)..<max(n, k + 1) { lu[k * n + column] = stored(reduced(k, column, k)) }
        }
        return (lu, pivots)
    }

    /// Solves LUx = b for one right-hand side.
    private mutating func solve(_ lu: [DecimalFloat], _ pivots: [Int], _ b: [DecimalFloat], _ n: Int) -> [DecimalFloat] {
        var x = b
        for k in 0..<n where pivots[k] != k { x.swapAt(k, pivots[k]) }
        for row in 0..<n {
            var sum = Extended.zero
            for column in 0..<row { sum = sum + Extended(lu[row * n + column]) * Extended(x[column]) }
            x[row] = stored(Extended(x[row]) - sum)
        }
        for row in stride(from: n - 1, through: 0, by: -1) {
            var sum = Extended.zero
            for column in (row + 1)..<max(n, row + 1) { sum = sum + Extended(lu[row * n + column]) * Extended(x[column]) }
            x[row] = stored((Extended(x[row]) - sum) / Extended(lu[row * n + row]))
        }
        return x
    }

    // MARK: - MATRIX functions

    /// MATRIX 0 to 9.
    mutating func matrixFunction(_ function: Int, inProgram: Bool) throws {
        let before = resultDescriptor
        switch function {
        case 0:
            matrices = [Matrix](repeating: Matrix(), count: 5)
        case 1:
            try checkRegister(1)
            registers[0] = .number(.one)
            registers[1] = .number(.one)
        case 2:
            // Zᴾ to Z̃: the real part X over the imaginary part Y becomes [X −Y; Y X].
            let index = try matrixInX()
            let matrix = matrices[index]
            guard matrix.rows % 2 == 0 else { throw Self.argument }
            let half = matrix.rows / 2, n = matrix.columns
            var values = [DD](repeating: .zero, count: matrix.rows * 2 * n)
            for row in 0..<half {
                for column in 0..<n {
                    let real = matrix.elements[row * n + column].dd
                    let imaginary = matrix.elements[(half + row) * n + column].dd
                    values[row * 2 * n + column] = real
                    values[row * 2 * n + n + column] = imaginary.negated
                    values[(half + row) * 2 * n + column] = imaginary
                    values[(half + row) * 2 * n + n + column] = real
                }
            }
            try assign(index, rows: matrix.rows, columns: 2 * n, values)
        case 3:
            // Z̃ back to Zᴾ: the left half of the columns.
            let index = try matrixInX()
            let matrix = matrices[index]
            guard matrix.columns % 2 == 0 else { throw Self.argument }
            let n = matrix.columns / 2
            var values: [DD] = []
            for row in 0..<matrix.rows {
                for column in 0..<n { values.append(matrix.elements[row * matrix.columns + column].dd) }
            }
            try assign(index, rows: matrix.rows, columns: n, values)
        case 4:
            let index = try matrixInX()
            let matrix = matrices[index]
            var values: [DD] = []
            for column in 0..<matrix.columns {
                for row in 0..<matrix.rows { values.append(matrix.elements[row * matrix.columns + column].dd) }
            }
            try assign(index, rows: matrix.columns, columns: matrix.rows, values)
        case 5:
            // YᵀX into the result matrix.
            guard case .matrix(let a) = y, case .matrix(let b) = x else { throw Self.argument }
            let left = matrices[a], right = matrices[b]
            guard left.rows == right.rows, resultMatrix != a, resultMatrix != b else { throw Self.argument }
            try assign(resultMatrix, rows: left.columns, columns: right.columns, product(left, right, transposingLeft: true))
            binary(.matrix(resultMatrix))
            if !inProgram { transient = before }
        case 6:
            // The residual R − YX replaces the result matrix R.
            guard case .matrix(let a) = y, case .matrix(let b) = x else { throw Self.argument }
            let left = matrices[a], right = matrices[b], result = matrices[resultMatrix]
            guard left.columns == right.rows, result.rows == left.rows, result.columns == right.columns,
                  resultMatrix != a, resultMatrix != b
            else { throw Self.argument }
            // The product is taken from the result while it still has thirteen digits, which
            // is what keeps the digits that cancel. Rounding it first would lose them.
            let values = zip(result.elements, extendedProduct(left, right)).map { stored(Extended($0) - $1) }
            try assign(resultMatrix, rows: result.rows, columns: result.columns, values)
            binary(.matrix(resultMatrix))
            if !inProgram { transient = before }
        case 7, 8:
            // The norms double as a test in a program: with a number in X, the next line is skipped.
            guard case .matrix(let index) = x else {
                // The norm of a number is its size.
                if case .number(let value) = x { unary(.number(value.magnitude)) }
                skipLine(inProgram)
                return
            }
            let matrix = matrices[index]
            var norm = DD.zero
            if function == 7 {
                for row in 0..<matrix.rows {
                    var sum = DD.zero
                    for column in 0..<matrix.columns { sum = sum + matrix.elements[row * matrix.columns + column].dd.magnitude }
                    if norm < sum { norm = sum }
                }
            } else {
                // The machine adds the squares in order with thirteen digits, dropping what
                // falls off the end, and takes the root the same way, so the last digit is
                // not always the one exact arithmetic would give.
                var squares = Extended.zero
                for element in matrix.elements { squares = squares + Extended(element) * Extended(element) }
                unary(.number(stored(squares.squareRoot)))
                return
            }
            unary(.number(rounded(norm)))
        default:
            // The determinant, leaving the LU decomposition in the result matrix.
            let index = try matrixInX()
            guard matrices[index].isSquare else { throw Self.argument }
            let n = matrices[index].rows
            var (lu, pivots) = decomposition(of: index)
            // A single element is its own determinant, with no substitute for zero.
            if n == 1 { lu = matrices[index].elements }
            var determinant = Extended(.one)
            for k in 0..<n {
                determinant = determinant * Extended(lu[k * n + k])
                if pivots[k] != k { determinant = determinant.negated }
            }
            try assign(resultMatrix, rows: n, columns: n, lu, pivots: pivots)
            unary(.number(stored(determinant)))
            if !inProgram { transient = before }
        }
    }

    private func matrixInX() throws -> Int {
        guard case .matrix(let index) = x else { throw Self.argument }
        return index
    }

    /// Py,x on a descriptor: Zᶜ, with real and imaginary parts in alternate columns, becomes
    /// Zᴾ, with the real parts above the imaginary parts.
    mutating func complexToPartitioned(_ index: Int) throws {
        let matrix = matrices[index]
        guard matrix.columns % 2 == 0 else { throw Self.argument }
        let m = matrix.rows, n = matrix.columns / 2
        var values = [DD](repeating: .zero, count: m * matrix.columns)
        for row in 0..<m {
            for column in 0..<n {
                values[row * n + column] = matrix.elements[row * 2 * n + 2 * column].dd
                values[(m + row) * n + column] = matrix.elements[row * 2 * n + 2 * column + 1].dd
            }
        }
        try assign(index, rows: 2 * m, columns: n, values)
    }

    /// Cy,x on a descriptor: Zᴾ back to Zᶜ.
    mutating func partitionedToComplex(_ index: Int) throws {
        let matrix = matrices[index]
        guard matrix.rows % 2 == 0 else { throw Self.argument }
        let m = matrix.rows / 2, n = matrix.columns
        var values = [DD](repeating: .zero, count: matrix.rows * n)
        for row in 0..<m {
            for column in 0..<n {
                values[row * 2 * n + 2 * column] = matrix.elements[row * n + column].dd
                values[row * 2 * n + 2 * column + 1] = matrix.elements[(m + row) * n + column].dd
            }
        }
        try assign(index, rows: m, columns: 2 * n, values)
    }

    // MARK: - Display

    /// A descriptor: the matrix's name, two dashes if it is in LU form, then rows and columns.
    func descriptorCells(_ index: Int) -> [LCD.Cell] {
        let matrix = matrices[index]
        return Self.descriptorCells(index, rows: matrix.rows, columns: matrix.columns, lu: matrix.isLU)
    }

    static func descriptorCells(_ index: Int, rows: Int, columns: Int, lu: Bool) -> [LCD.Cell] {
        var cells = [LCD.Cell](repeating: LCD.Cell(), count: LCD.cellCount)
        cells[1].char = names[index]
        if lu {
            cells[2].char = "-"
            cells[3].char = "-"
        }
        for (offset, character) in String(rows).reversed().enumerated() { cells[7 - offset].char = character }
        for (offset, character) in String(columns).reversed().enumerated() { cells[10 - offset].char = character }
        return cells
    }

    /// The result matrix's descriptor as it stands, for showing while the key is held.
    var resultDescriptor: Transient {
        let matrix = matrices[resultMatrix]
        return .descriptor(resultMatrix, matrix.rows, matrix.columns, matrix.isLU)
    }

    /// The element being stored or recalled: the matrix's name, then `row,column`.
    func elementCells(_ index: Int, row: Int, column: Int) -> [LCD.Cell] {
        var cells = [LCD.Cell](repeating: LCD.Cell(), count: LCD.cellCount)
        cells[1].char = Self.names[index]
        for (offset, character) in String(row).reversed().enumerated() { cells[4 - offset].char = character }
        cells[4].comma = true
        for (offset, character) in String(column).enumerated() { cells[5 + offset].char = character }
        return cells
    }
}
