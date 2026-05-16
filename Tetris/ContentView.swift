import SwiftUI

// MARK: - Root

struct ContentView: View {
    @StateObject private var game = TetrisGame()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 10) {
                StatsRow(game: game)

                HStack(alignment: .top, spacing: 10) {
                    BoardView(game: game)
                    SidePanel(game: game)
                }

                ControlsRow(game: game)
            }
            .padding()

            if game.isGameOver {
                GameOverOverlay(game: game)
            }
        }
        .onAppear { game.newGame() }
    }
}

// MARK: - Stats

struct StatsRow: View {
    @ObservedObject var game: TetrisGame

    var body: some View {
        HStack {
            StatBox(label: "SCORE", value: "\(game.score)")
            Spacer()
            StatBox(label: "LEVEL", value: "\(game.level)")
            Spacer()
            StatBox(label: "LINES", value: "\(game.lines)")
        }
    }
}

struct StatBox: View {
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(.gray)
            Text(value).font(.title3.bold()).foregroundStyle(.white).monospacedDigit()
        }
    }
}

// MARK: - Board

struct BoardView: View {
    @ObservedObject var game: TetrisGame

    var body: some View {
        GeometryReader { geo in
            let cellSize = min(
                geo.size.width  / CGFloat(BOARD_COLS),
                geo.size.height / CGFloat(BOARD_ROWS)
            )
            let w = cellSize * CGFloat(BOARD_COLS)
            let h = cellSize * CGFloat(BOARD_ROWS)

            ZStack(alignment: .topLeading) {
                // Board background
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(white: 0.08))
                    .frame(width: w, height: h)

                Canvas { ctx, _ in
                    drawGrid(ctx: ctx, cellSize: cellSize, w: w, h: h)
                    drawLockedCells(ctx: ctx, cellSize: cellSize, board: game.board)
                    if let ghost = game.ghost {
                        drawPiece(ctx: ctx, piece: ghost, cellSize: cellSize, opacity: 0.2, outline: true)
                    }
                    if let piece = game.current {
                        drawPiece(ctx: ctx, piece: piece, cellSize: cellSize, opacity: 1.0, outline: false)
                    }
                }
                .frame(width: w, height: h)
            }
            // Swipe gestures on the board for quick movement
            .gesture(
                DragGesture(minimumDistance: 10)
                    .onEnded { value in
                        let dx = value.translation.width
                        let dy = value.translation.height
                        if abs(dx) > abs(dy) {
                            if dx < 0 { game.moveLeft() } else { game.moveRight() }
                        } else if dy > 0 {
                            game.softDrop()
                        }
                    }
            )
            .onTapGesture { game.rotate() }
        }
        .aspectRatio(CGFloat(BOARD_COLS) / CGFloat(BOARD_ROWS), contentMode: .fit)
    }

    private func cellRect(_ row: Int, _ col: Int, _ size: CGFloat) -> CGRect {
        CGRect(x: CGFloat(col) * size + 1, y: CGFloat(row) * size + 1,
               width: size - 2, height: size - 2)
    }

    private func drawGrid(ctx: GraphicsContext, cellSize: CGFloat, w: CGFloat, h: CGFloat) {
        var path = Path()
        for i in 0...BOARD_ROWS {
            let y = CGFloat(i) * cellSize
            path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: w, y: y))
        }
        for i in 0...BOARD_COLS {
            let x = CGFloat(i) * cellSize
            path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: h))
        }
        ctx.stroke(path, with: .color(.white.opacity(0.04)), lineWidth: 0.5)
    }

    private func drawLockedCells(ctx: GraphicsContext, cellSize: CGFloat, board: [[Color?]]) {
        for row in 0..<BOARD_ROWS {
            for col in 0..<BOARD_COLS {
                guard let color = board[row][col] else { continue }
                let rect = cellRect(row, col, cellSize)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(color))
                ctx.fill(
                    Path(roundedRect: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 2), cornerRadius: 1),
                    with: .color(.white.opacity(0.3))
                )
            }
        }
    }

    private func drawPiece(ctx: GraphicsContext, piece: Piece, cellSize: CGFloat, opacity: Double, outline: Bool) {
        for (r, c) in piece.cells {
            guard r >= 0 else { continue }
            let rect = cellRect(r, c, cellSize)
            if outline {
                ctx.stroke(Path(roundedRect: rect, cornerRadius: 2),
                           with: .color(piece.kind.color.opacity(0.6)), lineWidth: 1)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 2),
                         with: .color(piece.kind.color.opacity(opacity)))
            } else {
                ctx.fill(Path(roundedRect: rect, cornerRadius: 2),
                         with: .color(piece.kind.color.opacity(opacity)))
                ctx.fill(
                    Path(roundedRect: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 2), cornerRadius: 1),
                    with: .color(.white.opacity(0.35))
                )
            }
        }
    }
}

