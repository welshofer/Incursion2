import Foundation

enum TankArenaMapGenerator {
    struct GeneratedMap {
        var terrain: [TankArenaTileType]
        var width: Int
        var height: Int
        var spawnPoints: [TankArenaVector2]
        var pickupSpawnPoints: [TankArenaVector2]
        var pillboxSpawnPoints: [TankArenaVector2]
        var facing: [(hull: Double, turret: Double)] = []

        /// Authored in opposing pairs. Keep each start's heading and respawn
        /// anchor together, without changing the player/team IDs or classes.
        mutating func swapApproaches() {
            for i in stride(from: 1, to: spawnPoints.count, by: 2) {
                spawnPoints.swapAt(i - 1, i)
                if facing.indices.contains(i) { facing.swapAt(i - 1, i) }
            }
        }
    }

    static func generate(
        width: Int, height: Int,
        playerCount: Int, pickupCount: Int,
        pillboxCount: Int = 3,
        randomSeed: inout UInt64
    ) -> GeneratedMap {
        var terrain = Array(repeating: TankArenaTileType.groundA, count: width * height)

        fillGround(terrain: &terrain, width: width, height: height, rng: &randomSeed)
        placePerimeterWalls(terrain: &terrain, width: width, height: height)

        let leaves = bspPartition(
            x: 1, y: 1,
            w: width - 2, h: height - 2,
            minSize: 8, rng: &randomSeed
        )
        placeRoomWalls(terrain: &terrain, width: width, leaves: leaves, rng: &randomSeed)

        let spawnPoints = computeSpawnPoints(width: width, height: height, playerCount: playerCount)
        let mapCenter = TankArenaVector2(x: Double(width) * 0.5, y: Double(height) * 0.5)

        var keyPoints: [TankArenaVector2] = spawnPoints
        keyPoints.append(mapCenter)
        keyPoints.append(TankArenaVector2(x: Double(width) * 0.5, y: 3.0))
        keyPoints.append(TankArenaVector2(x: Double(width) * 0.5, y: Double(height) - 3.0))
        keyPoints.append(TankArenaVector2(x: 3.0, y: Double(height) * 0.5))
        keyPoints.append(TankArenaVector2(x: Double(width) - 3.0, y: Double(height) * 0.5))

        carveRoadNetwork(terrain: &terrain, width: width, height: height, keyPoints: keyPoints, rng: &randomSeed)
        placeWaterCanals(
            terrain: &terrain,
            width: width,
            height: height,
            spawnPoints: spawnPoints,
            rng: &randomSeed
        )
        placeMudPatches(terrain: &terrain, width: width, height: height, count: 10, rng: &randomSeed)
        ensureConnectivity(terrain: &terrain, width: width, height: height, spawnPoints: spawnPoints)

        for sp in spawnPoints {
            clearRadius(terrain: &terrain, width: width, height: height, center: sp, radius: 3)
        }

        let pickupPoints = placePickups(
            terrain: terrain, width: width, height: height,
            count: pickupCount, spawnPoints: spawnPoints, rng: &randomSeed
        )

        let pillboxPoints = placePillboxes(
            terrain: terrain, width: width, height: height,
            count: pillboxCount, spawnPoints: spawnPoints, pickupPoints: pickupPoints, rng: &randomSeed
        )

        return GeneratedMap(
            terrain: terrain,
            width: width,
            height: height,
            spawnPoints: spawnPoints,
            pickupSpawnPoints: pickupPoints,
            pillboxSpawnPoints: pillboxPoints
        )
    }

    // MARK: - Phase 1: Fill Ground

    private static func fillGround(terrain: inout [TankArenaTileType], width: Int, height: Int, rng: inout UInt64) {
        for row in 0 ..< height {
            for col in 0 ..< width {
                let roll = Int(nextRandom(&rng) * 3.0)
                let tile: TankArenaTileType
                switch roll {
                case 0: tile = .groundA
                case 1: tile = .groundB
                default: tile = .groundC
                }
                terrain[row * width + col] = tile
            }
        }
    }

    // MARK: - Phase 2: Perimeter Walls

