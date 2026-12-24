import Foundation

enum TankArenaFogTileState: UInt8, Equatable, Sendable {
    case hidden
    case discovered
    case visible
}

struct TankArenaFogOfWarModel: Equatable, Sendable {
    private(set) var visibleTileIndices: Set<Int> = []
    private(set) var discoveredTileIndices: Set<Int> = []
    private(set) var rememberedTerrain: [TankArenaTileType] = []
    private(set) var rememberedPillboxes: [Int: TankArenaPillboxState] = [:]
    private var previousTick = -1

    mutating func ingest(_ snapshot: TankArenaSnapshot, playerIndex: Int) {
        if TankArenaTimelineGuard.shouldResetFogMemory(previousTick: previousTick, newTick: snapshot.tick) || rememberedTerrain.count != snapshot.terrain.count {
            reset()
        }
        previousTick = snapshot.tick
        if rememberedTerrain.isEmpty { rememberedTerrain = snapshot.terrain }
        ingestVisibleTileIndices(snapshot.visibleTileIndicesByPlayer[playerIndex] ?? [], tileCount: snapshot.terrain.count)
        // The bridge retains the previous array for delta encoding. Even a
        // same-value write would detach that entire copy-on-write buffer.
        for index in visibleTileIndices where rememberedTerrain[index] != snapshot.terrain[index] {
            rememberedTerrain[index] = snapshot.terrain[index]
        }
        let width = Int(snapshot.arenaSize.x)
        for pillbox in snapshot.pillboxes {
            let index = Int(floor(pillbox.position.y)) * width + Int(floor(pillbox.position.x))
            if visibleTileIndices.contains(index) { rememberedPillboxes[pillbox.id] = pillbox }
        }
    }

    mutating func reset() {
        visibleTileIndices.removeAll(keepingCapacity: true)
        discoveredTileIndices.removeAll(keepingCapacity: true)
        rememberedTerrain.removeAll(keepingCapacity: true)
        rememberedPillboxes.removeAll(keepingCapacity: true)
        previousTick = -1
    }

    mutating func sanitize(forTileCount tileCount: Int) {
        guard tileCount > 0 else {
            reset()
            return
        }
        visibleTileIndices = Set(visibleTileIndices.filter { $0 >= 0 && $0 < tileCount })
        discoveredTileIndices = Set(discoveredTileIndices.filter { $0 >= 0 && $0 < tileCount })
    }

    mutating func ingestVisibleTileIndices(_ visibleIndices: some Sequence<Int>, tileCount: Int) {
        guard tileCount > 0 else {
            reset()
            return
        }

        let bounds = 0..<tileCount
        visibleTileIndices.removeAll(keepingCapacity: true)
        visibleTileIndices.reserveCapacity(min(tileCount, visibleIndices.underestimatedCount))
        for index in visibleIndices where bounds.contains(index) {
            visibleTileIndices.insert(index)
        }

        // Direct updates can shrink the field. Only a bounded set with exactly
        // tileCount members guarantees that every visible tile is already known.
        for index in discoveredTileIndices where !bounds.contains(index) {
            discoveredTileIndices.remove(index)
        }
        if discoveredTileIndices.count < tileCount {
            discoveredTileIndices.formUnion(visibleTileIndices)
        }
    }

    /// One byte per terrain cell in snapshot order for the Godot bridge.
    func visibilityMask() -> Data {
        var mask = Data(repeating: 255, count: rememberedTerrain.count)
        mask.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) in
            for index in discoveredTileIndices where bytes.indices.contains(index) { bytes[index] = 174 }
            // Visible cells also belong to the discovered set. Paint them last.
            for index in visibleTileIndices where bytes.indices.contains(index) { bytes[index] = 0 }
        }
        return mask
    }

    func state(for tileIndex: Int) -> TankArenaFogTileState {
        if visibleTileIndices.contains(tileIndex) {
            return .visible
        }
        if discoveredTileIndices.contains(tileIndex) {
            return .discovered
        }
        return .hidden
    }

    /// Feather toward obscured neighbors inside known cells; unexplored cells stay opaque.
    func maskRGBA(width: Int, height: Int, samples: Int = 4) -> [UInt8] {
        let pixelWidth = width * samples
        var pixels = Array(repeating: UInt8(0), count: pixelWidth * height * samples * 4)
        func alpha(_ x: Int, _ y: Int) -> Double {
            guard x >= 0, y >= 0, x < width, y < height else { return 255 }
            switch state(for: y * width + x) {
            case .hidden: return 255
            case .discovered: return 174
            case .visible: return 0
            }
        }
        for y in 0..<height { for x in 0..<width {
            let base = alpha(x, y)
            for py in 0..<samples { for px in 0..<samples {
                var value = base
                if base < 255 {
                    let u = (Double(px) + 0.5) / Double(samples)
                    let v = (Double(py) + 0.5) / Double(samples)
                    for dy in -1...1 { for dx in -1...1 where dx != 0 || dy != 0 {
                        let neighbor = alpha(x + dx, y + dy)
                        guard neighbor > base else { continue }
                        let distanceX = dx < 0 ? u : (dx > 0 ? 1 - u : 0)
                        let distanceY = dy < 0 ? v : (dy > 0 ? 1 - v : 0)
                        let weight = max(0, 1 - hypot(distanceX, distanceY) / 0.7)
                        value = max(value, base + (neighbor - base) * weight)
                    } }
                }
                let row = height * samples - 1 - (y * samples + py)
                pixels[(row * pixelWidth + x * samples + px) * 4 + 3] = UInt8(value.rounded())
            } }
        } }
        return pixels
    }
}

enum TankArenaFogRenderer {
    static func overlayAlpha(for state: TankArenaFogTileState, settings: TankArenaRuntimeSettings) -> UInt8 {
        switch state {
        case .visible:
            return 0
        case .discovered:
            return settings.exploredFogAlpha(hiddenAlpha: settings.hiddenFogAlpha)
        case .hidden:
            return settings.hiddenFogAlpha
        }
    }

    static func shouldRevealOnMinimap(state: TankArenaFogTileState, settings: TankArenaRuntimeSettings) -> Bool {
        if settings.minimapRespectsFog {
            return state != .hidden
        }
        return true
    }
}

enum TankArenaTimelineGuard {
    static func shouldRefreshMinimapTexture(lastTerrainUpdateTick: Int, snapshotTick: Int, interval: Int = 10) -> Bool {
        if lastTerrainUpdateTick < 0 {
            return true
        }
        if snapshotTick < lastTerrainUpdateTick {
            return true
        }
        return snapshotTick - lastTerrainUpdateTick >= interval
    }

    static func shouldResetFogMemory(previousTick: Int, newTick: Int) -> Bool {
        if newTick <= 1, previousTick > 60 {
            return true
        }
        return newTick + 120 < previousTick
    }
}
