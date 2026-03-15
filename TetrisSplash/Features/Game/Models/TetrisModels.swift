/*
 TetrisModels.swift
 Modelos de datos para el juego de Tetris.
 Define piezas, tablero, estado del juego y sistema de puntuacion.
*/

import SwiftUI

// MARK: - Estado del Juego

/// Estado principal de la maquina de estados del juego.
enum GameState: Equatable {
    case home
    case playing
    case paused
    case gameOver
}

// MARK: - Tipos de Piezas (Tetrominoes)

/// Los 7 tipos clasicos de piezas de Tetris.
enum TetrominoType: CaseIterable {
    case I, O, T, S, Z, J, L

    /// Color vibrant unico para cada tipo de pieza.
    var color: Color {
        switch self {
        case .I: return Color(red: 0.0, green: 0.85, blue: 1.0)   // Cian brillante
        case .O: return Color(red: 1.0, green: 0.85, blue: 0.0)   // Amarillo dorado
        case .T: return Color(red: 0.75, green: 0.2, blue: 1.0)   // Purpura vibrante
        case .S: return Color(red: 0.2, green: 1.0, blue: 0.4)    // Verde neon
        case .Z: return Color(red: 1.0, green: 0.2, blue: 0.3)    // Rojo neon
        case .J: return Color(red: 0.1, green: 0.4, blue: 1.0)    // Azul electrico
        case .L: return Color(red: 1.0, green: 0.5, blue: 0.0)    // Naranja brillante
        }
    }

    /// Forma inicial de la pieza en una matriz 4x4 (true = celda ocupada).
    var initialShape: [[Bool]] {
        switch self {
        case .I:
            return [
                [false, false, false, false],
                [true,  true,  true,  true],
                [false, false, false, false],
                [false, false, false, false]
            ]
        case .O:
            return [
                [false, false, false, false],
                [false, true,  true,  false],
                [false, true,  true,  false],
                [false, false, false, false]
            ]
        case .T:
            return [
                [false, false, false, false],
                [false, true,  false, false],
                [true,  true,  true,  false],
                [false, false, false, false]
            ]
        case .S:
            return [
                [false, false, false, false],
                [false, true,  true,  false],
                [true,  true,  false, false],
                [false, false, false, false]
            ]
        case .Z:
            return [
                [false, false, false, false],
                [true,  true,  false, false],
                [false, true,  true,  false],
                [false, false, false, false]
            ]
        case .J:
            return [
                [false, false, false, false],
                [true,  false, false, false],
                [true,  true,  true,  false],
                [false, false, false, false]
            ]
        case .L:
            return [
                [false, false, false, false],
                [false, false, true,  false],
                [true,  true,  true,  false],
                [false, false, false, false]
            ]
        }
    }
}

// MARK: - Tetromino (Pieza Activa)

/// Representa una pieza de Tetris con su posicion y rotacion actual.
struct Tetromino: Equatable {
    let type: TetrominoType
    var shape: [[Bool]]
    var position: BoardPosition

    /// Inicializa una pieza nueva en la posicion superior central del tablero.
    init(type: TetrominoType, startColumn: Int = 3) {
        self.type = type
        self.shape = type.initialShape
        self.position = BoardPosition(row: -1, column: startColumn)
    }

    /// Calcula las celdas absolutas que ocupa la pieza en el tablero.
    var absoluteCells: [BoardPosition] {
        var cells: [BoardPosition] = []
        for (rowIndex, row) in shape.enumerated() {
            for (colIndex, cell) in row.enumerated() where cell {
                cells.append(BoardPosition(
                    row: position.row + rowIndex,
                    column: position.column + colIndex
                ))
            }
        }
        return cells
    }

    /// Rota la pieza 90 grados en sentido horario.
    mutating func rotateClockwise() {
        let n = shape.count
        var rotated = Array(repeating: Array(repeating: false, count: n), count: n)
        for row in 0..<n {
            for col in 0..<n {
                rotated[col][n - 1 - row] = shape[row][col]
            }
        }
        shape = rotated
    }