    private static func placePerimeterWalls(terrain: inout [TankArenaTileType], width: Int, height: Int) {
        for col in 0 ..< width {
            terrain[0 * width + col] = .wall
            terrain[(height - 1) * width + col] = .wall
        }
        for row in 0 ..< height {
            terrain[row * width + 0] = .wall
            terrain[row * width + (width - 1)] = .wall
        }
    }

    // MARK: - Phase 3: BSP Partition

    struct BSPLeaf {
        var x: Int
        var y: Int
        var w: Int
        var h: Int
    }

    private static func bspPartition(
        x: Int, y: Int, w: Int, h: Int,
        minSize: Int, rng: inout UInt64
    ) -> [BSPLeaf] {
        if w < minSize * 2, h < minSize * 2 {
            return [BSPLeaf(x: x, y: y, w: w, h: h)]
        }

        let splitHorizontal: Bool
        if w < minSize * 2 {
            splitHorizontal = true
        } else if h < minSize * 2 {
            splitHorizontal = false
        } else {
            splitHorizontal = nextRandom(&rng) < 0.5
        }

        if splitHorizontal {
            guard h >= minSize * 2 else {
                return [BSPLeaf(x: x, y: y, w: w, h: h)]
            }
            let splitRatio = 0.35 + nextRandom(&rng) * 0.30
            let splitAt = y + max(minSize, Int(Double(h) * splitRatio))
            let topH = splitAt - y
            let bottomH = h - topH

            if topH < minSize || bottomH < minSize {
                return [BSPLeaf(x: x, y: y, w: w, h: h)]
            }

            var result = bspPartition(x: x, y: y, w: w, h: topH, minSize: minSize, rng: &rng)
            result += bspPartition(x: x, y: splitAt, w: w, h: bottomH, minSize: minSize, rng: &rng)
            return result
        } else {
            guard w >= minSize * 2 else {
                return [BSPLeaf(x: x, y: y, w: w, h: h)]
            }
            let splitRatio = 0.35 + nextRandom(&rng) * 0.30
            let splitAt = x + max(minSize, Int(Double(w) * splitRatio))
            let leftW = splitAt - x
            let rightW = w - leftW

            if leftW < minSize || rightW < minSize {
                return [BSPLeaf(x: x, y: y, w: w, h: h)]
            }

            var result = bspPartition(x: x, y: y, w: leftW, h: h, minSize: minSize, rng: &rng)
            result += bspPartition(x: splitAt, y: y, w: rightW, h: h, minSize: minSize, rng: &rng)
            return result
        }
    }

    // MARK: - Phase 4: Room Walls with Doors

    private static func placeRoomWalls(terrain: inout [TankArenaTileType], width: Int, leaves: [BSPLeaf], rng: inout UInt64) {
        for leaf in leaves {
            for col in leaf.x ..< (leaf.x + leaf.w) {
                setWall(&terrain, width: width, col: col, row: leaf.y)
                setWall(&terrain, width: width, col: col, row: leaf.y + leaf.h - 1)
            }
            for row in leaf.y ..< (leaf.y + leaf.h) {
                setWall(&terrain, width: width, col: leaf.x, row: row)
                setWall(&terrain, width: width, col: leaf.x + leaf.w - 1, row: row)
            }

            punchDoors(terrain: &terrain, width: width, leaf: leaf, rng: &rng)
        }
    }

