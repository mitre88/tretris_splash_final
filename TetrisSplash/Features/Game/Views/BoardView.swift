/*
 BoardView.swift
 Vista del tablero de Tetris con todas las celdas, pieza activa y ghost piece.
 Optimizado para rendimiento con Canvas para efectos de glow.
*/

import SwiftUI

// MARK: - BoardView

/// Vista del tablero de juego que renderiza la cuadricula, celdas y piezas.
struct BoardView: View {

    // MARK: - Environment

    @Environment(GameViewModel.self) private var viewModel

    // MARK: - Constantes de Layout

    private let cellSize: CGFloat = 34
    private let cellPadding: CGFloat = 1

    // MARK: - Body

    var body: some View {
        GeometryReader { geometry in
            let boardWidth = cellSize * CGFloat(BoardConstants.columns)
            let boardHeight = cellSize * CGFloat(BoardConstants.rows)

            ZStack(alignment: .topLeading) {
                // Fondo del tablero con cuadricula sutil
                boardBackground(width: boardWidth, height: boardHeight)

                // Celdas del tablero fijo (piezas colocadas)
                boardCells

                // Ghost piece (pieza fantasma semitransparente)
                if let ghost = viewModel.ghostPiece {
                    pieceView(ghost, isGhost: true)
                }

                // Pieza activa cayendo
                if let current = viewModel.currentPiece {
                    pieceView(current, isGhost: false)
                }

                // Overlay de animacion al limpiar filas
                if !viewModel.clearingRows.isEmpty {
                    lineClearOverlay(width: boardWidth)
                }
            }
            .frame(width: boardWidth, height: boardHeight)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(
            CGFloat(BoardConstants.columns) / CGFloat(BoardConstants.rows),
            contentMode: .fit
        )
    }

    // MARK: - Fondo del Tablero

    private func boardBackground(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            // Fondo oscuro del tablero
            RoundedRectangle(cornerRadius: 4)
                .fill(Color(red: 0.06, green: 0.06, blue: 0.14))
                .frame(width: width, height: height)

            // Lineas de cuadricula muy sutiles
            Canvas { context, size in
                let stepX = size.width / CGFloat(BoardConstants.columns)
                let stepY = size.height / CGFloat(BoardConstants.rows)

                // Lineas verticales
                for col in 1..<BoardConstants.columns {
                    let x = stepX * CGFloat(col)
                    var path = Path()
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                    context.stroke(path, with: .color(.white.opacity(0.04)), lineWidth: 0.5)
                }

                // Lineas horizontales
                for row in 1..<BoardConstants.rows {
                    let y = stepY * CGFloat(row)
                    var path = Path()
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                    context.stroke(path, with: .color(.white.opacity(0.04)), lineWidth: 0.5)
                }
            }
            .frame(width: width, height: height)
        }
    }

    // MARK: - Celdas del Tablero

    private var boardCells: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<BoardConstants.rows, id: \.self) { row in
                ForEach(0..<BoardConstants.columns, id: \.self) { col in
                    let cell = viewModel.board.grid[row][col]
                    if case .filled(let color) = cell {
                        cellView(
                            color: color,
                            row: row,
                            col: col,
                            isClearing: viewModel.clearingRows.contains(row)
                        )
                    }
                }
            }
        }
    }

    /// Vista de una celda individual del tablero.
    private func cellView(color: Color, row: Int, col: Int, isClearing: Bool) -> some View {
        let x = CGFloat(col) * cellSize
        let y = CGFloat(row) * cellSize

        return BlockView(color: color, size: cellSize - cellPadding * 2)
            .position(x: x + cellSize / 2, y: y + cellSize / 2)
            .opacity(isClearing ? 0 : 1)
            .scaleEffect(isClearing ? 1.3 : 1.0)
            .animation(
                .spring(response: 0.25, dampingFraction: 0.7),
                value: isClearing
            )
    }

    // MARK: - Vista de Pieza

    /// Renderiza una pieza (activa o ghost) en el tablero.
    private func pieceView(_ piece: Tetromino, isGhost: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(piece.absoluteCells.enumerated()), id: \.offset) { _, cell in
                let x = CGFloat(cell.column) * cellSize
                let y = CGFloat(cell.row) * cellSize

                if y >= 0 {
                    Group {
                        if isGhost {
                            ghostBlockView(color: piece.type.color, size: cellSize - cellPadding * 2)
                        } else {
                            BlockView(color: piece.type.color, size: cellSize - cellPadding * 2)
                        }
                    }
                    .position(x: x + cellSize / 2, y: y + cellSize / 2)
                }
            }
        }
    }

    /// Bloque fantasma con contorno y transparencia.
    private func ghostBlockView(color: Color, size: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 3)
            .stroke(color.opacity(0.4), lineWidth: 1.5)
            .frame(width: size, height: size)
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .fill(color.opacity(0.08))
            )
    }

    // MARK: - Overlay de Limpieza de Lineas

    private func lineClearOverlay(width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(viewModel.clearingRows), id: \.self) { row in
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.white.opacity(0.9), .cyan.opacity(0.5), .white.opacity(0.9)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: width, height: cellSize)
                    .position(x: width / 2, y: CGFloat(row) * cellSize + cellSize / 2)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: viewModel.clearingRows)
    }
}