    /// Rota la pieza 90 grados en sentido antihorario.
    mutating func rotateCounterClockwise() {
        let n = shape.count
        var rotated = Array(repeating: Array(repeating: false, count: n), count: n)
        for row in 0..<n {
            for col in 0..<n {
                rotated[n - 1 - col][row] = shape[row][col]
            }
        }
        shape = rotated
    }
}

// MARK: - Posicion en el Tablero

/// Coordenada de una celda en el tablero (fila, columna).
struct BoardPosition: Equatable, Hashable {
    var row: Int
    var column: Int
}

// MARK: - Celda del Tablero

/// Estado de una celda individual en el tablero.
enum BoardCell: Equatable {
    case empty
    case filled(color: Color)

    var isEmpty: Bool {
        if case .empty = self { return true }
        return false
    }

    var color: Color? {
        if case .filled(let color) = self { return color }
        return nil
    }
}

// MARK: - Constantes del Tablero

/// Dimensiones estandar del tablero de Tetris.
enum BoardConstants {
    static let rows = 20
    static let columns = 10
    static let visibleRows = 20

    // Puntuacion base por numero de lineas completadas simultaneamente
    static func baseScore(for linesCleared: Int) -> Int {
        switch linesCleared {
        case 1: return 100
        case 2: return 300
        case 3: return 500
        case 4: return 800  // Tetris!
        default: return 0
        }
    }
}

// MARK: - Resultado de Limpieza de Lineas

/// Resultado del proceso de limpiar lineas completas del tablero.
struct LineClearResult {
    let clearedRows: [Int]      // Indices de filas eliminadas
    let linesCount: Int          // Numero de lineas eliminadas
    let isTetris: Bool           // Si fueron 4 lineas a la vez
    let scoreGained: Int         // Puntos obtenidos
}

// MARK: - Nivel de Dificultad

/// Configuracion de velocidad por nivel de dificultad.
struct GameLevel {
    let level: Int

    /// Intervalo de caida en segundos segun el nivel.
    var fallInterval: Double {
        let base = 1.0
        let reduction = Double(level - 1) * 0.08
        return max(0.1, base - reduction)
    }

    /// Multiplicador de puntuacion por nivel.
    var scoreMultiplier: Int {
        return level
    }
}

// MARK: - Particula de Efecto Splash

/// Particula individual para el efecto explosivo al limpiar lineas.
struct SplashParticle: Identifiable {
    let id = UUID()
    var position: CGPoint
    var velocity: CGPoint
    var color: Color
    var size: CGFloat
    var opacity: Double
    var rotation: Double
    var rotationSpeed: Double
    var lifetime: Double
    var age: Double = 0

    /// Verifica si la particula ha superado su tiempo de vida.
    var isDead: Bool { age >= lifetime }

    /// Opacidad calculada segun la edad relativa de la particula.
    var currentOpacity: Double {
        let ratio = age / lifetime
        return max(0, 1.0 - ratio * ratio)  // Curva cuadratica suave
    }
}

// MARK: - Estadisticas de Juego

/// Estadisticas acumuladas de una partida.
struct GameStats {
    var score: Int = 0
    var lines: Int = 0
    var level: Int = 1
    var comboCount: Int = 0
    var tetrisCount: Int = 0
    var maxCombo: Int = 0
    var piecesPlaced: Int = 0

    /// Actualiza las estadisticas al limpiar lineas.
    mutating func update(with result: LineClearResult) {
        lines += result.linesCount

        if result.linesCount > 0 {
            comboCount += 1
            maxCombo = max(maxCombo, comboCount)
            if result.isTetris { tetrisCount += 1 }
        } else {
            comboCount = 0
        }

        // Puntuacion con multiplicador de nivel y combo
        let comboBonus = comboCount > 1 ? comboCount * 50 : 0
        score += (result.scoreGained * level + comboBonus)

        // Avance de nivel cada 10 lineas
        level = max(1, lines / 10 + 1)
    }
}