    private static func punchDoors(terrain: inout [TankArenaTileType], width: Int, leaf: BSPLeaf, rng: inout UInt64) {
        let doorWidth = 3
        // Seeded shuffle instead of system RNG
        var sides = [0, 1, 2, 3]
        for i in stride(from: 3, through: 1, by: -1) {
            let j = Int(nextRandom(&rng) * Double(i + 1))
            sides.swapAt(i, j)
        }
        let doorCount = 2 + Int(nextRandom(&rng) * 2.0) // 2-3 doors per room

        for i in 0 ..< min(doorCount, sides.count) {
            let side = sides[i]
            switch side {
            case 0: // top
                let maxStart = leaf.x + leaf.w - doorWidth - 1
                guard maxStart > leaf.x + 1 else { continue }
                let doorStart = leaf.x + 1 + Int(nextRandom(&rng) * Double(maxStart - leaf.x - 1))
                for offset in 0 ..< doorWidth {
                    clearTile(&terrain, width: width, col: doorStart + offset, row: leaf.y)
                    if leaf.y - 1 > 0 { clearTile(&terrain, width: width, col: doorStart + offset, row: leaf.y - 1) }
                }
            case 1: // bottom
                let maxStart = leaf.x + leaf.w - doorWidth - 1
                guard maxStart > leaf.x + 1 else { continue }
                let doorStart = leaf.x + 1 + Int(nextRandom(&rng) * Double(maxStart - leaf.x - 1))
                let height = terrain.count / width
                for offset in 0 ..< doorWidth {
                    clearTile(&terrain, width: width, col: doorStart + offset, row: leaf.y + leaf.h - 1)
                    if leaf.y + leaf.h < height - 1 { clearTile(&terrain, width: width, col: doorStart + offset, row: leaf.y + leaf.h) }
                }
            case 2: // left
                let maxStart = leaf.y + leaf.h - doorWidth - 1
                guard maxStart > leaf.y + 1 else { continue }
                let doorStart = leaf.y + 1 + Int(nextRandom(&rng) * Double(maxStart - leaf.y - 1))
                for offset in 0 ..< doorWidth {
                    clearTile(&terrain, width: width, col: leaf.x, row: doorStart + offset)
                    if leaf.x - 1 > 0 { clearTile(&terrain, width: width, col: leaf.x - 1, row: doorStart + offset) }
                }
            case 3: // right
                let maxStart = leaf.y + leaf.h - doorWidth - 1
                guard maxStart > leaf.y + 1 else { continue }
                let doorStart = leaf.y + 1 + Int(nextRandom(&rng) * Double(maxStart - leaf.y - 1))
                for offset in 0 ..< doorWidth {
                    clearTile(&terrain, width: width, col: leaf.x + leaf.w - 1, row: doorStart + offset)
                    if leaf.x + leaf.w < width - 1 { clearTile(&terrain, width: width, col: leaf.x + leaf.w, row: doorStart + offset) }
                }
            default:
                break
            }
        }
    }

    // MARK: - Phase 5: Road Network

    private static func carveRoadNetwork(
        terrain: inout [TankArenaTileType], width: Int, height: Int,
        keyPoints: [TankArenaVector2], rng: inout UInt64
    ) {
        guard keyPoints.count >= 2 else { return }

        var connected: Set<Int> = [0]
        var remaining = Set(1 ..< keyPoints.count)

        while !remaining.isEmpty {
            var bestFrom = 0
            var bestTo = 1
            var bestDist = Double.infinity

            for ci in connected {
                for ri in remaining {
                    let delta = keyPoints[ci] - keyPoints[ri]
                    let dist = delta.lengthSquared
                    if dist < bestDist {
                        bestDist = dist
                        bestFrom = ci
                        bestTo = ri
                    }
                }
            }

            carvePath(
                terrain: &terrain, width: width, height: height,
                from: keyPoints[bestFrom], to: keyPoints[bestTo],
                tileType: .road, pathWidth: 2
            )

            connected.insert(bestTo)
            remaining.remove(bestTo)
        }
    }

    private static func carvePath(
        terrain: inout [TankArenaTileType], width: Int, height: Int,
        from: TankArenaVector2, to: TankArenaVector2,
        tileType: TankArenaTileType, pathWidth: Int
    ) {
        let startCol = Int(from.x)
        let startRow = Int(from.y)
        let endCol = Int(to.x)
        let endRow = Int(to.y)

        var col = startCol
        var row = startRow

        while col != endCol || row != endRow {
            for dCol in 0 ..< pathWidth {
                for dRow in 0 ..< pathWidth {
                    let c = col + dCol
                    let r = row + dRow
                    if c >= 1, c < width - 1, r >= 1, r < height - 1 {
                        let idx = r * width + c
                        let existing = terrain[idx]
                        if existing == .water, tileType == .road {
                            terrain[idx] = .bridge
                        } else {
                            terrain[idx] = tileType
                        }
                    }
                }
            }

            if col != endCol {
                col += col < endCol ? 1 : -1
            } else if row != endRow {
                row += row < endRow ? 1 : -1
            }
        }
    }

