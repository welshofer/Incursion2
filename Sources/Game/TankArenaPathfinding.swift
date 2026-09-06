import Foundation

struct TankArenaPath: Equatable {
    var waypoints: [TankArenaVector2]
    var targetTile: (col: Int, row: Int)
    var computedAtTick: Int

    static func == (lhs: TankArenaPath, rhs: TankArenaPath) -> Bool {
        lhs.waypoints == rhs.waypoints
            && lhs.targetTile.col == rhs.targetTile.col
            && lhs.targetTile.row == rhs.targetTile.row
            && lhs.computedAtTick == rhs.computedAtTick
    }
}

enum TankArenaPathfinder {
    private static let neighborOffsets: [(dx: Int, dy: Int, cost: Float)] = [
        (-1, 0, 1.0),
        (1, 0, 1.0),
        (0, -1, 1.0),
        (0, 1, 1.0),
        (-1, -1, 1.414),
        (1, -1, 1.414),
        (-1, 1, 1.414),
        (1, 1, 1.414),
    ]
    private static let maxPathNodeCount = 250_000
    private static let maxSearchExpansions = 250_000

    static func findPath(
        from: TankArenaVector2, to: TankArenaVector2,
        terrain: [TankArenaTileType], width: Int, height: Int,
        currentTick: Int
    ) -> TankArenaPath? {
        let startCol = Int(floor(from.x))
        let startRow = Int(floor(from.y))
        let endCol = Int(floor(to.x))
        let endRow = Int(floor(to.y))

        guard startCol >= 0, startRow >= 0, startCol < width, startRow < height else { return nil }
        guard endCol >= 0, endRow >= 0, endCol < width, endRow < height else { return nil }

        let terrainCountResult = width.multipliedReportingOverflow(by: height)
        guard !terrainCountResult.overflow else { return nil }
        let totalNodeCount = terrainCountResult.partialValue
        guard totalNodeCount <= Self.maxPathNodeCount, totalNodeCount > 0 else { return nil }
        guard terrain.count == totalNodeCount else { return nil }

        let endIdx = endRow * width + endCol
        if terrain.indices.contains(endIdx), !terrain[endIdx].isPassable {
            return nil
        }

        let startIdx = startRow * width + startCol
        let directPath = startIdx == endIdx
        if directPath {
            return TankArenaPath(
                waypoints: [
                    TankArenaVector2(x: Double(startCol) + 0.5, y: Double(startRow) + 0.5),
                    TankArenaVector2(x: Double(endCol) + 0.5, y: Double(endRow) + 0.5),
                ],
                targetTile: (col: endCol, row: endRow),
                computedAtTick: currentTick
            )
        }

        let hasDirectPath = hasGridLineOfSight(
            from: (startCol, startRow),
            to: (endCol, endRow),
            terrain: terrain, width: width, height: height
        )
        if hasDirectPath {
            return TankArenaPath(
                waypoints: [
                    TankArenaVector2(x: Double(startCol) + 0.5, y: Double(startRow) + 0.5),
                    TankArenaVector2(x: Double(endCol) + 0.5, y: Double(endRow) + 0.5),
                ],
                targetTile: (col: endCol, row: endRow),
                computedAtTick: currentTick
            )
        }

        var gCost = Array(repeating: Float.infinity, count: totalNodeCount)
        var cameFrom = Array(repeating: -1, count: totalNodeCount)
        var closed = Array(repeating: false, count: totalNodeCount)

        gCost[startIdx] = 0

        var heap = BinaryMinHeap()
        heap.insert(node: startIdx, fCost: heuristic(startCol, startRow, endCol, endRow))
        var expansionCount = 0

        while let current = heap.extractMin() {
            expansionCount += 1
            guard expansionCount <= Self.maxSearchExpansions else { return nil }

            let cIdx = current.node
            if cIdx == endIdx {
                let gridPath = reconstructPath(cameFrom: cameFrom, end: endIdx, width: width)
                let smoothed = smoothPath(gridPath, terrain: terrain, width: width, height: height)
                return TankArenaPath(
                    waypoints: smoothed,
                    targetTile: (col: endCol, row: endRow),
                    computedAtTick: currentTick
                )
            }

            if closed[cIdx] { continue }
            closed[cIdx] = true

            let cx = cIdx % width
            let cy = cIdx / width

            for (dx, dy, baseCost) in neighborOffsets {
                let nx = cx + dx
                let ny = cy + dy
                guard nx >= 0, nx < width, ny >= 0, ny < height else { continue }

                let nIdx = ny * width + nx
                guard !closed[nIdx] else { continue }

                let tile = terrain[nIdx]
                guard tile.isPassable else { continue }

                if abs(dx) + abs(dy) == 2 {
                    let adj1 = terrain[cy * width + nx]
                    let adj2 = terrain[ny * width + cx]
                    if !adj1.isPassable || !adj2.isPassable {
                        continue
                    }
                }

                let terrainCost = Float(tile.pathfindingCost)
                let moveCost = baseCost * terrainCost
                let tentativeG = gCost[cIdx] + moveCost

                if tentativeG < gCost[nIdx] {
                    gCost[nIdx] = tentativeG
                    cameFrom[nIdx] = cIdx
                    let h = heuristic(nx, ny, endCol, endRow)
                    heap.insert(node: nIdx, fCost: tentativeG + h)
                }
            }
        }

        return nil
    }