// MARK: - Side Panel

struct SidePanel: View {
    @ObservedObject var game: TetrisGame

    var body: some View {
        VStack(spacing: 14) {
            NextPieceView(kind: game.nextKind)
            Spacer()
            Button(game.isPaused ? "RESUME" : "PAUSE") { game.togglePause() }
                .buttonStyle(TetrisButtonStyle())
            Button("NEW GAME") { game.newGame() }
                .buttonStyle(TetrisButtonStyle())
        }
    }
}

struct NextPieceView: View {
    let kind: TetrominoKind
    private let cellSize: CGFloat = 14

    var body: some View {
        VStack(spacing: 6) {
            Text("NEXT").font(.caption2).foregroundStyle(.gray)

            let shape = kind.baseShape
            let minRow = shape.map { $0.0 }.min()!
            let minCol = shape.map { $0.1 }.min()!
            let maxRow = shape.map { $0.0 }.max()!
            let maxCol = shape.map { $0.1 }.max()!
            let w = CGFloat(maxCol - minCol + 1) * cellSize
            let h = CGFloat(maxRow - minRow + 1) * cellSize

            Canvas { ctx, _ in
                for (r, c) in shape {
                    let rect = CGRect(
                        x: CGFloat(c - minCol) * cellSize + 1,
                        y: CGFloat(r - minRow) * cellSize + 1,
                        width: cellSize - 2, height: cellSize - 2
                    )
                    ctx.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(kind.color))
                }
            }
            .frame(width: w, height: h)
        }
        .padding(10)
        .background(Color(white: 0.1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - Controls

struct ControlsRow: View {
    @ObservedObject var game: TetrisGame

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 24) {
                RepeatButton(action: game.moveLeft)   { Image(systemName: "arrow.left") }
                Button { game.rotate() }             label: { Image(systemName: "arrow.clockwise") }
                RepeatButton(action: game.moveRight)  { Image(systemName: "arrow.right") }
            }
            HStack(spacing: 24) {
                RepeatButton(action: game.softDrop)   { Image(systemName: "arrow.down") }
                Button { game.hardDrop() }            label: { Image(systemName: "arrow.down.to.line") }
            }
        }
        .font(.title2)
        .foregroundStyle(.white)
        .buttonStyle(.plain)
    }
}

// Button that fires once immediately, then auto-repeats while held
struct RepeatButton<Label: View>: View {
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    @State private var pressing = false

    var body: some View {
        label()
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in pressing = true }
                    .onEnded   { _ in pressing = false }
            )
            .task(id: pressing) {
                guard pressing else { return }
                action()
                try? await Task.sleep(for: .milliseconds(200))
                while pressing {
                    action()
                    try? await Task.sleep(for: .milliseconds(80))
                }
            }
    }
}

// MARK: - Game Over

struct GameOverOverlay: View {
    @ObservedObject var game: TetrisGame

    var body: some View {
        VStack(spacing: 20) {
            Text("GAME OVER")
                .font(.largeTitle.bold())
                .foregroundStyle(.white)
            Text("Score: \(game.score)")
                .font(.title2)
                .foregroundStyle(.yellow)
                .monospacedDigit()
            Button("PLAY AGAIN") { game.newGame() }
                .font(.headline)
                .foregroundStyle(.black)
                .padding(.horizontal, 28)
                .padding(.vertical, 12)
                .background(.yellow)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .padding(36)
        .background(.black.opacity(0.88))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(radius: 20)
    }
}

// MARK: - Styles

struct TetrisButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.caption.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color(white: 0.2))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(.easeInOut(duration: 0.08), value: configuration.isPressed)
    }
}

// MARK: - Preview

#Preview {
    ContentView()
}