    // MARK: - Phase 6: Water Canals + Bridges

    private static func placeWaterCanals(
        terrain: inout [TankArenaTileType], width: Int, height: Int,
        spawnPoints: [TankArenaVector2], rng: inout UInt64
    ) {
        guard width >= 20, height >= 20 else { return }

        func canFlood(col: Int, row: Int) -> Bool {
            guard col >= 1, col < width - 1, row >= 1, row < height - 1 else { return false }
            let position = TankArenaVector2(x: Double(col) + 0.5, y: Double(row) + 0.5)
            let nearSpawn = spawnPoints.contains { spawn in
                (spawn - position).lengthSquared < 36.0
            }
            return !nearSpawn
        }

        func flood(col: Int, row: Int) {
            guard canFlood(col: col, row: row) else { return }
            let idx = row * width + col
            let current = terrain[idx]
            guard current != .wall else { return }

            if current == .road {
                terrain[idx] = .bridge
            } else if current != .bridge {
                terrain[idx] = .water
            }
        }

        let horizontalCanalCount = 1 + Int(nextRandom(&rng) * 2.0)
        for _ in 0 ..< horizontalCanalCount {
            let baseRow = max(4, Int(Double(height) * (0.25 + (nextRandom(&rng) * 0.5))))
            let amplitude = 1 + Int(nextRandom(&rng) * 2.0)
            let frequency = 0.05 + (nextRandom(&rng) * 0.07)
            let phase = nextRandom(&rng) * Double.pi * 2
            let halfWidth = 1 + Int(nextRandom(&rng) * 2.0)

            for col in 1 ..< (width - 1) {
                let waveOffset = Int(round(sin((Double(col) * frequency) + phase) * Double(amplitude)))
                let centerRow = min(max(baseRow + waveOffset, 2), height - 3)
                for row in (centerRow - halfWidth) ... (centerRow + halfWidth) {
                    flood(col: col, row: row)
                }
            }
        }

        if nextRandom(&rng) < 0.65 {
            let baseCol = max(4, Int(Double(width) * (0.25 + (nextRandom(&rng) * 0.5))))
            let amplitude = 1 + Int(nextRandom(&rng) * 2.0)
            let frequency = 0.05 + (nextRandom(&rng) * 0.06)
            let phase = nextRandom(&rng) * Double.pi * 2
            let halfWidth = 1 + Int(nextRandom(&rng) * 2.0)

            for row in 1 ..< (height - 1) {
                let waveOffset = Int(round(cos((Double(row) * frequency) + phase) * Double(amplitude)))
                let centerCol = min(max(baseCol + waveOffset, 2), width - 3)
                for col in (centerCol - halfWidth) ... (centerCol + halfWidth) {
                    flood(col: col, row: row)
                }
            }
        }
    }

    // MARK: - Phase 7: Mud Patches

    private static func placeMudPatches(terrain: inout [TankArenaTileType], width: Int, height: Int, count: Int, rng: inout UInt64) {
        for _ in 0 ..< count {
            let cx = 5 + Int(nextRandom(&rng) * Double(max(1, width - 10)))
            let cy = 5 + Int(nextRandom(&rng) * Double(max(1, height - 10)))
            let radius = 1 + Int(nextRandom(&rng) * 3.0)

            for row in (cy - radius) ... (cy + radius) {
                for col in (cx - radius) ... (cx + radius) {
                    guard col >= 1, col < width - 1, row >= 1, row < height - 1 else { continue }
                    let idx = row * width + col
                    if terrain[idx].isPassable, terrain[idx] != .road, terrain[idx] != .bridge {
                        terrain[idx] = .mud
                    }
                }
            }
        }
    }

    // MARK: - Phase 8: Connectivity Validation