// MARK: - BlockView

/// Vista de un bloque individual de Tetris con efecto de brillo y profundidad.
struct BlockView: View {
    let color: Color
    let size: CGFloat

    var body: some View {
        ZStack {
            // Base del bloque con gradiente de profundidad
            RoundedRectangle(cornerRadius: 4)
                .fill(
                    LinearGradient(
                        colors: [
                            color.opacity(0.9),
                            color,
                            color.opacity(0.7)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            // Reflejo superior izquierdo (sensacion 3D)
            RoundedRectangle(cornerRadius: 3)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.5),
                            Color.white.opacity(0.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .center
                    )
                )
                .padding(1)

            // Borde luminoso exterior
            RoundedRectangle(cornerRadius: 4)
                .stroke(color.opacity(0.8), lineWidth: 0.5)

            // Borde interior oscuro para profundidad
            RoundedRectangle(cornerRadius: 3)
                .stroke(Color.black.opacity(0.4), lineWidth: 1)
                .padding(1)
        }
        .frame(width: size, height: size)
        // Efecto glow sutil alrededor del bloque
        .shadow(color: color.opacity(0.6), radius: 4, x: 0, y: 0)
    }
}

// MARK: - PiecePreviewView

/// Vista de preview de una pieza (para Next y Hold panels).
struct PiecePreviewView: View {
    let piece: Tetromino?
    let size: CGFloat

    private let previewCellSize: CGFloat = 14

    var body: some View {
        ZStack {
            // Fondo del panel con glass effect
            RoundedRectangle(cornerRadius: 8)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.white.opacity(0.15), lineWidth: 1)
                )

            if let piece = piece {
                // Calcular offset para centrar la pieza en el panel
                let cells = piece.absoluteCells
                let minCol = cells.map(\.column).min() ?? 0
                let minRow = cells.map(\.row).min() ?? 0
                let maxCol = cells.map(\.column).max() ?? 3
                let maxRow = cells.map(\.row).max() ?? 3
                let pieceWidth = CGFloat(maxCol - minCol + 1) * previewCellSize
                let pieceHeight = CGFloat(maxRow - minRow + 1) * previewCellSize
                let offsetX = (size - pieceWidth) / 2 - CGFloat(minCol) * previewCellSize
                let offsetY = (size - pieceHeight) / 2 - CGFloat(minRow) * previewCellSize

                ZStack(alignment: .topLeading) {
                    ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                        BlockView(color: piece.type.color, size: previewCellSize - 1)
                            .position(
                                x: offsetX + CGFloat(cell.column) * previewCellSize + previewCellSize / 2,
                                y: offsetY + CGFloat(cell.row) * previewCellSize + previewCellSize / 2
                            )
                    }
                }
            } else {
                // Placeholder cuando no hay pieza
                Text("—")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(width: size, height: size)
    }
}

#Preview {
    BoardView()
        .environment({
            let vm = GameViewModel()
            vm.startGame()
            return vm
        }())
        .background(Color.black)
}
