import SwiftUI
import Combine

let BOARD_ROWS = 20
let BOARD_COLS = 10

// MARK: - Tetromino

enum TetrominoKind: CaseIterable {
    case I, O, T, S, Z, J, L

    var color: Color {
        switch self {
        case .I: return .cyan
        case .O: return .yellow
        case .T: return .purple
        case .S: return .green
        case .Z: return .red
        case .J: return .blue
        case .L: return .orange
        }
    }

    // (row, col) offsets from pivot. Row increases downward.
    var baseShape: [(Int, Int)] {
        switch self {
        case .I: return [(0,-1),(0,0),(0,1),(0,2)]
        case .O: return [(0,0),(0,1),(1,0),(1,1)]
        case .T: return [(0,-1),(0,0),(0,1),(1,0)]
        case .S: return [(0,0),(0,1),(1,-1),(1,0)]
        case .Z: return [(0,-1),(0,0),(1,0),(1,1)]
        case .J: return [(-1,-1),(0,-1),(0,0),(0,1)]
        case .L: return [(-1,1),(0,-1),(0,0),(0,1)]
        }
    }

    static var random: TetrominoKind { allCases.randomElement()! }
}

// MARK: - Piece

struct Piece {
    var kind: TetrominoKind
    var row: Int = 0
    var col: Int = BOARD_COLS / 2
    var shape: [(Int, Int)]

    init(kind: TetrominoKind) {
        self.kind = kind
        self.shape = kind.baseShape
    }

    // Absolute board positions of each cell
    var cells: [(Int, Int)] { shape.map { (row + $0.0, col + $0.1) } }

    func moved(dr: Int = 0, dc: Int = 0) -> Piece {
        var p = self; p.row += dr; p.col += dc; return p
    }

    // 90° clockwise: (r,c) → (c, -r)
    var rotatedCW: Piece {
        var p = self; p.shape = shape.map { ($0.1, -$0.0) }; return p
    }
}

// MARK: - Game Engine

@MainActor
class TetrisGame: ObservableObject {
    @Published var board: [[Color?]] = .emptyBoard
    @Published var current: Piece?
    @Published var nextKind: TetrominoKind = .random
    @Published var score = 0
    @Published var level = 1
    @Published var lines = 0
    @Published var isGameOver = false
    @Published var isPaused = false

    private var dropTimer: AnyCancellable?

    // Ghost piece: current piece projected to where it would land
    var ghost: Piece? {
        guard let p = current else { return nil }
        var g = p
        while isValid(g.moved(dr: 1)) { g = g.moved(dr: 1) }
        return g.row != p.row ? g : nil
    }

    func newGame() {
        board = .emptyBoard
        score = 0; level = 1; lines = 0
        isGameOver = false; isPaused = false
        nextKind = .random
        spawnPiece()
        restartTimer()
    }

    func togglePause() {
        isPaused.toggle()
        if isPaused { dropTimer?.cancel() } else { restartTimer() }
    }

    func moveLeft()  { tryApply(current?.moved(dc: -1)) }
    func moveRight() { tryApply(current?.moved(dc:  1)) }

    func rotate() {
        guard let p = current else { return }
        let r = p.rotatedCW
        // Try direct rotation, then wall kicks ±1 and ±2
        for candidate in [r, r.moved(dc: 1), r.moved(dc: -1), r.moved(dc: 2), r.moved(dc: -2)] {
            if isValid(candidate) { current = candidate; return }
        }
    }

    func softDrop() { dropOnce(scorePoints: true) }

    func hardDrop() {
        guard let p = current else { return }
        var g = p; var dropped = 0
        while isValid(g.moved(dr: 1)) { g = g.moved(dr: 1); dropped += 1 }
        score += dropped * 2
        current = g
        lockPiece()
    }

    // MARK: - Private

    private func tryApply(_ piece: Piece?) {
        guard let piece, isValid(piece) else { return }
        current = piece
    }

    private func dropOnce(scorePoints: Bool) {
        guard let p = current else { return }
        let moved = p.moved(dr: 1)
        if isValid(moved) {
            current = moved
            if scorePoints { score += 1 }
        } else {
            lockPiece()
        }
    }

    private func lockPiece() {
        guard let p = current else { return }
        var aboveBoard = false
        for (r, c) in p.cells {
            if r < 0 { aboveBoard = true; continue }
            board[r][c] = p.kind.color
        }
        current = nil
        if aboveBoard { endGame(); return }
        let cleared = clearLines()
        applyScore(for: cleared)
        spawnPiece()
    }

    private func clearLines() -> Int {
        let kept = board.filter { !$0.allSatisfy { $0 != nil } }
        let count = BOARD_ROWS - kept.count
        guard count > 0 else { return 0 }
        board = Array(repeating: Array(repeating: nil, count: BOARD_COLS), count: count) + kept
        return count
    }

    private func applyScore(for cleared: Int) {
        let table = [0, 100, 300, 500, 800]
        score += table[min(cleared, 4)] * level
        lines += cleared
        let newLevel = lines / 10 + 1
        if newLevel != level { level = newLevel; restartTimer() }
    }

    private func spawnPiece() {
        let p = Piece(kind: nextKind)
        nextKind = .random
        if isValid(p) { current = p } else { endGame() }
    }

    private func endGame() {
        isGameOver = true
        dropTimer?.cancel()
    }

    private func isValid(_ piece: Piece) -> Bool {
        piece.cells.allSatisfy { (r, c) in
            c >= 0 && c < BOARD_COLS && r < BOARD_ROWS && (r < 0 || board[r][c] == nil)
        }
    }

    private func restartTimer() {
        dropTimer?.cancel()
        let interval = max(0.05, 1.0 - Double(level - 1) * 0.1)
        dropTimer = Timer.publish(every: interval, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.dropOnce(scorePoints: false) }
    }
}

private extension Array where Element == [Color?] {
    static var emptyBoard: [[Color?]] {
        [[Color?]] (repeating: [Color?](repeating: nil, count: BOARD_COLS), count: BOARD_ROWS)
    }
}