    private static func ensureConnectivity(
        terrain: inout [TankArenaTileType], width: Int, height: Int,
        spawnPoints: [TankArenaVector2]
    ) {
        guard let first = spawnPoints.first else { return }
        let startCol = Int(first.x)
        let startRow = Int(first.y)

        // BFS from the first spawn to find all reachable tiles
        var visited = Array(repeating: false, count: width * height)
        var queue: [(Int, Int)] = [(startCol, startRow)]
        visited[startRow * width + startCol] = true

        var head = 0
        while head < queue.count {
            let (cx, cy) = queue[head]
            head += 1
            for (dx, dy) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let nx = cx + dx
                let ny = cy + dy
                guard nx >= 0, nx < width, ny >= 0, ny < height else { continue }
                let idx = ny * width + nx
                guard !visited[idx], terrain[idx].isPassable else { continue }
                visited[idx] = true
                queue.append((nx, ny))
            }
        }

        // Connect any unreachable spawn points
        for sp in spawnPoints.dropFirst() {
            let col = Int(sp.x)
            let row = Int(sp.y)
            let idx = row * width + col
            if !visited[idx] {
                carvePath(
                    terrain: &terrain, width: width, height: height,
                    from: first, to: sp,
                    tileType: .groundA, pathWidth: 2
                )
            }
        }

