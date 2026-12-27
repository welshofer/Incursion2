import Foundation

struct TankArenaPath: Equatable {
    var waypoints: [TankArenaVector2]
    var targetTile: (col: Int, row: Int)
    var computedAtTick: Int
    var hullRadius: Double = 0.46

    static func == (lhs: TankArenaPath, rhs: TankArenaPath) -> Bool {
        lhs.waypoints == rhs.waypoints
            && lhs.targetTile.col == rhs.targetTile.col
            && lhs.targetTile.row == rhs.targetTile.row
            && lhs.computedAtTick == rhs.computedAtTick
            && lhs.hullRadius == rhs.hullRadius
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
        currentTick: Int, hullRadius: Double = 0.46,
        expansionBudget: Int = maxSearchExpansions
    ) -> TankArenaPath? {
        guard from.x.isFinite, from.y.isFinite, to.x.isFinite, to.y.isFinite,
              hullRadius.isFinite, hullRadius > 0, width > 0, height > 0,
              from.x >= 0, from.y >= 0, to.x >= 0, to.y >= 0,
              from.x < Double(width), to.x < Double(width),
              from.y < Double(height), to.y < Double(height) else { return nil }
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
        let startIdx = startRow * width + startCol
        guard hasHullClearance(from: from, to: from, radius: hullRadius,
                               terrain: terrain, width: width, height: height),
              hasHullClearance(from: to, to: to, radius: hullRadius,
                               terrain: terrain, width: width, height: height) else { return nil }

        if hasHullClearance(from: from, to: to, radius: hullRadius,
                            terrain: terrain, width: width, height: height) {
            return TankArenaPath(waypoints: [from, to], targetTile: (endCol, endRow),
                                 computedAtTick: currentTick, hullRadius: hullRadius)
        }

        // A shared grid node cannot represent a detour between two sub-tile endpoints.
        guard startIdx != endIdx else { return nil }

        func position(_ index: Int) -> TankArenaVector2 {
            if index == startIdx { return from }
            if index == endIdx { return to }
            return .init(x: Double(index % width) + 0.5, y: Double(index / width) + 0.5)
        }

        var gCost = Array(repeating: Float.infinity, count: totalNodeCount)
        var cameFrom = Array(repeating: -1, count: totalNodeCount)
        var closed = Array(repeating: false, count: totalNodeCount)

        // Interior nodes sit exactly at tile centers. For the sub-tile hulls used
        // here a step clears iff both centers clear, plus the two shared faces on
        // a diagonal. Test each center once. Arbitrary endpoints still use the
        // swept-circle test, as do all smoothing shortcuts.
        var clearance = Array(repeating: Int8(0), count: totalNodeCount)
        func clearCenter(_ index: Int) -> Bool {
            if clearance[index] == 0 {
                let point = position(index)
                clearance[index] = hasHullClearance(from: point, to: point, radius: hullRadius,
                    terrain: terrain, width: width, height: height) ? 1 : -1
            }
            return clearance[index] == 1
        }

        gCost[startIdx] = 0

        var heap = BinaryMinHeap()
        heap.insert(node: startIdx, fCost: heuristic(startCol, startRow, endCol, endRow))
        var expansionCount = 0

        // A legal resting pose between rocks can be narrower than the grid:
        // none of its eight neighboring cell centers clear a full-size hull.
        // Connect such endpoints to a second ring, testing the entire sweep.
        func needsConnector(_ col: Int, _ row: Int) -> Bool {
            let center = TankArenaVector2(x: Double(col) + 0.5, y: Double(row) + 0.5)
            return !hasHullClearance(from: center, to: center, radius: hullRadius,
                                     terrain: terrain, width: width, height: height)
        }
        let connectEnd = needsConnector(endCol, endRow)
        if needsConnector(startCol, startRow) {
            for dy in -2...2 {
                for dx in -2...2 where max(abs(dx), abs(dy)) == 2 {
                    let x = startCol + dx, y = startRow + dy
                    guard x >= 0, x < width, y >= 0, y < height else { continue }
                    let node = y * width + x
                    let point = position(node)
                    guard hasHullClearance(from: from, to: point, radius: hullRadius, terrain: terrain,
                                           width: width, height: height) else { continue }
                    cameFrom[node] = startIdx
                    gCost[node] = Float((point - from).length)
                    heap.insert(node: node, fCost: gCost[node] + heuristic(x, y, endCol, endRow))
                }
            }
        }

        while let current = heap.extractMin() {
            expansionCount += 1
            guard expansionCount <= min(expansionBudget, Self.maxSearchExpansions) else { return nil }

            let cIdx = current.node
            if cIdx == endIdx {
                let gridPath = reconstructPath(cameFrom: cameFrom, end: endIdx, width: width)
                let points = gridPath.map { position($0.row * width + $0.col) }
                let smoothed = smoothPoints(points, terrain: terrain, width: width, height: height, hullRadius: hullRadius)
                return TankArenaPath(
                    waypoints: smoothed,
                    targetTile: (col: endCol, row: endRow),
                    computedAtTick: currentTick, hullRadius: hullRadius
                )
            }

            if closed[cIdx] { continue }
            closed[cIdx] = true

            let cx = cIdx % width
            let cy = cIdx / width

            if connectEnd, max(abs(cx - endCol), abs(cy - endRow)) == 2,
               hasHullClearance(from: position(cIdx), to: to, radius: hullRadius,
                                terrain: terrain, width: width, height: height) {
                let cost = gCost[cIdx] + Float((position(cIdx) - to).length)
                if cost < gCost[endIdx] {
                    gCost[endIdx] = cost
                    cameFrom[endIdx] = cIdx
                    heap.insert(node: endIdx, fCost: cost)
                }
            }

            for (dx, dy, baseCost) in neighborOffsets {
                let nx = cx + dx
                let ny = cy + dy
                guard nx >= 0, nx < width, ny >= 0, ny < height else { continue }

                let nIdx = ny * width + nx
                guard !closed[nIdx] else { continue }

                let tile = terrain[nIdx]
                guard tile.isPassable else { continue }

                let terrainCost = Float(tile.pathfindingCost)
                let moveCost = baseCost * terrainCost
                let tentativeG = gCost[cIdx] + moveCost

                if tentativeG < gCost[nIdx] {
                    if cIdx == startIdx || nIdx == endIdx || hullRadius >= 1 {
                        guard hasHullClearance(from: position(cIdx), to: position(nIdx), radius: hullRadius,
                                               terrain: terrain, width: width, height: height) else { continue }
                    } else {
                        guard clearCenter(nIdx) else { continue }
                        if dx != 0 && dy != 0 &&
                            (!terrain[cy * width + nx].isPassable || !terrain[ny * width + cx].isPassable) { continue }
                    }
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
        terrain: [TankArenaTileType], width: Int, height: Int, hullRadius: Double = 0.46
    ) -> [TankArenaVector2] {
        smoothPoints(gridPath.map { .init(x: Double($0.col) + 0.5, y: Double($0.row) + 0.5) },
                     terrain: terrain, width: width, height: height, hullRadius: hullRadius)
    }

    private static func smoothPoints(
        _ points: [TankArenaVector2], terrain: [TankArenaTileType],
        width: Int, height: Int, hullRadius: Double
    ) -> [TankArenaVector2] {
        guard let first = points.first,
              hasHullClearance(from: first, to: first, radius: hullRadius,
                               terrain: terrain, width: width, height: height) else { return [] }
        var smoothed = [first]
        var anchor = 0
        while anchor < points.count - 1 {
            var farthest: Int?
            for probe in stride(from: points.count - 1, through: anchor + 1, by: -1) {
                if hasHullClearance(from: points[anchor], to: points[probe], radius: hullRadius,
                                    terrain: terrain, width: width, height: height) {
                    farthest = probe
                    break
                }
            }
            guard let farthest else { return [] }
            smoothed.append(points[farthest])
            anchor = farthest
        }
        return smoothed
    }

    /// Tests the entire swept circle against tile faces and rounded corner contacts.
    /// All path stages use this same rule, including the actual sub-tile endpoints.
    static func hasHullClearance(
        from: TankArenaVector2, to: TankArenaVector2, radius: Double,
        terrain: [TankArenaTileType], width: Int, height: Int
    ) -> Bool {
        let count = width.multipliedReportingOverflow(by: height)
        guard width > 0, height > 0, !count.overflow, terrain.count == count.partialValue,
              radius.isFinite, radius > 0, from.x.isFinite, from.y.isFinite,
              to.x.isFinite, to.y.isFinite else { return false }
        let minX = min(from.x, to.x) - radius, maxX = max(from.x, to.x) + radius
        let minY = min(from.y, to.y) - radius, maxY = max(from.y, to.y) + radius
        guard minX >= 0, minY >= 0, maxX < Double(width), maxY < Double(height) else { return false }
        let travel = to - from

        func intersectsBox(_ left: Double, _ bottom: Double, _ right: Double, _ top: Double) -> Bool {
            var entry = 0.0, exit = 1.0
            for (origin, delta, low, high) in [(from.x, travel.x, left, right), (from.y, travel.y, bottom, top)] {
                if abs(delta) < 1e-12 {
                    if origin < low || origin > high { return false }
                } else {
                    let a = (low - origin) / delta, b = (high - origin) / delta
                    entry = max(entry, min(a, b)); exit = min(exit, max(a, b))
                    if entry > exit { return false }
                }
            }
            return true
        }

        for row in Int(floor(minY))...Int(floor(maxY)) {
            for col in Int(floor(minX))...Int(floor(maxX)) where !terrain[row * width + col].isPassable {
                let x = Double(col), y = Double(row)
                if intersectsBox(x - radius, y, x + 1 + radius, y + 1)
                    || intersectsBox(x, y - radius, x + 1, y + 1 + radius) { return false }
                for corner in [TankArenaVector2(x: x, y: y), .init(x: x + 1, y: y),
                               .init(x: x, y: y + 1), .init(x: x + 1, y: y + 1)] {
                    if TankArenaCollision.circleEntry(from: from, to: to, center: corner, radius: radius) != nil {
                        return false
                    }
                }
            }
        }
        return true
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