    private static func heuristic(_ x1: Int, _ y1: Int, _ x2: Int, _ y2: Int) -> Float {
        let dx = Float(abs(x1 - x2))
        let dy = Float(abs(y1 - y2))
        return max(dx, dy) + (1.414 - 1.0) * min(dx, dy)
    }

    private static func reconstructPath(cameFrom: [Int], end: Int, width: Int) -> [(col: Int, row: Int)] {
        var path: [(col: Int, row: Int)] = []
        var current = end
        while current != -1 {
            let col = current % width
            let row = current / width
            path.append((col: col, row: row))
            current = cameFrom[current]
        }
        path.reverse()
        return path
    }

    static func smoothPath(
        _ gridPath: [(col: Int, row: Int)],
        terrain: [TankArenaTileType], width: Int, height: Int
    ) -> [TankArenaVector2] {
        guard gridPath.count >= 2 else {
            return gridPath.map { TankArenaVector2(x: Double($0.col) + 0.5, y: Double($0.row) + 0.5) }
        }

        var smoothed: [TankArenaVector2] = []
        smoothed.append(TankArenaVector2(x: Double(gridPath[0].col) + 0.5, y: Double(gridPath[0].row) + 0.5))

        var anchor = 0
        while anchor < gridPath.count - 1 {
            var farthest = anchor + 1
            for probe in (anchor + 2) ..< gridPath.count {
                if hasGridLineOfSight(
                    from: gridPath[anchor], to: gridPath[probe],
                    terrain: terrain, width: width, height: height
                ) {
                    farthest = probe
                }
            }
            smoothed.append(TankArenaVector2(
                x: Double(gridPath[farthest].col) + 0.5,
                y: Double(gridPath[farthest].row) + 0.5
            ))
            anchor = farthest
        }

        return smoothed
    }

    private static func hasGridLineOfSight(
        from: (col: Int, row: Int), to: (col: Int, row: Int),
        terrain: [TankArenaTileType], width: Int, height: Int
    ) -> Bool {
        var x = from.col
        var y = from.row
        let dx = abs(to.col - x)
        let dy = -abs(to.row - y)
        let sx = x < to.col ? 1 : -1
        let sy = y < to.row ? 1 : -1
        var err = dx + dy

        while true {
            if x == to.col, y == to.row { return true }
            guard x >= 0, x < width, y >= 0, y < height else { return false }
            let idx = y * width + x
            if !terrain[idx].isPassable, !(x == from.col && y == from.row) {
                return false
            }

            let twiceErr = err * 2
            if twiceErr >= dy {
                err += dy
                x += sx
            }
            if twiceErr <= dx {
                err += dx
                y += sy
            }
        }
    }
}

// MARK: - Binary Min-Heap

private struct BinaryMinHeap {
    struct Entry {
        var node: Int
        var fCost: Float
    }

    private var storage: [Entry] = []

    mutating func insert(node: Int, fCost: Float) {
        storage.append(Entry(node: node, fCost: fCost))
        siftUp(storage.count - 1)
    }

    mutating func extractMin() -> Entry? {
        guard !storage.isEmpty else { return nil }
        if storage.count == 1 { return storage.removeLast() }
        let min = storage[0]
        storage[0] = storage.removeLast()
        siftDown(0)
        return min
    }

    var isEmpty: Bool { storage.isEmpty }

    private mutating func siftUp(_ index: Int) {
        var i = index
        while i > 0 {
            let parent = (i - 1) / 2
            if storage[i].fCost < storage[parent].fCost {
                storage.swapAt(i, parent)
                i = parent
            } else {
                break
            }
        }
    }

    private mutating func siftDown(_ index: Int) {
        var i = index
        let count = storage.count
        while true {
            let left = 2 * i + 1
            let right = 2 * i + 2
            var smallest = i

            if left < count, storage[left].fCost < storage[smallest].fCost {
                smallest = left
            }
            if right < count, storage[right].fCost < storage[smallest].fCost {
                smallest = right
            }
            if smallest != i {
                storage.swapAt(i, smallest)
                i = smallest
            } else {
                break
            }
        }
    }
}