        // Find and connect ALL disconnected non-wall regions.
        // Any non-wall tile not reached by BFS is in a walled-off pocket.
        // Convert isolated pockets smaller than a threshold to walls,
        // and carve corridors to larger ones.
        let minRegionSize = 6
        var regionVisited = visited // copy
        for row in 1 ..< (height - 1) {
            for col in 1 ..< (width - 1) {
                let idx = row * width + col
                guard !regionVisited[idx], terrain[idx] != .wall else { continue }

                // BFS to find this disconnected region
                var regionTiles: [(Int, Int)] = []
                var regionQueue: [(Int, Int)] = [(col, row)]
                regionVisited[idx] = true
                var rHead = 0
                while rHead < regionQueue.count {
                    let (rx, ry) = regionQueue[rHead]
                    rHead += 1
                    regionTiles.append((rx, ry))
                    for (dx, dy) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                        let nx = rx + dx
                        let ny = ry + dy
                        guard nx >= 0, nx < width, ny >= 0, ny < height else { continue }
                        let nIdx = ny * width + nx
                        guard !regionVisited[nIdx], terrain[nIdx] != .wall else { continue }
                        regionVisited[nIdx] = true
                        regionQueue.append((nx, ny))
                    }
                }

                if regionTiles.count < minRegionSize {
                    // Small pocket: fill with walls to avoid useless fogged gaps
                    for (tc, tr) in regionTiles {
                        terrain[tr * width + tc] = .wall
                    }
                } else {
                    // Large pocket: carve a corridor to connect it to the main region
                    let center = regionTiles[regionTiles.count / 2]
                    let from = TankArenaVector2(x: Double(center.0) + 0.5, y: Double(center.1) + 0.5)
                    carvePath(
                        terrain: &terrain, width: width, height: height,
                        from: first, to: from,
                        tileType: .groundA, pathWidth: 2
                    )
                }
            }
        }
    }

    // MARK: - Phase 9: Spawn Clearing

    private static func clearRadius(terrain: inout [TankArenaTileType], width: Int, height: Int, center: TankArenaVector2, radius: Int) {
        let cx = Int(center.x)
        let cy = Int(center.y)
        for row in (cy - radius) ... (cy + radius) {
            for col in (cx - radius) ... (cx + radius) {
                guard col >= 1, col < width - 1, row >= 1, row < height - 1 else { continue }
                let idx = row * width + col
                if terrain[idx] == .wall || terrain[idx] == .mud || terrain[idx] == .water || terrain[idx] == .bridge {
                    terrain[idx] = .groundA
                }
            }
        }
    }

    // MARK: - Phase 10: Pickup Placement

    private static func placePickups(
        terrain: [TankArenaTileType], width: Int, height: Int,
        count: Int, spawnPoints: [TankArenaVector2], rng: inout UInt64
    ) -> [TankArenaVector2] {
        var points: [TankArenaVector2] = []
        var attempts = 0

        while points.count < count, attempts < count * 50 {
            attempts += 1
            let col = 3 + Int(nextRandom(&rng) * Double(max(1, width - 6)))
            let row = 3 + Int(nextRandom(&rng) * Double(max(1, height - 6)))
            let idx = row * width + col
            guard terrain[idx].isPassable else { continue }

            let pos = TankArenaVector2(x: Double(col) + 0.5, y: Double(row) + 0.5)

            let tooCloseToSpawn = spawnPoints.contains { sp in
                (sp - pos).lengthSquared < 25.0
            }
            guard !tooCloseToSpawn else { continue }

            let tooCloseToExisting = points.contains { p in
                (p - pos).lengthSquared < 16.0
            }
            guard !tooCloseToExisting else { continue }

            points.append(pos)
        }

        return points
    }

    // MARK: - Phase 10: Pillbox Placement

    private static func placePillboxes(
        terrain: [TankArenaTileType], width: Int, height: Int,
        count: Int, spawnPoints: [TankArenaVector2], pickupPoints: [TankArenaVector2], rng: inout UInt64
    ) -> [TankArenaVector2] {
        var points: [TankArenaVector2] = []
        var attempts = 0

        while points.count < count, attempts < count * 80 {
            attempts += 1
            let col = 15 + Int(nextRandom(&rng) * Double(max(1, width - 30)))
            let row = 15 + Int(nextRandom(&rng) * Double(max(1, height - 30)))
            let idx = row * width + col
            guard terrain[idx] != .wall else { continue }

            let pos = TankArenaVector2(x: Double(col) + 0.5, y: Double(row) + 0.5)

            // Keep away from player spawns
            let tooCloseToSpawn = spawnPoints.contains { sp in
                (sp - pos).lengthSquared < 225.0 // 15 tiles
            }
            guard !tooCloseToSpawn else { continue }

            let tooCloseToPickup = pickupPoints.contains { p in
                (p - pos).lengthSquared < 1.0
            }
            guard !tooCloseToPickup else { continue }

            // Keep away from other pillboxes
            let tooCloseToExisting = points.contains { p in
                (p - pos).lengthSquared < 100.0 // 10 tiles
            }
            guard !tooCloseToExisting else { continue }

            // Ensure surrounding tiles are passable (pillbox needs open space)
            var blockedNeighbors = 0
            for (dc, dr) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let nc = col + dc
                let nr = row + dr
                if nc >= 0, nr >= 0, nc < width, nr < height {
                    let nIdx = nr * width + nc
                    if terrain[nIdx] == .wall { blockedNeighbors += 1 }
                }
            }
            guard blockedNeighbors <= 1 else { continue }

            points.append(pos)
        }

        return points
    }

    // MARK: - Spawn Points

    private static func computeSpawnPoints(width: Int, height: Int, playerCount: Int) -> [TankArenaVector2] {
        let margin = 4.5
        let positions = [
            TankArenaVector2(x: margin, y: margin),
            TankArenaVector2(x: Double(width) - margin, y: margin),
            TankArenaVector2(x: margin, y: Double(height) - margin),
            TankArenaVector2(x: Double(width) - margin, y: Double(height) - margin),
        ]
        return Array(positions.prefix(playerCount))
    }

    // MARK: - Tile Helpers

    private static func setWall(_ terrain: inout [TankArenaTileType], width: Int, col: Int, row: Int) {
        let idx = row * width + col
        guard idx >= 0, idx < terrain.count else { return }
        terrain[idx] = .wall
    }

    private static func clearTile(_ terrain: inout [TankArenaTileType], width: Int, col: Int, row: Int) {
        let idx = row * width + col
        guard idx >= 0, idx < terrain.count else { return }
        if terrain[idx] == .wall {
            terrain[idx] = .groundA
        }
    }

    private static func nextRandom(_ state: inout UInt64) -> Double {
        state = state &* 2862933555777941757 &+ 3037000493
        let upper = state >> 11
        return Double(upper) / Double(UInt64.max >> 11)
    }
}
