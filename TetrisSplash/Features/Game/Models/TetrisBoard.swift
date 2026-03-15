/*
 TetrisBoard.swift
 Logica pura del tablero de Tetris.
 Maneja colocacion de piezas, deteccion de colisiones y limpieza de lineas.
 Arquitectura funcional — sin estado mutable expuesto directamente.
*/

import SwiftUI

// MARK: - TetrisBoard

/// Motor de juego del tablero de Tetris con programacion funcional.
struct TetrisBoard {

    // MARK: - Estado

    /// Cuadricula del tablero: [fila][columna].
    private(set) var grid: [[BoardCell]]

    // MARK: - Inicializacion

    init() {
        // Inicializar tablero vacio
        grid = Array(
            repeating: Array(repeating: BoardCell.empty, count: BoardConstants.columns),
            count: BoardConstants.rows
        )
    }

    // MARK: - Validacion de Posicion

    /// Verifica si una pieza puede colocarse en su posicion actual.
    func isValidPosition(_ tetromino: Tetromino) -> Bool {
        return tetromino.absoluteCells.allSatisfy { cell in
            isValidCell(row: cell.row, column: cell.column)
        }
    }

    /// Verifica si una celda individual es valida (dentro de limites y libre).
    private func isValidCell(row: Int, column: Int) -> Bool {
        // Fuera de limites horizontales
        guard column >= 0 && column < BoardConstants.columns else { return false }
        // Por encima del tablero (permitido para aparicion de piezas)
        if row < 0 { return true }
        // Por debajo del tablero
        guard row < BoardConstants.rows else { return false }
        // Celda ocupada
        return grid[row][column].isEmpty
    }

    // MARK: - Movimientos de Pieza

    /// Intenta mover la pieza a la izquierda. Retorna la nueva pieza si es valido.
    func moveLeft(_ tetromino: Tetromino) -> Tetromino? {
        var moved = tetromino
        moved.position.column -= 1
        return isValidPosition(moved) ? moved : nil
    }

    /// Intenta mover la pieza a la derecha. Retorna la nueva pieza si es valido.
    func moveRight(_ tetromino: Tetromino) -> Tetromino? {
        var moved = tetromino
        moved.position.column += 1
        return isValidPosition(moved) ? moved : nil
    }

    /// Intenta mover la pieza hacia abajo. Retorna la nueva pieza si es valido.
    func moveDown(_ tetromino: Tetromino) -> Tetromino? {
        var moved = tetromino
        moved.position.row += 1
        return isValidPosition(moved) ? moved : nil
    }

    /// Intenta rotar la pieza en sentido horario con wall kicks.
    func rotateClockwise(_ tetromino: Tetromino) -> Tetromino? {
        var rotated = tetromino
        rotated.rotateClockwise()
        return applyWallKick(rotated) ?? nil
    }

    // MARK: - Wall Kick

    /// Aplica offsets de wall kick para permitir rotaciones cerca de paredes.
    private func applyWallKick(_ tetromino: Tetromino) -> Tetromino? {
        // Offsets de wall kick: posicion original + desplazamientos estandar
        let offsets: [(Int, Int)] = [(0, 0), (0, -1), (0, 1), (0, -2), (0, 2), (-1, 0)]

        for (rowOffset, colOffset) in offsets {
            var kicked = tetromino
            kicked.position.row += rowOffset
            kicked.position.column += colOffset
            if isValidPosition(kicked) {
                return kicked
            }
        }
        return nil
    }

    // MARK: - Hard Drop

    /// Calcula la posicion mas baja posible para la pieza (ghost piece / hard drop).
    func hardDropPosition(_ tetromino: Tetromino) -> Tetromino {
        var dropped = tetromino
        while let lower = moveDown(dropped) {
            dropped = lower
        }
        return dropped
    }

    // MARK: - Colocar Pieza

    /// Coloca la pieza en el tablero y retorna el resultado con lineas limpiadas.
    /// Funcion pura que retorna un nuevo tablero sin mutar el actual.
    mutating func placePiece(_ tetromino: Tetromino) -> LineClearResult {
        // Escribir la pieza en el grid
        for cell in tetromino.absoluteCells {
            guard cell.row >= 0 && cell.row < BoardConstants.rows,
                  cell.column >= 0 && cell.column < BoardConstants.columns else { continue }
            grid[cell.row][cell.column] = .filled(color: tetromino.type.color)
        }

        // Detectar y limpiar lineas completas
        return clearCompleteLines()
    }

    // MARK: - Limpieza de Lineas

    /// Detecta lineas completas, las elimina y devuelve el resultado.
    private mutating func clearCompleteLines() -> LineClearResult {
        let completeRows = (0..<BoardConstants.rows).filter { isRowComplete($0) }
        let linesCount = completeRows.count

        guard linesCount > 0 else {
            return LineClearResult(clearedRows: [], linesCount: 0, isTetris: false, scoreGained: 0)
        }

        // Eliminar filas completas con programacion funcional
        let rowsToRemove = Set(completeRows)
        let remainingRows = (0..<BoardConstants.rows)
            .filter { !rowsToRemove.contains($0) }
            .map { grid[$0] }

        // Crear nuevas filas vacias en la parte superior
        let emptyRow = Array(repeating: BoardCell.empty, count: BoardConstants.columns)
        let newEmptyRows = Array(repeating: emptyRow, count: linesCount)

        // Reconstruir grid con filas vacias arriba y filas restantes abajo
        grid = newEmptyRows + remainingRows

        let isTetris = linesCount == 4
        let scoreGained = BoardConstants.baseScore(for: linesCount)

        return LineClearResult(
            clearedRows: completeRows,
            linesCount: linesCount,
            isTetris: isTetris,
            scoreGained: scoreGained
        )
    }

    /// Verifica si una fila esta completamente llena.
    private func isRowComplete(_ row: Int) -> Bool {
        return grid[row].allSatisfy { !$0.isEmpty }
    }

    // MARK: - Deteccion de Game Over

    /// Verifica si el juego termino (hay celdas en la fila superior visible).
    func isGameOver() -> Bool {
        // Game over si hay celdas ocupadas en las primeras 2 filas
        return (0..<2).contains { row in
            grid[row].contains { !$0.isEmpty }
        }
    }

    // MARK: - Reset

    /// Resetea el tablero a estado vacio.
    mutating func reset() {
        grid = Array(
            repeating: Array(repeating: BoardCell.empty, count: BoardConstants.columns),
            count: BoardConstants.rows
        )
    }
}
