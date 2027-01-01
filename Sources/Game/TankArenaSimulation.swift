import Foundation

final class TankArenaSimulation {
    static var ticksPerSecond: Int { TankArenaPhysicsConfig.v1.ticksPerSecond }

    private let config: TankArenaV1Config
    var matchRules: TankArenaMatchRules { config.rules }
    private let arenaSize: TankArenaVector2
    private let battlefield: TankArenaMapGenerator.GeneratedMap?
    private let usesCanalArena: Bool
    private let trainingMode: Bool
    private let humanPlayerCount: Int
    private let humanPlayerIndicesSet: Set<Int>

    private var ticksPerSecond: Int { config.physics.ticksPerSecond }
    private var tankCollisionRadiusTiles: Double { config.physics.tankCollisionRadius }
    private var projectileCollisionRadiusTiles: Double { config.physics.projectileCollisionRadius }
    private var mineTriggerRadiusTiles: Double { config.physics.mineTriggerRadius }
    private var mineExplosionDamage: Int { config.physics.mineExplosionDamage }
    private var mineWallExplosionDamage: Int { config.physics.mineWallExplosionDamage }
    private var mineWallExplosionRadiusTiles: Double { config.physics.mineWallExplosionRadiusTiles }
    private var mineArmTicks: Int { config.physics.mineArmTicks }
    private var mineLifetimeTicks: Int { config.physics.mineLifetimeTicks }
    private var mineDropCooldownTicks: Int { config.physics.mineDropCooldownTicks }
    private var minesPerSpawn: Int { config.physics.minesPerSpawn }
    private var destructibleWallMaxHealth: Int { config.physics.destructibleWallMaxHealth }
    private var projectileWallDamageScale: Double { config.physics.projectileWallDamageScale }
    private var projectileWallSplashRadiusTiles: Double { config.physics.projectileWallSplashRadiusTiles }
    private var artilleryWallDamageScale: Double { config.physics.artilleryWallDamageScale }
    private var nukeWallDamage: Int { config.physics.nukeWallDamage }
    private var visionRangeTiles: Double { config.physics.visionRange }
    private var ghostMaxAgeTicks: Int { config.physics.ghostMaxAgeTicks }
    private var nukeRadiusTiles: Double { config.physics.nukeRadiusTiles }
    private var nukeDamageMultiplier: Double { config.physics.nukeDamageMultiplier }
    private var artilleryRadiusTiles: Double { config.physics.artilleryRadiusTiles }
    private var artilleryDamageMultiplier: Double { config.physics.artilleryDamageMultiplier }
    private var artilleryTargetDistance: Double { config.physics.artilleryTargetDistance }
    private var artilleryDelaySeconds: Double { config.physics.artilleryDelaySeconds }
    private var hullTurnSpeedLossFactor: Double { config.physics.hullTurnSpeedLossFactor }
    private var minePlacementBackwardOffset: Double { config.physics.minePlacementBackwardOffset }
    private var minePlacementSpacing: Double { config.physics.minePlacementSpacing }
    private var projectileSpawnOffset: Double { config.physics.projectileSpawnOffset }
    private var ricochetSafetyStep: Double { config.physics.ricochetSafetyStep }
    private var arenaBoundaryMargin: Double { config.physics.arenaBoundaryMargin }
    private var projectileBoundaryMargin: Double { config.physics.projectileBoundaryMargin }
    private var tankHitRadius: Double { config.physics.tankHitRadius }
    private var maximumShellRangeTiles: Double { config.physics.maximumShellRangeTiles ?? 22 }
    private var pickupConsumeRadius: Double { config.physics.pickupConsumeRadius }
    private var killRewardEnabled: Bool { config.killRewards.enabled }
    private var killRewardHealFraction: Double { config.killRewards.healFractionOfMaxHealth }
    private var killRewardMineBonus: Int { config.killRewards.mineReward }
    private var killRewardMineCarryCap: Int { config.killRewards.mineCarryCap }

    private var currentBotUpdateIndex = 0
    private struct PathCacheKey: Hashable {
        var fromX: Double
        var fromY: Double
        var toX: Double
        var toY: Double
        var hullRadius: Double
        var terrainRevision: UInt64
        var observer: Int?
    }
    private var pathCache: [PathCacheKey: TankArenaPath] = [:]
    private var terrainRevision: UInt64 = 0

    var currentTick: Int { tickValue }
    var hasTerrainChangesThisTick: Bool { !terrainChangesByTileIndexThisTick.isEmpty }

    // Value-semantic storage is shared until each recipient applies its own restrictions.
    // Every public operation that changes current state invalidates this cache, even
    // when the tick does not change (restore/admin operations).
    private var commonSnapshotCache: TankArenaSnapshot?
    #if DEBUG
    private(set) var commonSnapshotBuildCount = 0
    private(set) var diagnosticChecksumBuildCount = 0
    #endif

    private var tickValue = 0
    private var winnerPlayerIndex: Int?

    private var nextTankID = 1
    private var nextProjectileID = 1
    private var nextImpactID = 1
    private var nextPickupID = 1
    private var nextMineID = 1
    private var nextEffectID = 1
    private var nextPillboxID = 1

    private var tanksByPlayerIndex: [Int: TankArenaTankState] = [:]
    private var players: [Int: TankArenaPlayerKind] = [:]
    private var inputsByPlayerIndex: [Int: TankArenaInputState] = [:]
    private var actionInboxes: [Int: TankArenaActionInbox] = [:]

    private var projectiles: [TankArenaProjectileState] = []
    private var impacts: [TankArenaImpactState] = []
    private var impactAudience: [Int: Set<Int>] = [:]
    private var cueSequences: [Int: Int] = [:]
    private var combatCues: [Int: [TankArenaCombatCue]] = [:]
    private var pickups: [TankArenaPickupState] = []
    private var mines: [TankArenaMineState] = []
    private var defensesByPlayer: [Int: Int] = [:]
    private var pickupSpawnPoints: [TankArenaVector2] = []
    private var terrain: [TankArenaTileType] = [] {
        didSet {
            terrainRevision &+= 1
            pathCache.removeAll(keepingCapacity: true)
        }
    }
    private var destructibleWallHealthByTileIndex: [Int: Int] = [:]
    private var terrainChangesByTileIndexThisTick: [Int: TankArenaTileType] = [:]
    // Everyone starts with the authored map. A destroyed barricade (e.g. a
    // mine blast in fog) only becomes new information when the tile is seen.
    private var knownTerrain: [Int: [TankArenaTileType]] = [:]
    private var unseenChanges: [Int: Set<Int>] = [:]
    // A dynamic packet can overtake the reliable reveal. Repeat visible
    // changes through the next full-state interval without exposing the tile
    // to players who have yet to see it.
    private var revealedChanges: [Int: [(tick: Int, change: TankArenaTileChange)]] = [:]

    private var botMemories: [Int: TankArenaBotMemory] = [:]
    private var lastKnownEnemyPositions: [Int: [Int: (position: TankArenaVector2, bodyAngle: Double, tick: Int)]] = [:]
    private var damageEventsThisTick: [TankArenaDamageEvent] = []

    private var pillboxes: [TankArenaPillboxState] = []
    private var pillboxSpawnPoints: [TankArenaVector2] = []

    private var smokeClouds: [TankArenaSmokeCloudState] = []
    private var radarPings: [TankArenaRadarPingState] = []
    private var artilleryStrikes: [TankArenaArtilleryStrikeState] = []

    private var randomState: UInt64
    private let middlePatrol: Int
    private let maxInputQueueAheadTicks = 90
    private let inputQueueCleanupThreshold = 2
    private let maxInputReplayTicks = 1
    private let maxInputQueueSize = 16
    private var inputQueueByPlayerIndex: [Int: [Int: TankArenaInputState]] = [:]
    private let maxInputSkewTicks = 24
    private var visibleTileIndicesByPlayerCache: [Int: [Int]] = [:]

    private struct VisibilityCircle: Equatable {
        let position: TankArenaVector2
        let radius: Double
    }

    private struct VisibilityInputs: Equatable {
        let position: TankArenaVector2?
        let terrainRevision: UInt64
        let smoke: [VisibilityCircle]
        let radar: [VisibilityCircle]
    }

    private var visibilityInputsByPlayer: [Int: VisibilityInputs] = [:]
    private(set) var visibilityRevision: Int = 0
    private(set) var visibilityRecomputationCount: Int = 0
    private(set) var visibilityReuseCount: Int = 0
    // Internal opt-out provides a full-recomputation oracle for regression tests.
    var reusesVisibilityResults = true

    init(
        config: TankArenaV1Config = .v1,
        humanPlayerCount: Int = 1,
        arenaWidthTiles: Int = 100,
        arenaHeightTiles: Int = 100,
        randomSeed: UInt64 = 0xC0FFEE,
        humanPlayerIndices: Set<Int>? = nil,
        classSelections: [Int: TankClass]? = nil,
        usesCanalArena: Bool = false,
        battlefield: TankArenaMapGenerator.GeneratedMap? = nil,
        trainingMode: Bool = false,
        centerApproachBot: Int? = nil
    ) throws {
        try config.validate()
        guard (1 ... 4).contains(humanPlayerCount) else {
            throw TankArenaSimulationError.invalidHumanPlayerCount(humanPlayerCount)
        }
        guard arenaWidthTiles >= 12, arenaHeightTiles >= 12 else {
            throw TankArenaSimulationError.invalidArenaSize(width: arenaWidthTiles, height: arenaHeightTiles)
        }
        if usesCanalArena && (arenaWidthTiles != TankArenaCanalMap.width || arenaHeightTiles != TankArenaCanalMap.height) {
            throw TankArenaSimulationError.invalidCanalArenaSize
        }
        for tankClass in TankClass.allCases where config.classTuning[tankClass] == nil {
            throw TankArenaSimulationError.invalidClassTuning(tankClass)
        }

        if let battlefield, battlefield.width != arenaWidthTiles || battlefield.height != arenaHeightTiles || battlefield.terrain.count != arenaWidthTiles * arenaHeightTiles {
            throw TankArenaSimulationError.invalidArenaSize(width: arenaWidthTiles, height: arenaHeightTiles)
        }
        self.battlefield = battlefield
        self.trainingMode = trainingMode
        self.usesCanalArena = usesCanalArena
        self.config = config
        self.humanPlayerCount = humanPlayerCount
        if let humanPlayerIndices {
            self.humanPlayerIndicesSet = humanPlayerIndices
        } else {
            self.humanPlayerIndicesSet = Set(1 ... humanPlayerCount)
        }
        arenaSize = TankArenaVector2(x: Double(arenaWidthTiles), y: Double(arenaHeightTiles))
        randomState = randomSeed
        // Vary who takes the central crossing without advancing the loot
        // or aiming generator. No enemy location is involved in routing.
        let humans = self.humanPlayerIndicesSet
        let botSeats = (1...config.rules.maxPlayers).filter { !humans.contains($0) }
        middlePatrol = centerApproachBot ?? (botSeats.isEmpty ? 2 : botSeats[Int(randomSeed % UInt64(botSeats.count))])

        initializeTerrain()
        initializePlayersAndTanks(classSelections: classSelections)
        initializePickups()
        initializePillboxes()
        refreshVisibleTileCache()
    }

    func currentLife(of playerIndex: Int) -> Int? {
        guard let tank = tanksByPlayerIndex[playerIndex], tank.isAlive else { return nil }
        return tank.deaths
    }

    func resolvedAction(for player: Int) -> Bool {
        actionInboxes[player]?.lastDecisionTick == tickValue
    }

    func revealedTerrain(for player: Int) -> Bool {
        revealedChanges[player]?.last?.tick == tickValue
    }

    func submit(_ action: TankArenaAction, for playerIndex: Int) {
        actionInboxes[playerIndex]?.submit(action)
    }

    func cancelActions(for playerIndex: Int) {
        actionInboxes[playerIndex]?.cancel()
    }

    func setInput(for playerIndex: Int, input: TankArenaInputState, forTick tick: Int? = nil) {
        guard players[playerIndex] == .human else { return }

        let requestedTick = tick ?? (tickValue + 1)
        let normalizedTick = max(0, requestedTick)
        if tick != nil {
            let earliestAcceptedTick = tickValue - maxInputSkewTicks
            guard normalizedTick >= earliestAcceptedTick else { return }
        }
        guard normalizedTick <= tickValue + maxInputQueueAheadTicks else { return }

        let targetTick = tick == nil ? (tickValue + 1) : normalizedTick
        guard targetTick <= tickValue + maxInputQueueAheadTicks else { return }

        let sanitizedInput = sanitizedInputState(for: input)

        var queue = inputQueueByPlayerIndex[playerIndex] ?? [:]
        queue[targetTick] = sanitizedInput
        pruneInputQueue(&queue, currentTick: tickValue)
        inputQueueByPlayerIndex[playerIndex] = queue
    }

    func snapshot(forPlayerIndex playerIndex: Int = 1) -> TankArenaSnapshot {
        var view = commonSnapshot()
        view.stateChecksum = computeStateChecksum()
        view.randomState = randomState
        view.combatCues = recentCues(for: playerIndex)
        view.mines = view.mines.filter { $0.ownerPlayerIndex == playerIndex }
        view.lastKnownEnemyPositions = buildGhostPositions(forPlayerIndex: playerIndex)
        return view
    }

    private func commonSnapshot() -> TankArenaSnapshot {
        if let commonSnapshotCache { return commonSnapshotCache }
        #if DEBUG
        commonSnapshotBuildCount += 1
        #endif
        let sortedTanks = tanksByPlayerIndex.values.sorted { $0.playerIndex < $1.playerIndex }
        var reloadProgress: [Int: Double] = [:]
        for (playerIndex, tank) in tanksByPlayerIndex {
            guard let tuning = config.classTuning[tank.tankClass] else { continue }
            let maxReloadTicks = max(1, secondsToTicks(tuning.reloadSeconds))
            if tank.reloadTicksRemaining > 0 {
                reloadProgress[playerIndex] = 1.0 - (Double(tank.reloadTicksRemaining) / Double(maxReloadTicks))
            } else {
                reloadProgress[playerIndex] = 1.0
            }
        }

        let common = TankArenaSnapshot(
            tick: tickValue,
            elapsedSeconds: Double(tickValue) / Double(ticksPerSecond),
            matchTimerSeconds: max(0, Double(config.rules.timeLimitSeconds) - (Double(tickValue) / Double(ticksPerSecond))),
            stateChecksum: 0,
            randomState: 0,
            arenaSize: arenaSize,
            terrain: terrain,
            visibleTileIndicesByPlayer: cachedVisibleTileIndicesByPlayer(),
            players: players,
            tanks: sortedTanks,
            projectiles: projectiles.sorted { $0.id < $1.id },
            impacts: impacts.sorted { $0.id < $1.id },
            pickups: pickups.sorted { $0.id < $1.id },
            mines: mines.sorted { $0.id < $1.id },
            winnerPlayerIndex: winnerPlayerIndex,
            lastKnownEnemyPositions: [],
            damageEvents: damageEventsThisTick,
            smokeClouds: smokeClouds,
            radarPings: radarPings,
            artilleryStrikes: artilleryStrikes,
            pillboxes: pillboxes.sorted { $0.id < $1.id },
            reloadProgressByPlayerIndex: reloadProgress,
            scores: sortedTanks.map {
                TankArenaScore(playerIndex: $0.playerIndex, kills: $0.kills, deaths: $0.deaths,
                               defenses: defensesByPlayer[$0.playerIndex])
            }
        )
        commonSnapshotCache = common
        return common
    }

    // A tank is seen at its hull center. Static objects and warnings
    // are seen by tile. Use the same sorted cells for bots and players.
    private func seesTile(_ point: TankArenaVector2, in visible: [Int]) -> Bool {
        guard let cell = tileCoordinate(for: point) else { return false }
        let index = tileIndex(col: cell.col, row: cell.row)
        var lower = 0
        var upper = visible.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            let candidate = visible[middle]
            if candidate == index { return true }
            if candidate < index { lower = middle + 1 }
            else { upper = middle }
        }
        return false
    }

    /// Only this view is sent to players. The full snapshot remains available for simulation diagnostics.
    func playerSnapshot(forPlayerIndex playerIndex: Int) -> TankArenaSnapshot {
        var view = commonSnapshot()
        view.mines = view.mines.filter { $0.ownerPlayerIndex == playerIndex }
        view.lastKnownEnemyPositions = buildGhostPositions(forPlayerIndex: playerIndex)
        // refreshVisibleTileCache supplies unique, ascending IDs. Search the
        // same array we send instead of hashing and sorting it for each view.
        let visible = view.visibleTileIndicesByPlayer[playerIndex] ?? []
        func sees(_ point: TankArenaVector2) -> Bool { seesTile(point, in: visible) }
        let enemies = Set(tanksByPlayerIndex[playerIndex].map { visibleEnemyIndices(for: $0) } ?? [])
        view.visibleTileIndicesByPlayer = [playerIndex: visible]
        view.terrain = knownTerrain[playerIndex] ?? []
        view.tanks = view.tanks.filter { $0.playerIndex == playerIndex || enemies.contains($0.playerIndex) }
        view.projectiles = view.projectiles.filter { sees($0.position) }
        view.impacts = view.impacts.filter {
            // Legacy unclassified sparks have no private hit information.
            sees($0.position) && (impactAudience[$0.id]?.contains(playerIndex) ?? ($0.type == .bullet && $0.material == nil))
        }
        view.pickups = view.pickups.filter { sees($0.position) }.map { pickup in
            var local = pickup
            if local.collection?.playerIndex != playerIndex { local.collection = nil }
            return local
        }
        view.pillboxes = view.pillboxes.compactMap { gun in
            guard sees(gun.position) else { return nil }
            var visibleGun = gun
            if gun.ownerPlayerIndex != playerIndex { visibleGun.defense = nil }
            return visibleGun
        }
        view.smokeClouds = view.smokeClouds.filter { sees($0.position) }
        view.radarPings = view.radarPings.filter { $0.ownerPlayerIndex == playerIndex }
        view.artilleryStrikes = view.artilleryStrikes.filter { sees($0.targetPosition) || $0.ownerPlayerIndex == playerIndex }
        view.damageEvents = view.damageEvents.filter { $0.targetPlayerIndex == playerIndex }.map {
            var event = $0
            if event.impactType == .mineDetonation || !sees(event.sourcePosition) ||
                (event.sourcePlayerIndex != playerIndex && !enemies.contains(event.sourcePlayerIndex)) {
                event.sourcePosition = event.targetPosition
                event.sourcePlayerIndex = 0
            }
            return event
        }
        view.reloadProgressByPlayerIndex = view.reloadProgressByPlayerIndex.filter { $0.key == playerIndex }
        view.audibleEngines = engineSounds(forPlayerIndex: playerIndex)
        view.actionReceipts = actionInboxes[playerIndex]?.recent(at: tickValue)
        view.combatCues = recentCues(for: playerIndex)
        // Clients do not need the authoritative RNG or checksum to render a restricted view.
        view.randomState = 0
        view.stateChecksum = 0
        return view
    }

    func dynamicSnapshot(forPlayerIndex playerIndex: Int) -> TankArenaDynamicSnapshot {
        let view = playerSnapshot(forPlayerIndex: playerIndex)
        return TankArenaDynamicSnapshot(
            tick: view.tick, elapsedSeconds: view.elapsedSeconds,
            stateChecksum: view.stateChecksum, randomState: view.randomState,
            tanks: view.tanks, projectiles: view.projectiles, impacts: view.impacts,
            pickups: view.pickups, mines: view.mines, winnerPlayerIndex: view.winnerPlayerIndex,
            lastKnownEnemyPositions: view.lastKnownEnemyPositions, damageEvents: view.damageEvents,
            smokeClouds: view.smokeClouds, radarPings: view.radarPings, artilleryStrikes: view.artilleryStrikes,
            pillboxes: view.pillboxes, reloadProgressByPlayerIndex: view.reloadProgressByPlayerIndex,
            visibleTileIndices: view.visibleTileIndicesByPlayer[playerIndex] ?? [],
            terrainChanges: revealedChanges[playerIndex]?.map(\.change) ?? [], scores: view.scores,
            audibleEngines: view.audibleEngines, actionReceipts: view.actionReceipts, combatCues: view.combatCues
        )
    }

    /// Hearing reaches slightly beyond normal sight and does not depend on visibility.
    /// Combine contacts in the same sector so sound cannot disclose their identities.
    private func engineSounds(forPlayerIndex playerIndex: Int) -> [TankArenaEngineSound] {
        guard let listener = tanksByPlayerIndex[playerIndex], listener.health > 0,
              listener.respawnTicksRemaining == 0 else { return [] }
        let radius = 12.0
        var sectors: [Int: TankArenaEngineSound] = [:]
        for tank in commonSnapshot().tanks
            where tank.playerIndex != playerIndex && tank.health > 0 && tank.respawnTicksRemaining == 0 {
            let offset = tank.position - listener.position
            guard offset.length < radius else { continue }
            let bearing = (Int((atan2(offset.y, offset.x) / (.pi / 4)).rounded()) + 8) % 8
            let topSpeed = config.classTuning[tank.tankClass]?.moveSpeedTilesPerSecond ?? 1
            let load = min(1, abs(tank.currentSpeed) / max(0.1, topSpeed)
                + (tank.leftTrackDirection != tank.rightTrackDirection ? 0.15 : 0))
            let intensity = pow(1 - offset.length / radius, 1.25) * (0.55 + 0.45 * load)
            if intensity > (sectors[bearing]?.intensity ?? 0) {
                sectors[bearing] = .init(bearing: bearing, intensity: intensity, load: load)
            }
        }
        return sectors.values.sorted { $0.bearing < $1.bearing }
    }

    func convertPlayerToBot(_ playerIndex: Int) {
        commonSnapshotCache = nil
        players[playerIndex] = .bot
        actionInboxes.removeValue(forKey: playerIndex)
        if var tank = tanksByPlayerIndex[playerIndex] {
            tank.playerKind = .bot
            tanksByPlayerIndex[playerIndex] = tank
        }
        inputQueueByPlayerIndex[playerIndex] = [:]
        botMemories[playerIndex] = TankArenaBotMemory()
    }

    private func applyQueuedInputs(for tick: Int) {
        for playerIndex in 1 ... config.rules.maxPlayers {
            guard players[playerIndex] == .human else { continue }
            var queue = inputQueueByPlayerIndex[playerIndex] ?? [:]

            if let queuedInput = queue[tick] {
                inputsByPlayerIndex[playerIndex] = queuedInput
                queue.removeValue(forKey: tick)
            } else if
                let latestTick = queue.keys.filter({ $0 >= tick - maxInputReplayTicks && $0 < tick }).max(),
                let latestInput = queue[latestTick]
            {
                inputsByPlayerIndex[playerIndex] = latestInput
                queue.removeValue(forKey: latestTick)
            } else {
                inputsByPlayerIndex[playerIndex] = .idle
            }

            pruneInputQueue(&queue, currentTick: tick)
            inputQueueByPlayerIndex[playerIndex] = queue
        }
    }

    private func pruneInputQueue(
        _ queue: inout [Int: TankArenaInputState],
        currentTick: Int
    ) {
        let staleThreshold = currentTick - inputQueueCleanupThreshold
        let staleTicks = queue.keys.filter { $0 < staleThreshold }
        for staleTick in staleTicks {
            queue.removeValue(forKey: staleTick)
        }

        while queue.count > maxInputQueueSize {
            if let oldest = queue.keys.min() {
                queue.removeValue(forKey: oldest)
            } else {
                break
            }
        }
    }

    private func sanitizedInputState(for input: TankArenaInputState) -> TankArenaInputState {
        var sanitized = input
        sanitized.move = sanitizedVector(sanitized.move)
        sanitized.aim = sanitizedVector(sanitized.aim)
        sanitized.throttle = clampedUnit(sanitized.throttle)
        sanitized.hullTurn = clampedUnit(sanitized.hullTurn)
        sanitized.turretTurn = clampedUnit(sanitized.turretTurn)
        return sanitized
    }

    private func sanitizedVector(_ vector: TankArenaVector2) -> TankArenaVector2 {
        guard vector.x.isFinite && vector.y.isFinite else { return .zero }
        let lengthSquared = vector.lengthSquared
        guard lengthSquared.isFinite else { return .zero }
        if lengthSquared <= 1.0 {
            return vector
        }
        return vector.normalized()
    }

    func advanceTick() {
        guard winnerPlayerIndex == nil else { return }

        commonSnapshotCache = nil
        tickValue += 1
        damageEventsThisTick.removeAll(keepingCapacity: true)
        terrainChangesByTileIndexThisTick.removeAll(keepingCapacity: true)
        applyQueuedInputs(for: tickValue)

        updateBotInputs()
        updatePillboxes()
        updateTanks()
        updateMines()
        updateProjectiles()
        updateImpacts()
        updatePickups()
        updateAbilities()
        updateTurretDefenses()
        updateFogMemory()
        resolveWinCondition()
        refreshVisibleTileCache()
    }

    private func cachedVisibleTileIndicesByPlayer() -> [Int: [Int]] {
        if visibleTileIndicesByPlayerCache.isEmpty {
            refreshVisibleTileCache()
        }
        return visibleTileIndicesByPlayerCache
    }

    private func refreshVisibleTileCache() {
        // Lifetimes do not affect visibility until an effect disappears. Preserve
        // exact positions: movement within one tile can change a circle or smoke ray.
        let smoke = smokeClouds.map { VisibilityCircle(position: $0.position, radius: $0.radiusTiles) }
        var changed = false
        for playerIndex in 1 ... config.rules.maxPlayers {
            if let first = revealedChanges[playerIndex]?.first, tickValue - first.tick >= 30 {
                revealedChanges[playerIndex]?.removeAll { tickValue - $0.tick >= 30 }
            }
            if knownTerrain[playerIndex] == nil { knownTerrain[playerIndex] = terrain }
            let tank = tanksByPlayerIndex[playerIndex]
            let inputs = VisibilityInputs(
                position: tank?.isAlive == true ? tank?.position : nil,
                terrainRevision: terrainRevision,
                smoke: smoke,
                radar: radarPings.filter { $0.ownerPlayerIndex == playerIndex }
                    .map { VisibilityCircle(position: $0.position, radius: $0.radiusTiles) })
            if reusesVisibilityResults, visibilityInputsByPlayer[playerIndex] == inputs {
                visibilityReuseCount += 1
                continue
            }
            changed = changed || visibilityInputsByPlayer[playerIndex] != inputs
            visibilityInputsByPlayer[playerIndex] = inputs
            if let tank, tank.isAlive {
                let visible = visibleTileIndices(for: tank)
                visibleTileIndicesByPlayerCache[playerIndex] = visible.sorted()
                if let pending = unseenChanges[playerIndex], !pending.isEmpty {
                    for tile in pending.intersection(visible).sorted() {
                        knownTerrain[playerIndex]?[tile] = terrain[tile]
                        let change = TankArenaTileChange(tileIndex: tile, tileType: terrain[tile])
                        revealedChanges[playerIndex, default: []].append((tickValue, change))
                        unseenChanges[playerIndex]?.remove(tile)
                        pathCache.removeAll(keepingCapacity: true)
                        botMemories[playerIndex]?.currentPath = nil
                        botMemories[playerIndex]?.rejectedPoint = nil
                    }
                }
                visibilityRecomputationCount += 1
            } else {
                visibleTileIndicesByPlayerCache[playerIndex] = []
            }
        }
        if changed { visibilityRevision &+= 1 }
    }

    // MARK: - Initialization

    private func initializePlayersAndTanks(classSelections: [Int: TankClass]? = nil) {
        let defaultClassByPlayer: [Int: TankClass] = [
            1: .light,
            2: .medium,
            3: .heavy,
            4: .medium,
        ]
        let classByPlayer = classSelections ?? defaultClassByPlayer

        for playerIndex in 1 ... config.rules.maxPlayers {
            let playerKind: TankArenaPlayerKind = humanPlayerIndicesSet.contains(playerIndex) ? .human : .bot
            players[playerIndex] = playerKind
            if playerKind == .human { actionInboxes[playerIndex] = TankArenaActionInbox() }
            inputsByPlayerIndex[playerIndex] = .idle
            inputQueueByPlayerIndex[playerIndex] = [:]
            lastKnownEnemyPositions[playerIndex] = [:]

            let tankClass = classByPlayer[playerIndex] ?? .medium
            let spawnPos = spawnPoint(for: playerIndex)
            guard let tuning = config.classTuning[tankClass] ?? config.classTuning[.medium] else {
                continue
            }
            let facing = battlefield.flatMap { map in
                map.facing.indices.contains(playerIndex - 1) ? map.facing[playerIndex - 1] : nil
            }

            let tank = TankArenaTankState(
                id: nextTankID,
                playerIndex: playerIndex,
                playerKind: playerKind,
                playerColor: tankColor(forPlayerIndex: playerIndex),
                tankClass: tankClass,
                position: spawnPos,
                bodyAngle: facing?.hull ?? 0,
                turretAngle: facing?.turret ?? 0,
                health: tuning.maxHealth,
                maxHealth: tuning.maxHealth,
                kills: 0,
                deaths: 0,
                reloadTicksRemaining: 0,
                respawnTicksRemaining: 0,
                invulnerabilityTicksRemaining: secondsToTicks(config.rules.spawnInvulnerabilitySeconds),
                speedBoostTicksRemaining: 0,
                attackBoostTicksRemaining: 0,
                leftTrackDirection: 0,
                rightTrackDirection: 0,
                currentSpeed: 0,
                abilityChargeTicksRemaining: 0,
                abilityCooldownTicksRemaining: 0,
                minesRemaining: minesPerSpawn,
                mineCooldownTicksRemaining: 0
            )
            nextTankID += 1
            tanksByPlayerIndex[playerIndex] = tank

            if playerKind == .bot {
                botMemories[playerIndex] = TankArenaBotMemory()
            }
        }
    }

    private func initializeTerrain() {
        let generated = battlefield ?? (usesCanalArena ? TankArenaCanalMap.generate() : TankArenaMapGenerator.generate(
            width: arenaWidth,
            height: arenaHeight,
            playerCount: config.rules.maxPlayers,
            pickupCount: config.pickups.spawnPointCount,
            pillboxCount: config.pillbox.count,
            randomSeed: &randomState
        ))
        terrain = generated.terrain
        pickupSpawnPoints = generated.pickupSpawnPoints
        pillboxSpawnPoints = generated.pillboxSpawnPoints
        initializeDestructibleWalls()
    }

    private func initializePickups() {
        for (index, spawnPt) in pickupSpawnPoints.enumerated() {
            let type = config.pickups.enabled[index % config.pickups.enabled.count]
            let pickup = TankArenaPickupState(
                id: nextPickupID,
                type: type,
                position: spawnPt,
                isActive: true,
                respawnTicksRemaining: 0
            )
            nextPickupID += 1
            pickups.append(pickup)
        }
    }

    private func initializePillboxes() {
        for spawnPt in pillboxSpawnPoints {
            let pillbox = TankArenaPillboxState(
                id: nextPillboxID,
                position: spawnPt,
                turretAngle: 0,
                health: config.pillbox.maxHealth,
                maxHealth: config.pillbox.maxHealth,
                reloadTicksRemaining: secondsToTicks(config.pillbox.reloadSeconds),
                ownerPlayerIndex: 0,
                respawnTicksRemaining: 0
            )
            nextPillboxID += 1
            pillboxes.append(pillbox)
        }
    }

    // MARK: - Pillbox AI

    private func updatePillboxes() {
        let dt = 1.0 / Double(Self.ticksPerSecond)
        let maxTurnStep = (config.pillbox.turretRotationDegreesPerSecond * (.pi / 180)) * dt
        let rangeSquared = config.pillbox.rangeTiles * config.pillbox.rangeTiles

        for index in pillboxes.indices {
            var pillbox = pillboxes[index]

            // Handle respawn countdown for destroyed pillboxes
            if pillbox.health <= 0 {
                if pillbox.respawnTicksRemaining > 0 {
                    pillbox.respawnTicksRemaining -= 1
                    if pillbox.respawnTicksRemaining <= 0 {
                        pillbox.health = config.pillbox.maxHealth
                        pillbox.reloadTicksRemaining = secondsToTicks(config.pillbox.reloadSeconds)
                    }
                }
                pillboxes[index] = pillbox
                continue
            }

            if pillbox.reloadTicksRemaining > 0 {
                pillbox.reloadTicksRemaining -= 1
            }

            if trainingMode { pillboxes[index] = pillbox; continue }

            // Find nearest visible alive tank (skip owner)
            var nearestTarget: TankArenaTankState?
            var nearestDistSq = Double.infinity

            for playerIndex in 1 ... config.rules.maxPlayers {
                guard playerIndex != pillbox.ownerPlayerIndex else { continue }
                guard let tank = tanksByPlayerIndex[playerIndex], tank.isAlive else { continue }
                guard tank.invulnerabilityTicksRemaining <= 0 else { continue }

                let delta = tank.position - pillbox.position
                let distSq = delta.lengthSquared
                guard distSq <= rangeSquared, distSq < nearestDistSq else { continue }
                guard hasLineOfSight(from: pillbox.position, to: tank.position, allowTargetWall: false),
                      !obscuredBySmoke(from: pillbox.position, to: tank.position) else { continue }

                nearestDistSq = distSq
                nearestTarget = tank
            }

            if let target = nearestTarget {
                // Rotate turret toward target
                let delta = target.position - pillbox.position
                let desiredAngle = atan2(delta.y, delta.x) - (.pi * 0.5)
                var angleDiff = desiredAngle - pillbox.turretAngle
                while angleDiff > .pi { angleDiff -= .pi * 2 }
                while angleDiff < -.pi { angleDiff += .pi * 2 }

                if abs(angleDiff) <= maxTurnStep {
                    pillbox.turretAngle = normalizedAngle(desiredAngle)
                } else {
                    let turnDir = angleDiff > 0 ? 1.0 : -1.0
                    pillbox.turretAngle = normalizedAngle(pillbox.turretAngle + turnDir * maxTurnStep)
                }

                // Fire if aimed close enough and reload ready
                let aimThreshold = 0.12 // ~7 degrees
                if abs(angleDiff) < aimThreshold, pillbox.reloadTicksRemaining <= 0 {
                    spawnPillboxProjectile(from: pillbox)
                    pillbox.reloadTicksRemaining = secondsToTicks(config.pillbox.reloadSeconds)
                }
            }

            pillboxes[index] = pillbox
        }
    }

    private func spawnPillboxProjectile(from pillbox: TankArenaPillboxState) {
        let direction = directionFromAngle(pillbox.turretAngle)
        let start = pillbox.position + direction * 0.8
        let velocity = direction * (config.pillbox.projectileSpeedTilesPerSecond / Double(Self.ticksPerSecond))

        let projectile = TankArenaProjectileState(
            id: nextProjectileID,
            ownerPlayerIndex: pillbox.ownerPlayerIndex,
            position: start,
            velocity: velocity,
            damage: config.pillbox.damagePerShot,
            impactType: .bullet,
            lifeTicksRemaining: shellLifetime(for: velocity),
            bouncesRemaining: 0
        )
        nextProjectileID += 1
        projectiles.append(projectile)
    }

    // MARK: - Bot AI

    private func updateBotInputs() {
        let botIndices = (1 ... config.rules.maxPlayers).filter { players[$0] == .bot }
        guard !botIndices.isEmpty else { return }

        // Time-slice: Only update 1 bot's full logic per tick
        currentBotUpdateIndex = (currentBotUpdateIndex + 1) % botIndices.count
        let activeBotIndex = botIndices[currentBotUpdateIndex]

        for playerIndex in botIndices {
            guard let botTank = tanksByPlayerIndex[playerIndex], botTank.isAlive else {
                inputsByPlayerIndex[playerIndex] = .idle
                continue
            }

            var memory = botMemories[playerIndex] ?? TankArenaBotMemory()

            // If it's this bot's turn to update fully, or if it doesn't have an input yet
            if playerIndex == activeBotIndex || inputsByPlayerIndex[playerIndex] == nil {
                let tiles = visibleTileIndicesByPlayerCache[playerIndex] ?? []
                func sees(_ point: TankArenaVector2) -> Bool { seesTile(point, in: tiles) }
                let repairVisible = memory.repair.map { sees($0.position) }
                let input = TankArenaBotAI.computeBotInput(
                    botTank: botTank,
                    memory: &memory,
                    allTanks: tanksByPlayerIndex,
                    pickups: pickups.filter { sees($0.position) },
                    observedObjectives: pillboxes.filter { sees($0.position) },
                    warnings: artilleryStrikes.filter { $0.ownerPlayerIndex != playerIndex && sees($0.targetPosition) },
                    repairTileVisible: repairVisible,
                    middlePatrol: middlePatrol,
                    terrain: knownTerrain[playerIndex] ?? terrain,
                    arenaWidth: arenaWidth,
                    arenaHeight: arenaHeight,
                    tick: tickValue,
                    visionRange: .infinity, // canObserve enforces ordinary sight and owner-only radar
                    config: config,
                    hasLineOfSight: { [self] from, to in
                        self.canObserve(from: from, to: to, playerIndex: playerIndex)
                    },
                    findPath: { [self] from, to in
                        self.cachedFindPath(from: from, to: to, tankClass: botTank.tankClass, observer: playerIndex)
                    },
                    rng: &randomState
                )
                if input.move == .zero && memory.escape == nil { memory.drivingAnchor = nil }
                botMemories[playerIndex] = memory
                inputsByPlayerIndex[playerIndex] = input
            } else {
                // Otherwise, just let it continue its previous action (maintain previous input)
                // We still update awareness (memory) every tick even if we don't re-compute the state machine
                let visibleEnemies = TankArenaBotAI.findVisibleEnemies(
                    botTank: botTank,
                    allTanks: tanksByPlayerIndex,
                    visionRange: .infinity, // canObserve enforces ordinary sight and owner-only radar
                    hasLineOfSight: { [self] from, to in
                        self.canObserve(from: from, to: to, playerIndex: playerIndex)
                    }
                )
                for enemy in visibleEnemies {
                    memory.lastKnownEnemyPositions[enemy.playerIndex] = enemy.position
                    memory.lastKnownEnemyTicks[enemy.playerIndex] = tickValue
                }
                botMemories[playerIndex] = memory
            }
        }
        
        // Clear old cache every few seconds to prevent memory bloat
        if tickValue % (ticksPerSecond * 5) == 0 {
            pathCache.removeAll(keepingCapacity: true)
        }
    }

    func cachedFindPath(from: TankArenaVector2, to: TankArenaVector2, tankClass: TankClass,
                        observer: Int? = nil) -> TankArenaPath? {
        let radius = max(tankCollisionRadiusTiles, TankArenaCollision.hullRadius(for: tankClass))
        let key = PathCacheKey(fromX: from.x, fromY: from.y, toX: to.x, toY: to.y,
                               hullRadius: radius, terrainRevision: terrainRevision, observer: observer)
        if let cached = pathCache[key], (tickValue - cached.computedAtTick) < 30 {
            return cached
        }
        if let path = TankArenaPathfinder.findPath(
            from: from, to: to,
            terrain: observer.flatMap { knownTerrain[$0] } ?? terrain, width: arenaWidth, height: arenaHeight,
            currentTick: tickValue, hullRadius: radius, expansionBudget: 3072
        ) {
            pathCache[key] = path
            return path
        }
        return nil
    }

    // MARK: - Tank Update (Physics + Acceleration + Terrain)

    private func updateTanks() {
        for playerIndex in 1 ... config.rules.maxPlayers {
            guard var tank = tanksByPlayerIndex[playerIndex] else { continue }
            let inbox = actionInboxes[playerIndex]
            let taps = inbox?.take(tank: tank, tick: tickValue)
            if let shot = tank.discharge, tickValue - shot.tick >= 4 { tank.discharge = nil }
            tank.leftTrackDirection = 0
            tank.rightTrackDirection = 0

            if tank.reloadTicksRemaining > 0 {
                tank.reloadTicksRemaining -= 1
            }
            if tank.invulnerabilityTicksRemaining > 0 {
                tank.invulnerabilityTicksRemaining -= 1
            }
            if tank.speedBoostTicksRemaining > 0 {
                tank.speedBoostTicksRemaining -= 1
            }
            if tank.attackBoostTicksRemaining > 0 {
                tank.attackBoostTicksRemaining -= 1
            }
            if tank.abilityCooldownTicksRemaining > 0 {
                tank.abilityCooldownTicksRemaining -= 1
            }
            if tank.abilityChargeTicksRemaining > 0 {
                tank.abilityChargeTicksRemaining -= 1
            }
            if tank.mineCooldownTicksRemaining > 0 {
                tank.mineCooldownTicksRemaining -= 1
            }

            if tank.respawnTicksRemaining > 0 {
                tank.respawnTicksRemaining -= 1
                if tank.respawnTicksRemaining == 0 {
                    if !respawnTank(&tank) { tank.respawnTicksRemaining = 1 }
                    // Reset bot memory so it patrols fresh from spawn
                    if players[playerIndex] == .bot {
                        botMemories[playerIndex] = TankArenaBotMemory()
                    }
                }
                tanksByPlayerIndex[playerIndex] = tank
                continue
            }

            guard tank.isAlive, let tuning = config.classTuning[tank.tankClass] else {
                tanksByPlayerIndex[playerIndex] = tank
                continue
            }

            var input = inputsByPlayerIndex[playerIndex] ?? .idle
            let dt = 1.0 / Double(ticksPerSecond)

            let terrainTile = tileTypeAtPosition(tank.position)
            let terrainMult = terrainTile.speedMultiplier
            let boostMult = tank.speedBoostTicksRemaining > 0 ? 1.22 : 1.0
            let isHuman = players[playerIndex] == .human

            if !isHuman {
                // Bots request a destination heading, then drive the same weighted hull as a human.
                if input.move.lengthSquared > 0.001 {
                    let gear = input.throttle < 0 ? -1.0 : 1.0
                    let headingError = normalizedAngle(angleFromDirection(input.move * gear) - tank.bodyAngle)
                    let turnStep = tuning.turnRateDegreesPerSecond * (.pi / 180) * dt
                    input.hullTurn = min(1, max(-1, headingError / turnStep))
                    let speedLimit = input.throttle == 0 ? 1 : abs(input.throttle)
                    input.throttle = abs(headingError) < 1.1 ? gear * min(speedLimit, max(0.2, cos(headingError))) : 0
                } else {
                    input.hullTurn = 0
                    input.throttle = 0
                }
            }

            do {
                let hullTurn = clampedUnit(input.hullTurn)
                let turretTurn = clampedUnit(input.turretTurn)
                let throttle = clampedUnit(input.throttle)

                let leftTrackPower = throttle - hullTurn
                let rightTrackPower = throttle + hullTurn
                var leftTrackDirection = signWithDeadzone(leftTrackPower)
                var rightTrackDirection = signWithDeadzone(rightTrackPower)
                if abs(hullTurn) > 0.001 {
                    if leftTrackDirection == 0 {
                        leftTrackDirection = hullTurn > 0 ? -1 : 1
                    }
                    if rightTrackDirection == 0 {
                        rightTrackDirection = hullTurn > 0 ? 1 : -1
                    }
                }
                tank.leftTrackDirection = leftTrackDirection
                tank.rightTrackDirection = rightTrackDirection

                let speedRatio = abs(tank.currentSpeed) / max(0.001, tuning.moveSpeedTilesPerSecond)
                let turnRateMultiplier = 1.0 - (speedRatio * hullTurnSpeedLossFactor)
                let hullTurnStep = (tuning.turnRateDegreesPerSecond * (.pi / 180) * turnRateMultiplier) * dt

                let hullTurnAmount = hullTurn * hullTurnStep
                tank.bodyAngle = normalizedAngle(tank.bodyAngle + hullTurnAmount)
                
                let maxSpeed = tuning.moveSpeedTilesPerSecond * terrainMult * boostMult
                let targetSpeed = throttle * maxSpeed * (throttle < 0 ? 0.62 : 1)
                let braking = abs(targetSpeed) < abs(tank.currentSpeed) || targetSpeed * tank.currentSpeed < 0
                let rate = braking ? tuning.decelerationTilesPerSecondSquared : tuning.accelerationTilesPerSecondSquared
                let difference = targetSpeed - tank.currentSpeed
                tank.currentSpeed += min(rate * dt, max(-rate * dt, difference))

                let forward = directionFromAngle(tank.bodyAngle)
                let nextPosition = tank.position + forward * (tank.currentSpeed * dt)
                let clamped = clamp(position: nextPosition, margin: arenaBoundaryMargin)
                tank.position = resolvedTankPosition(for: tank, desired: clamped)

                // Turret is mounted on the hull: hull rotation carries the turret with it,
                // then turret input rotates independently relative to the hull
                let turretTurnStep = tuning.turretTraverseDegreesPerSecond * (.pi / 180) * dt
                if input.aim.lengthSquared > 0.001 {
                    let targetAngle = angleFromDirection(input.aim)
                    let delta = normalizedAngle(targetAngle - tank.turretAngle)
                    let maxStep = turretTurnStep
                    tank.turretAngle = normalizedAngle(tank.turretAngle + min(maxStep, max(-maxStep, delta)))
                } else {
                    tank.turretAngle = normalizedAngle(tank.turretAngle + hullTurnAmount + (turretTurn * turretTurnStep))
                }
            }

            let aimError = input.aim.lengthSquared > 0.001 ? abs(normalizedAngle(angleFromDirection(input.aim) - tank.turretAngle)) : 0
            let turretOnTarget = isHuman || aimError < 0.15
            if input.firing || taps?.fire != nil, turretOnTarget, tank.reloadTicksRemaining <= 0 {
                spawnProjectile(from: tank, tuning: tuning)
                tank.discharge = .init(tick: tickValue, angle: tank.turretAngle, aimError: aimError)
                tank.reloadTicksRemaining = max(1, secondsToTicks(tuning.reloadSeconds))
                if let fire = taps?.fire { inbox?.finish(fire, .accepted, tick: tickValue) }
            }

            if input.abilityActivated || taps?.ability != nil, tank.abilityCooldownTicksRemaining <= 0 {
                // The heavy's preview key alone must never authorize a strike.
                // Bots submit the same bounded ground position as human players.
                if taps?.ability == nil || tuning.abilityType != .artilleryStrike || taps?.ability?.target != nil {
                    activateAbility(for: &tank, tuning: tuning, groundTarget: taps?.ability?.target ?? input.abilityTarget)
                }
                if let ability = taps?.ability {
                    inbox?.finish(ability, tank.abilityCooldownTicksRemaining > 0 ? .accepted : .blocked, tick: tickValue)
                }
            }

            if input.dropMine || taps?.mine != nil, tank.minesRemaining > 0, tank.mineCooldownTicksRemaining <= 0 {
                let placed = dropMine(for: tank.playerIndex, position: tank.position, bodyAngle: tank.bodyAngle)
                if placed {
                    tank.minesRemaining -= 1
                    tank.mineCooldownTicksRemaining = mineDropCooldownTicks
                }
                if let mine = taps?.mine { inbox?.finish(mine, placed ? .accepted : .blocked, tick: tickValue) }
            }

            tanksByPlayerIndex[playerIndex] = tank
        }
    }

    // MARK: - Abilities

    private func activateAbility(for tank: inout TankArenaTankState, tuning: TankClassTuning, groundTarget: TankArenaVector2?) {
        var artilleryTarget: TankArenaVector2?
        if tuning.abilityType == .artilleryStrike {
            let target = groundTarget ?? tank.position + directionFromAngle(tank.turretAngle) * artilleryTargetDistance
            guard target.x.isFinite, target.y.isFinite,
                  target.x >= 0, target.y >= 0, target.x < arenaSize.x, target.y < arenaSize.y,
                  (target - tank.position).lengthSquared <= artilleryTargetDistance * artilleryTargetDistance + 0.000001 else { return }
            artilleryTarget = target
        }
        tank.abilityCooldownTicksRemaining = secondsToTicks(tuning.abilityCooldownSeconds)

        switch tuning.abilityType {
        case .smokeScreen:
            let cloud = TankArenaSmokeCloudState(
                id: nextEffectID,
                ownerPlayerIndex: tank.playerIndex,
                position: tank.position,
                radiusTiles: 3.0,
                lifeTicksRemaining: secondsToTicks(tuning.abilityDurationSeconds)
            )
            nextEffectID += 1
            smokeClouds.append(cloud)

        case .radarPing:
            let ping = TankArenaRadarPingState(
                id: nextEffectID,
                ownerPlayerIndex: tank.playerIndex,
                position: tank.position,
                radiusTiles: 15.0,
                lifeTicksRemaining: secondsToTicks(tuning.abilityDurationSeconds)
            )
            nextEffectID += 1
            radarPings.append(ping)

        case .artilleryStrike:
            guard let targetPos = artilleryTarget else { return }
            let strike = TankArenaArtilleryStrikeState(
                id: nextEffectID,
                ownerPlayerIndex: tank.playerIndex,
                targetPosition: targetPos,
                radiusTiles: artilleryRadiusTiles,
                delayTicksRemaining: secondsToTicks(artilleryDelaySeconds),
                damage: Int(round(Double(tuning.damagePerShot) * artilleryDamageMultiplier))
            )
            nextEffectID += 1
            artilleryStrikes.append(strike)
        }
    }

    private func updateAbilities() {
        smokeClouds = smokeClouds.compactMap { cloud in
            var c = cloud
            c.lifeTicksRemaining -= 1
            return c.lifeTicksRemaining > 0 ? c : nil
        }

        radarPings = radarPings.compactMap { ping in
            var p = ping
            p.lifeTicksRemaining -= 1
            return p.lifeTicksRemaining > 0 ? p : nil
        }

        artilleryStrikes = artilleryStrikes.compactMap { strike in
            var s = strike
            s.delayTicksRemaining -= 1
            if s.delayTicksRemaining <= 0 {
                applyArtilleryDamage(strike: s)
                return nil
            }
            return s
        }
    }

    private func applyArtilleryDamage(strike: TankArenaArtilleryStrikeState) {
        let radiusSquared = strike.radiusTiles * strike.radiusTiles
        for playerIndex in 1 ... config.rules.maxPlayers {
            guard playerIndex != strike.ownerPlayerIndex else { continue }
            guard var tank = tanksByPlayerIndex[playerIndex], tank.isAlive else { continue }
            guard tank.invulnerabilityTicksRemaining <= 0 else { continue }

            let delta = tank.position - strike.targetPosition
            guard delta.lengthSquared <= radiusSquared else { continue }

            let distanceFactor = 1.0 - (delta.length / strike.radiusTiles)
            let damage = max(1, Int(round(Double(strike.damage) * distanceFactor)))
            applyProjectileDamage(
                ownerPlayerIndex: strike.ownerPlayerIndex,
                targetPlayerIndex: playerIndex,
                targetTank: &tank,
                damage: damage,
                sourcePosition: strike.targetPosition,
                hitZone: .side,
                impactType: .artillery
            )
            tanksByPlayerIndex[playerIndex] = tank
        }
        applyExplosionDamageToWalls(
            center: strike.targetPosition,
            radiusTiles: strike.radiusTiles,
            baseDamage: max(1, Int(round(Double(strike.damage) * artilleryWallDamageScale)))
        )
        spawnImpact(at: strike.targetPosition, type: .artillery)
    }

    // MARK: - Mines

    private func dropMine(for ownerPlayerIndex: Int, position: TankArenaVector2, bodyAngle: Double) -> Bool {
        let backward = directionFromAngle(bodyAngle) * -1.0
        let rearPlacement = clamp(position: position + backward * minePlacementBackwardOffset, margin: 1.0)
        let fallbackPlacement = clamp(position: position, margin: 1.0)
        let placement = isWall(atWorldPosition: rearPlacement) ? fallbackPlacement : rearPlacement
        guard !isWall(atWorldPosition: placement) else { return false }

        let minSpacing = minePlacementSpacing
        let minSpacingSquared = minSpacing * minSpacing
        if mines.contains(where: { ($0.position - placement).lengthSquared <= minSpacingSquared }) {
            return false
        }

        let mine = TankArenaMineState(
            id: nextMineID,
            ownerPlayerIndex: ownerPlayerIndex,
            position: placement,
            armTicksRemaining: mineArmTicks,
            lifeTicksRemaining: mineLifetimeTicks
        )
        nextMineID += 1
        mines.append(mine)
        return true
    }

    private func updateMines() {
        guard !mines.isEmpty else { return }

        var remaining: [TankArenaMineState] = []
        remaining.reserveCapacity(mines.count)

        var deadOwners = Set<Int>()
        for mine in mines {
            guard !deadOwners.contains(mine.ownerPlayerIndex) else { continue }
            var updatedMine = mine
            updatedMine.lifeTicksRemaining -= 1
            guard updatedMine.lifeTicksRemaining > 0 else { continue }
            if updatedMine.armTicksRemaining > 0 {
                updatedMine.armTicksRemaining -= 1
            }

            if updatedMine.armTicksRemaining > 0 {
                remaining.append(updatedMine)
                continue
            }

            var didDetonate = false
            let triggerRadiusSquared = mineTriggerRadiusTiles * mineTriggerRadiusTiles
            for playerIndex in 1 ... config.rules.maxPlayers {
                guard var targetTank = tanksByPlayerIndex[playerIndex], targetTank.isAlive else { continue }
                guard targetTank.invulnerabilityTicksRemaining <= 0 else { continue }
                let delta = targetTank.position - updatedMine.position
                guard delta.lengthSquared <= triggerRadiusSquared else { continue }

                applyProjectileDamage(
                    ownerPlayerIndex: updatedMine.ownerPlayerIndex,
                    targetPlayerIndex: playerIndex,
                    targetTank: &targetTank,
                    damage: mineExplosionDamage,
                    sourcePosition: updatedMine.position,
                    hitZone: .side,
                    impactType: .mineDetonation
                )
                if targetTank.health <= 0 { deadOwners.insert(playerIndex) }
                tanksByPlayerIndex[playerIndex] = targetTank
                applyExplosionDamageToWalls(
                    center: updatedMine.position,
                    radiusTiles: mineWallExplosionRadiusTiles,
                    baseDamage: mineWallExplosionDamage
                )
                // Render the blast at the struck hull. The placement stays private.
                spawnImpact(at: targetTank.position, type: .mineDetonation, struck: targetTank)
                didDetonate = true
                break
            }

            if !didDetonate {
                remaining.append(updatedMine)
            }
        }

        mines = remaining.filter { !deadOwners.contains($0.ownerPlayerIndex) }
    }

    // MARK: - Projectile

    private func shellLifetime(for velocity: TankArenaVector2) -> Int {
        max(1, Int(ceil(maximumShellRangeTiles / max(0.001, velocity.length))) + 2)
    }

    private func spawnProjectile(from tank: TankArenaTankState, tuning: TankClassTuning) {
        let direction = directionFromAngle(tank.turretAngle)
        let velocity = direction * (tuning.projectileSpeedTilesPerSecond / Double(ticksPerSecond))
        let boostedDamage = tank.attackBoostTicksRemaining > 0
            ? Int(round(Double(tuning.damagePerShot) * config.pickupEffects.attackBoostMultiplier))
            : tuning.damagePerShot
        // Sweep through the muzzle offset as well. Resolving all damage after tank
        // updates prevents a point-blank kill from being overwritten by movement state.
        let projectile = TankArenaProjectileState(
            id: nextProjectileID, ownerPlayerIndex: tank.playerIndex,
            position: tank.position, velocity: velocity, damage: boostedDamage,
            impactType: tank.tankClass == .heavy ? .cannon : .bullet,
            lifeTicksRemaining: shellLifetime(for: velocity), bouncesRemaining: 0,
            distanceTravelled: 0, muzzleTravelRemaining: projectileSpawnOffset)
        nextProjectileID += 1
        projectiles.append(projectile)
    }

    private enum ShellContact {
        case terrain
        case tank(Int)
        case pillbox(Int)
    }

    private func firstShellContact(from start: TankArenaVector2, to end: TankArenaVector2,
                                   owner: Int) -> (kind: ShellContact, position: TankArenaVector2)? {
        let travel = end - start
        var nearest: (kind: ShellContact, position: TankArenaVector2)?
        var distance = Double.infinity
        if let point = TankArenaCollision.firstShellObstacle(from: start, to: end,
            width: arenaWidth, height: arenaHeight, terrain: terrain) {
            nearest = (.terrain, point); distance = (point - start).length
        }
        func consider(_ kind: ShellContact, center: TankArenaVector2, radius: Double) {
            guard let t = TankArenaCollision.circleEntry(from: start, to: end, center: center, radius: radius),
                  travel.length * t < distance - 0.000001 else { return }
            distance = travel.length * t
            nearest = (kind, start + travel * t)
        }
        // All authoritative bodies participate, regardless of the shooter's visibility.
        for playerIndex in 1...config.rules.maxPlayers where playerIndex != owner {
            guard let tank = tanksByPlayerIndex[playerIndex], tank.isAlive else { continue }
            consider(.tank(playerIndex), center: tank.position, radius: tankHitRadius)
        }
        for index in pillboxes.indices where pillboxes[index].health > 0 {
            consider(.pillbox(index), center: pillboxes[index].position, radius: 0.68)
        }
        return nearest
    }

    private func updateProjectiles() {
        var updated: [TankArenaProjectileState] = []
        updated.reserveCapacity(projectiles.count)
        for var projectile in projectiles {
            let start = projectile.position
            let travelled = projectile.distanceTravelled ?? 0
            let remaining = maximumShellRangeTiles - travelled
            guard remaining > 0.000001, projectile.lifeTicksRemaining > 0,
                  projectile.velocity.length > 0.000001 else { continue }
            let step = min(remaining, projectile.velocity.length + (projectile.muzzleTravelRemaining ?? 0))
            let end = start + projectile.velocity.normalized() * step
            projectile.muzzleTravelRemaining = nil
            projectile.lifeTicksRemaining -= 1

            if let hit = firstShellContact(from: start, to: end, owner: projectile.ownerPlayerIndex) {
                projectile.position = hit.position
                projectile.distanceTravelled = travelled + (hit.position - start).length
                let material: TankArenaImpactMaterial
                let owner = projectile.ownerPlayerIndex
                var struck: TankArenaTankState?
                let observable = canSeeImpact(at: hit.position, player: owner)
                switch hit.kind {
                case .terrain:
                    material = .masonry
                    if observable { cue(.blocked, for: owner) }
                    applyProjectileDamageToWalls(at: hit.position, projectileDamage: projectile.damage)
                case .tank(let playerIndex):
                    guard var target = tanksByPlayerIndex[playerIndex] else { continue }
                    struck = target
                    let confirmed = observable && canSeeTank(target, player: owner)
                    if target.invulnerabilityTicksRemaining > 0 {
                        material = .shield
                        cue(.shield, for: playerIndex)
                        if confirmed { cue(.protected, for: owner) }
                    } else {
                        material = .armor
                        let baseDamage = TankArenaCombat.damageWithFalloff(
                            baseDamage: projectile.damage, distance: projectile.distanceTravelled ?? 0,
                            maxRange: maximumShellRangeTiles, physics: config.physics)
                        let armor = TankArenaCombat.armorHit(contact: hit.position, center: target.position,
                                                            bodyAngle: target.bodyAngle, physics: config.physics)
                        cue(.hit, for: playerIndex, zone: armor.zone, bearing: armor.bearing)
                        if confirmed { cue(.strike, for: owner, zone: armor.zone) }
                        applyProjectileDamage(ownerPlayerIndex: projectile.ownerPlayerIndex,
                            targetPlayerIndex: playerIndex, targetTank: &target,
                            damage: max(1, Int(round(Double(baseDamage) * armor.multiplier))),
                            sourcePosition: tanksByPlayerIndex[projectile.ownerPlayerIndex]?.position ?? start,
                            hitZone: armor.zone, impactType: projectile.impactType)
                        tanksByPlayerIndex[playerIndex] = target
                    }
                case .pillbox(let index):
                    material = .masonry
                    if observable {
                        cue(pillboxes[index].ownerPlayerIndex == owner ? .blocked : .structure, for: owner)
                    }
                    applyPillboxDamage(projectile: projectile, index: index)
                }
                spawnImpact(at: hit.position, type: projectile.impactType, material: material, struck: struck)
                continue
            }
            projectile.position = end
            projectile.distanceTravelled = travelled + step
            if step < remaining, isInsideArena(end, margin: projectileBoundaryMargin) {
                updated.append(projectile)
            }
        }
        projectiles = updated
    }

    private func applyPillboxDamage(projectile: TankArenaProjectileState, index: Int) {
        // Friendly/protected structures still stop shells, but do not take friendly fire.
        guard projectile.ownerPlayerIndex > 0,
              pillboxes[index].ownerPlayerIndex != projectile.ownerPlayerIndex else { return }
        let damage = TankArenaCombat.damageWithFalloff(baseDamage: projectile.damage,
            distance: projectile.distanceTravelled ?? 0, maxRange: maximumShellRangeTiles, physics: config.physics)
        pillboxes[index].health = max(0, pillboxes[index].health - damage)
        if pillboxes[index].health <= 0 {
            pillboxes[index].ownerPlayerIndex = projectile.ownerPlayerIndex
            pillboxes[index].respawnTicksRemaining = secondsToTicks(config.pillbox.respawnDelaySeconds)
            pillboxes[index].defense = nil
        }
    }

    /// A defense is a separate commendation, never a kill or a tie breaker.
    /// Evaluate after combat so a destroyed tank or recaptured gun cannot
    /// earn a last-tick award. A concealed enemy cannot trip the HUD.
    private func updateTurretDefenses() {
        guard !trainingMode, let seconds = config.rules.turretDefenseSeconds,
              (1...3600).contains(seconds) else { return }
        let rangeSquared = TankArenaTurretDefense.radius * TankArenaTurretDefense.radius
        for index in pillboxes.indices {
            let gun = pillboxes[index]
            guard gun.health > 0, gun.respawnTicksRemaining == 0, gun.defense?.status != .secured,
                  let owner = tanksByPlayerIndex[gun.ownerPlayerIndex] else { continue }
            var defense = gun.defense ?? TankArenaTurretDefense(requiredTicks: seconds * ticksPerSecond)
            if !owner.isAlive || (owner.position - gun.position).lengthSquared > rangeSquared {
                defense.status = .away
            } else if tanksByPlayerIndex.values.contains(where: {
                $0.playerIndex != owner.playerIndex && $0.isAlive &&
                ($0.position - gun.position).lengthSquared <= rangeSquared &&
                canObserve(from: owner.position, to: $0.position, playerIndex: owner.playerIndex)
            }) {
                defense.status = .contested
            } else {
                defense.ticks += 1
                defense.status = .holding
                if defense.ticks >= defense.requiredTicks {
                    defense.status = .secured
                    defensesByPlayer[owner.playerIndex, default: 0] += 1
                }
            }
            pillboxes[index].defense = defense
        }
    }

    private func cue(_ kind: TankArenaCombatCue.Kind, for player: Int,
                     zone: TankArenaHitZone? = nil, bearing: Double? = nil) {
        guard let tank = tanksByPlayerIndex[player], tank.isAlive else { return }
        cueSequences[player, default: 0] += 1
        let event = TankArenaCombatCue(id: cueSequences[player]!, tick: tickValue, life: tank.cueLife,
                                      kind: kind, zone: zone, bearing: bearing)
        if (combatCues[player]?.count ?? 0) >= TankArenaCombatCue.capacity {
            combatCues[player]?.removeFirst()
        }
        combatCues[player, default: []].append(event)
    }

    private func recentCues(for player: Int) -> [TankArenaCombatCue]? {
        guard let events = combatCues[player], let last = events.last, let tank = tanksByPlayerIndex[player],
              tickValue - last.tick < TankArenaCombatCue.duration, last.life == tank.cueLife else { return nil }
        return events.filter { tickValue - $0.tick < TankArenaCombatCue.duration && $0.life == last.life }
    }

    private func canSeeTank(_ target: TankArenaTankState, player: Int) -> Bool {
        guard let observer = tanksByPlayerIndex[player], observer.isAlive else { return false }
        return player == target.playerIndex || canObserve(from: observer.position, to: target.position, playerIndex: player)
    }

    private func canSeeImpact(at position: TankArenaVector2, player: Int) -> Bool {
        guard let observer = tanksByPlayerIndex[player], observer.isAlive else { return false }
        let tile = TankArenaVector2(x: floor(position.x) + 0.5, y: floor(position.y) + 0.5)
        if radarPings.contains(where: { $0.ownerPlayerIndex == player && (tile - $0.position).length <= $0.radiusTiles }) {
            return true
        }
        let distance = (tile - observer.position).lengthSquared
        return distance <= visionRangeTiles * visionRangeTiles &&
            (distance < 2.25 || !obscuredBySmoke(from: observer.position, to: tile)) &&
            hasLineOfSight(from: observer.position, to: tile, allowTargetWall: true)
    }

    private func spawnImpact(at position: TankArenaVector2, type: TankArenaImpactType,
                             material: TankArenaImpactMaterial? = nil, struck: TankArenaTankState? = nil) {
        let impact = TankArenaImpactState(
            id: nextImpactID,
            type: type,
            position: position,
            lifeTicksRemaining: secondsToTicks(0.36),
            material: material
        )
        nextImpactID += 1
        // Seeing a tile later must never replay an earlier, concealed hit.
        impactAudience[impact.id] = Set(players.keys.filter { player in
            canSeeImpact(at: position, player: player) && (struck.map { canSeeTank($0, player: player) } ?? true)
        })
        impacts.append(impact)
    }

    private func updateImpacts() {
        var updated: [TankArenaImpactState] = []
        updated.reserveCapacity(impacts.count)

        for var impact in impacts {
            impact.lifeTicksRemaining -= 1
            guard impact.lifeTicksRemaining > 0 else {
                impactAudience[impact.id] = nil
                continue
            }
            updated.append(impact)
        }

        impacts = updated
    }

    private func applyProjectileDamage(
        ownerPlayerIndex: Int,
        targetPlayerIndex: Int,
        targetTank: inout TankArenaTankState,
        damage: Int,
        sourcePosition: TankArenaVector2,
        hitZone: TankArenaHitZone,
        impactType: TankArenaImpactType
    ) {
        if impactType == .artillery || impactType == .mineDetonation || impactType == .nuke {
            cue(.blast, for: targetPlayerIndex)
        }
        targetTank.health = max(0, targetTank.health - damage)

        damageEventsThisTick.append(TankArenaDamageEvent(
            targetPlayerIndex: targetPlayerIndex,
            sourcePlayerIndex: ownerPlayerIndex,
            sourcePosition: sourcePosition,
            targetPosition: targetTank.position,
            damage: damage,
            hitZone: hitZone,
            impactType: impactType,
            tick: tickValue
        ))

        guard targetTank.health <= 0 else { return }

        targetTank.deaths += 1
        targetTank.respawnTicksRemaining = secondsToTicks(config.rules.respawnDelaySeconds)
        targetTank.speedBoostTicksRemaining = 0
        targetTank.attackBoostTicksRemaining = 0
        targetTank.invulnerabilityTicksRemaining = 0
        targetTank.currentSpeed = 0
        targetTank.mineCooldownTicksRemaining = 0
        mines.removeAll { $0.ownerPlayerIndex == targetPlayerIndex }

        if ownerPlayerIndex != targetPlayerIndex, var ownerTank = tanksByPlayerIndex[ownerPlayerIndex] {
            ownerTank.kills += 1
            if killRewardEnabled {
                if killRewardHealFraction > 0 {
                    let healAmount = max(1, Int(round(Double(ownerTank.maxHealth) * killRewardHealFraction)))
                    ownerTank.health = min(ownerTank.maxHealth, ownerTank.health + healAmount)
                }
                if killRewardMineBonus > 0 {
                    let rewardedMines = ownerTank.minesRemaining + killRewardMineBonus
                    if killRewardMineCarryCap > 0 {
                        ownerTank.minesRemaining = min(killRewardMineCarryCap, rewardedMines)
                    } else {
                        ownerTank.minesRemaining = rewardedMines
                    }
                }
            }
            tanksByPlayerIndex[ownerPlayerIndex] = ownerTank
        }
    }

    // MARK: - Pickups

    private func updatePickups() {
        for index in pickups.indices {
            var pickup = pickups[index]

            if !pickup.isActive {
                if pickup.respawnTicksRemaining > 0 {
                    pickup.respawnTicksRemaining -= 1
                }
                if pickup.respawnTicksRemaining <= 0 {
                    pickup.isActive = true
                    pickup.respawnTicksRemaining = 0
                }
                pickups[index] = pickup
                continue
            }

            var consumedByPlayerIndex: Int?
            for playerIndex in 1 ... config.rules.maxPlayers {
                guard var tank = tanksByPlayerIndex[playerIndex], tank.isAlive else { continue }
                let delta = tank.position - pickup.position
                let consumeRadius = pickupConsumeRadius
                if delta.lengthSquared <= (consumeRadius * consumeRadius) {
                    let before = tank
                    applyPickup(pickup.type, to: &tank, collectorPlayerIndex: playerIndex)
                    let duration: Int
                    switch pickup.type {
                    case .shield: duration = tank.invulnerabilityTicksRemaining
                    case .speed: duration = tank.speedBoostTicksRemaining
                    case .attackBoost: duration = tank.attackBoostTicksRemaining
                    default: duration = 0
                    }
                    pickup.collection = .init(playerIndex: playerIndex, tick: tickValue,
                        healthRestored: max(0, tank.health - before.health),
                        reloadTicksRemoved: max(0, before.reloadTicksRemaining - tank.reloadTicksRemaining),
                        durationTicks: duration)
                    consumedByPlayerIndex = playerIndex
                    break
                }
            }

            if consumedByPlayerIndex != nil {
                pickup.isActive = false
                pickup.respawnTicksRemaining = randomizedPickupRespawnTicks()
            }

            pickups[index] = pickup
        }
    }

    private func applyPickup(_ type: TankPickupType, to tank: inout TankArenaTankState, collectorPlayerIndex: Int) {
        let effects = config.pickupEffects
        switch type {
        case .health:
            tank.health = min(tank.maxHealth, tank.health + effects.healthRestore)
        case .shield:
            tank.invulnerabilityTicksRemaining = max(tank.invulnerabilityTicksRemaining, secondsToTicks(effects.shieldDurationSeconds))
        case .speed:
            tank.speedBoostTicksRemaining = max(tank.speedBoostTicksRemaining, secondsToTicks(effects.speedBoostDurationSeconds))
        case .ammo:
            tank.reloadTicksRemaining = max(0, tank.reloadTicksRemaining - secondsToTicks(effects.reloadReductionSeconds))
        case .attackBoost:
            tank.attackBoostTicksRemaining = max(tank.attackBoostTicksRemaining, secondsToTicks(effects.attackBoostDurationSeconds))
        case .nuke:
            // Blast kills credit the collector in the damage path, not in this local copy.
            applyNuke(from: collectorPlayerIndex, center: tank.position)
            return
        }
        tanksByPlayerIndex[collectorPlayerIndex] = tank
    }

    private func applyNuke(from ownerPlayerIndex: Int, center: TankArenaVector2) {
        spawnImpact(at: center, type: .nuke)
        let radius = nukeRadiusTiles
        let radiusSquared = radius * radius
        for playerIndex in 1 ... config.rules.maxPlayers {
            guard playerIndex != ownerPlayerIndex else { continue }
            guard var tank = tanksByPlayerIndex[playerIndex], tank.isAlive else { continue }
            guard tank.invulnerabilityTicksRemaining <= 0 else { continue }

            let delta = tank.position - center
            guard delta.lengthSquared <= radiusSquared else { continue }

            let damage = Int(round(Double(tank.maxHealth) * nukeDamageMultiplier))
            applyProjectileDamage(
                ownerPlayerIndex: ownerPlayerIndex,
                targetPlayerIndex: playerIndex,
                targetTank: &tank,
                damage: damage,
                sourcePosition: center,
                hitZone: .side,
                impactType: .nuke
            )
            tanksByPlayerIndex[playerIndex] = tank
        }
        applyExplosionDamageToWalls(
            center: center,
            radiusTiles: radius,
            baseDamage: nukeWallDamage
        )
    }

    // MARK: - Fog of War Memory

    private func updateFogMemory() {
        for observerIndex in 1 ... config.rules.maxPlayers {
            guard let observer = tanksByPlayerIndex[observerIndex], observer.isAlive else { continue }

            let visibleEnemies = visibleEnemyIndices(for: observer)
            for enemyIndex in visibleEnemies {
                guard let enemy = tanksByPlayerIndex[enemyIndex], enemy.isAlive else { continue }
                lastKnownEnemyPositions[observerIndex]?[enemyIndex] = (
                    position: enemy.position,
                    bodyAngle: enemy.bodyAngle,
                    tick: tickValue
                )
            }
        }
    }

    private func canObserve(from source: TankArenaVector2, to target: TankArenaVector2, playerIndex: Int) -> Bool {
        let radarReveals = radarPings.contains {
            $0.ownerPlayerIndex == playerIndex && (target - $0.position).lengthSquared <= $0.radiusTiles * $0.radiusTiles
        }
        if radarReveals { return true }
        guard (target - source).lengthSquared <= visionRangeTiles * visionRangeTiles else { return false }
        return hasLineOfSight(from: source, to: target) && !obscuredBySmoke(from: source, to: target)
    }

    private func obscuredBySmoke(from source: TankArenaVector2, to target: TankArenaVector2) -> Bool {
        smokeClouds.contains {
            linePassesThroughCircle(from: source, to: target, center: $0.position, radius: $0.radiusTiles)
        }
    }

    private func visibleEnemyIndices(for tank: TankArenaTankState) -> [Int] {
        guard tank.isAlive else { return [] }
        return tanksByPlayerIndex.values.filter {
            $0.playerIndex != tank.playerIndex && $0.isAlive && canObserve(from: tank.position, to: $0.position, playerIndex: tank.playerIndex)
        }.map(\.playerIndex)
    }

    private func buildGhostPositions(forPlayerIndex playerIndex: Int) -> [TankArenaGhostPosition] {
        guard let known = lastKnownEnemyPositions[playerIndex] else { return [] }
        var ghosts: [TankArenaGhostPosition] = []

        for (enemyIndex, info) in known {
            let ageTicks = tickValue - info.tick
            guard ageTicks < ghostMaxAgeTicks else { continue }
            guard ageTicks > 0 else { continue }
            if let tile = tileCoordinate(for: info.position),
               cachedVisibleTileIndicesByPlayer()[playerIndex]?.contains(tileIndex(col: tile.col, row: tile.row)) == true {
                continue // The old position is visibly empty; it is no longer useful intelligence.
            }
            ghosts.append(TankArenaGhostPosition(
                playerIndex: enemyIndex,
                position: info.position,
                bodyAngle: info.bodyAngle,
                ageTicks: ageTicks
            ))
        }
        return ghosts
    }

    // MARK: - Win Condition

    private static let drawWinnerIndex = 0

    private func resolveWinCondition() {
        if let tank = tanksByPlayerIndex.values.first(where: { $0.kills >= config.rules.killTarget }) {
            winnerPlayerIndex = tank.playerIndex
            return
        }

        let elapsedSeconds = Double(tickValue) / Double(ticksPerSecond)
        guard elapsedSeconds >= Double(config.rules.timeLimitSeconds) else { return }

        let ranked = tanksByPlayerIndex.values.sorted {
            if $0.kills == $1.kills {
                return $0.deaths < $1.deaths
            }
            return $0.kills > $1.kills
        }

        if ranked.count >= 2, ranked[0].kills == ranked[1].kills {
            winnerPlayerIndex = TankArenaSimulation.drawWinnerIndex
        } else {
            winnerPlayerIndex = ranked.first?.playerIndex
        }
    }

    // MARK: - Spawn & Respawn

    private func respawnTank(_ tank: inout TankArenaTankState) -> Bool {
        let spawn = spawnPoint(for: tank.playerIndex)
        let bodies = otherTankBodies(for: tank.playerIndex)
        let radius = TankArenaCollision.hullRadius(for: tank.tankClass)
        var candidates = [spawn]
        for ring in 1...8 {
            for y in -ring...ring {
                for x in -ring...ring where max(abs(x), abs(y)) == ring {
                    candidates.append(spawn + .init(x: Double(x), y: Double(y)))
                }
            }
        }
        guard let position = candidates.first(where: { candidate in
            !isBlockedForTank(candidate) && bodies.allSatisfy {
                (candidate - $0.position).length >= radius + $0.radius
            }
        }) else { return false }
        tank.position = position
        tank.health = tank.maxHealth
        tank.reloadTicksRemaining = 0
        tank.currentSpeed = 0
        tank.invulnerabilityTicksRemaining = secondsToTicks(config.rules.spawnInvulnerabilitySeconds)
        tank.minesRemaining = minesPerSpawn
        tank.mineCooldownTicksRemaining = 0
        return true
    }

    private func spawnPoint(for playerIndex: Int) -> TankArenaVector2 {
        if let battlefield, battlefield.spawnPoints.indices.contains(playerIndex - 1) {
            return battlefield.spawnPoints[playerIndex - 1]
        }
        let margin = 4.5
        switch playerIndex {
        case 1:
            return TankArenaVector2(x: margin, y: margin)
        case 2:
            return TankArenaVector2(x: arenaSize.x - margin, y: margin)
        case 3:
            return TankArenaVector2(x: margin, y: arenaSize.y - margin)
        case 4:
            return TankArenaVector2(x: arenaSize.x - margin, y: arenaSize.y - margin)
        default:
            return TankArenaVector2(x: arenaSize.x * 0.5, y: arenaSize.y * 0.5)
        }
    }

    // MARK: - Vision

    private func visibleTileIndices(for tank: TankArenaTankState) -> Set<Int> {
        var visible: Set<Int> = []
        func visitCircle(center: TankArenaVector2, radius: Double, reveals: (TankArenaVector2) -> Bool) {
            let minX = max(0, Int(floor(center.x - radius)))
            let maxX = min(arenaWidth - 1, Int(ceil(center.x + radius)))
            let minY = max(0, Int(floor(center.y - radius)))
            let maxY = min(arenaHeight - 1, Int(ceil(center.y + radius)))
            guard minX <= maxX, minY <= maxY else { return }
            for y in minY...maxY { for x in minX...maxX {
                let point = TankArenaVector2(x: Double(x) + 0.5, y: Double(y) + 0.5)
                if (point - center).lengthSquared <= radius * radius, reveals(point) {
                    visible.insert(tileIndex(col: x, row: y))
                }
            } }
        }
        visitCircle(center: tank.position, radius: visionRangeTiles) { point in
            let smokeObscures = smokeClouds.contains {
                linePassesThroughCircle(from: tank.position, to: point, center: $0.position, radius: $0.radiusTiles)
            }
            return (!smokeObscures || (point - tank.position).lengthSquared < 2.25)
                && hasLineOfSight(from: tank.position, to: point, allowTargetWall: true)
        }
        for ping in radarPings where ping.ownerPlayerIndex == tank.playerIndex {
            visitCircle(center: ping.position, radius: ping.radiusTiles) { _ in true }
        }
        return visible
    }

    func hasLineOfSight(from source: TankArenaVector2, to target: TankArenaVector2, allowTargetWall: Bool = false) -> Bool {
        guard let start = tileCoordinate(for: source), let end = tileCoordinate(for: target) else {
            return false
        }

        var x = start.col
        var y = start.row
        let dx = abs(end.col - x)
        let dy = -abs(end.row - y)
        let sx = x < end.col ? 1 : -1
        let sy = y < end.row ? 1 : -1
        var err = dx + dy

        while true {
            let isStartTile = x == start.col && y == start.row
            if !isStartTile, terrain[tileIndex(col: x, row: y)].blocksSight {
                let isTargetTile = x == end.col && y == end.row
                let foliage = terrain[tileIndex(col: x, row: y)] == .forest
                if foliage && (target - source).length < 2.3 { /* nearby hulls remain visible */ }
                else { return allowTargetWall && isTargetTile }
            }

            if x == end.col, y == end.row {
                return true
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

    // MARK: - Collision (Sliding + Corner Nudge)

    private func otherTankBodies(for playerIndex: Int) -> [TankArenaCollision.Body] {
        tanksByPlayerIndex.values.filter { $0.playerIndex != playerIndex && $0.isAlive }
            .sorted { $0.playerIndex < $1.playerIndex }
            .map { .init(position: $0.position, radius: TankArenaCollision.hullRadius(for: $0.tankClass)) }
    }

    private func resolvedTankPosition(for tank: TankArenaTankState, desired: TankArenaVector2) -> TankArenaVector2 {
        TankArenaCollision.resolve(from: tank.position, to: desired, radius: tankCollisionRadiusTiles,
                                   width: arenaWidth, height: arenaHeight, terrain: terrain,
                                   bodyRadius: TankArenaCollision.hullRadius(for: tank.tankClass),
                                   bodies: otherTankBodies(for: tank.playerIndex))
    }

    private func isBlockedForTank(_ position: TankArenaVector2) -> Bool {
        TankArenaCollision.isBlocked(position, radius: tankCollisionRadiusTiles,
                                     width: arenaWidth, height: arenaHeight, terrain: terrain)
    }

    private func isBlockedForProjectile(_ position: TankArenaVector2) -> Bool {
        let r = projectileCollisionRadiusTiles
        let minCol = Int(floor(position.x - r))
        let maxCol = Int(floor(position.x + r))
        let minRow = Int(floor(position.y - r))
        let maxRow = Int(floor(position.y + r))

        for row in minRow ... maxRow {
            for col in minCol ... maxCol {
                if !isInBounds(col: col, row: row) || terrain[tileIndex(col: col, row: row)].stopsShells {
                    return true
                }
            }
        }
        return false
    }

    // MARK: - Destructible Walls

    private func initializeDestructibleWalls() {
        destructibleWallHealthByTileIndex.removeAll(keepingCapacity: true)
        guard arenaWidth > 2, arenaHeight > 2 else { return }

        for row in 1 ..< (arenaHeight - 1) {
            for col in 1 ..< (arenaWidth - 1) {
                let idx = tileIndex(col: col, row: row)
                guard terrain.indices.contains(idx), terrain[idx].isDestructible else { continue }
                destructibleWallHealthByTileIndex[idx] = destructibleWallMaxHealth
            }
        }
    }

    private func recordTerrainChange(tileIndex: Int, tileType: TankArenaTileType) {
        terrainChangesByTileIndexThisTick[tileIndex] = tileType
        for player in players.keys { unseenChanges[player, default: []].insert(tileIndex) }
    }

    private func applyProjectileDamageToWalls(at position: TankArenaVector2, projectileDamage: Int) {
        let wallDamage = max(1, Int(round(Double(projectileDamage) * projectileWallDamageScale)))
        applyExplosionDamageToWalls(
            center: position,
            radiusTiles: projectileWallSplashRadiusTiles,
            baseDamage: wallDamage,
            maxImpactBursts: 1
        )
    }

    private func applyExplosionDamageToWalls(
        center: TankArenaVector2,
        radiusTiles: Double,
        baseDamage: Int,
        maxImpactBursts: Int = 3
    ) {
        guard baseDamage > 0, radiusTiles > 0 else { return }
        let radiusSquared = radiusTiles * radiusTiles
        let minCol = max(0, Int(floor(center.x - radiusTiles)))
        let maxCol = min(arenaWidth - 1, Int(ceil(center.x + radiusTiles)))
        let minRow = max(0, Int(floor(center.y - radiusTiles)))
        let maxRow = min(arenaHeight - 1, Int(ceil(center.y + radiusTiles)))
        guard minCol <= maxCol, minRow <= maxRow else { return }
        var burstCount = 0

        for row in minRow ... maxRow {
            for col in minCol ... maxCol {
                let idx = tileIndex(col: col, row: row)
                guard terrain.indices.contains(idx), terrain[idx].isDestructible else { continue }
                guard destructibleWallHealthByTileIndex[idx] != nil else { continue }

                let tileCenter = TankArenaVector2(
                    x: Double(col) + 0.5,
                    y: Double(row) + 0.5
                )
                let delta = tileCenter - center
                guard delta.lengthSquared <= radiusSquared else { continue }

                let normalizedDistance = min(1.0, delta.length / radiusTiles)
                let falloff = max(0.25, 1.0 - normalizedDistance)
                let damage = max(1, Int(round(Double(baseDamage) * falloff)))
                guard applyWallDamage(tileIndex: idx, damage: damage) else { continue }

                if burstCount < maxImpactBursts {
                    spawnImpact(at: tileCenter, type: .explosion)
                    burstCount += 1
                }
            }
        }
    }

    @discardableResult
    private func applyWallDamage(tileIndex: Int, damage: Int) -> Bool {
        guard damage > 0 else { return false }
        guard terrain.indices.contains(tileIndex), terrain[tileIndex].isDestructible else { return false }
        guard let currentHealth = destructibleWallHealthByTileIndex[tileIndex] else { return false }

        let remainingHealth = currentHealth - damage
        if remainingHealth > 0 {
            destructibleWallHealthByTileIndex[tileIndex] = remainingHealth
            return false
        }

        destructibleWallHealthByTileIndex.removeValue(forKey: tileIndex)
        let replacementTile: TankArenaTileType = ((tileIndex + tickValue) % 3 == 0) ? .mud : .groundC
        terrain[tileIndex] = replacementTile
        recordTerrainChange(tileIndex: tileIndex, tileType: replacementTile)
        return true
    }

    // MARK: - Tile Helpers

    func tileTypeAtPosition(_ position: TankArenaVector2) -> TankArenaTileType {
        guard let coord = tileCoordinate(for: position) else { return .wall }
        let idx = tileIndex(col: coord.col, row: coord.row)
        guard terrain.indices.contains(idx) else { return .wall }
        return terrain[idx]
    }

    var arenaWidth: Int { Int(arenaSize.x) }
    var arenaHeight: Int { Int(arenaSize.y) }

    private func isInBounds(col: Int, row: Int) -> Bool {
        col >= 0 && row >= 0 && col < arenaWidth && row < arenaHeight
    }

    func tileIndex(col: Int, row: Int) -> Int {
        row * arenaWidth + col
    }

    private func tileCoordinate(for worldPosition: TankArenaVector2) -> (col: Int, row: Int)? {
        let col = Int(floor(worldPosition.x))
        let row = Int(floor(worldPosition.y))
        guard isInBounds(col: col, row: row) else { return nil }
        return (col, row)
    }

    private func isWall(col: Int, row: Int) -> Bool {
        guard isInBounds(col: col, row: row) else { return true }
        return !terrain[tileIndex(col: col, row: row)].isPassable
    }

    private func isWall(atWorldPosition worldPosition: TankArenaVector2) -> Bool {
        guard let tile = tileCoordinate(for: worldPosition) else { return true }
        return isWall(col: tile.col, row: tile.row)
    }

    // MARK: - Utility Helpers

    private func tankColor(forPlayerIndex playerIndex: Int) -> TankPlayerColor {
        let colors = TankPlayerColor.allCases
        return colors[max(0, playerIndex - 1) % colors.count]
    }

    func secondsToTicks(_ seconds: Double) -> Int {
        max(1, Int(round(seconds * Double(ticksPerSecond))))
    }

    private func clamp(position: TankArenaVector2, margin: Double) -> TankArenaVector2 {
        TankArenaVector2(
            x: min(max(position.x, margin), arenaSize.x - margin),
            y: min(max(position.y, margin), arenaSize.y - margin)
        )
    }

    private func isInsideArena(_ position: TankArenaVector2, margin: Double) -> Bool {
        position.x >= margin
            && position.y >= margin
            && position.x <= arenaSize.x - margin
            && position.y <= arenaSize.y - margin
    }

    private func angleFromDirection(_ direction: TankArenaVector2) -> Double {
        atan2(direction.y, direction.x) - (.pi * 0.5)
    }

    private func directionFromAngle(_ angle: Double) -> TankArenaVector2 {
        let adjusted = angle + (.pi * 0.5)
        return TankArenaVector2(x: cos(adjusted), y: sin(adjusted))
    }

    private func normalizedAngle(_ angle: Double) -> Double {
        var value = angle
        while value <= -.pi {
            value += (.pi * 2)
        }
        while value > .pi {
            value -= (.pi * 2)
        }
        return value
    }

    private func clampedUnit(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(1, max(-1, value))
    }

    private func signWithDeadzone(_ value: Double, deadzone: Double = 0.18) -> Int {
        if value > deadzone { return 1 }
        if value < -deadzone { return -1 }
        return 0
    }

    private func randomizedPickupRespawnTicks() -> Int {
        let range = config.pickups.respawnSeconds
        let roll = nextRandomUnit()
        let seconds = range.lowerBound + ((range.upperBound - range.lowerBound) * roll)
        return secondsToTicks(seconds)
    }

    private func nextRandomUnit() -> Double {
        randomState = randomState &* 2862933555777941757 &+ 3037000493
        let upper = randomState >> 11
        return Double(upper) / Double(UInt64.max >> 11)
    }

    private func linePassesThroughCircle(from a: TankArenaVector2, to b: TankArenaVector2, center: TankArenaVector2, radius: Double) -> Bool {
        let d = b - a
        let f = a - center
        let a2 = d.dot(d)
        let b2 = 2.0 * f.dot(d)
        let c2 = f.dot(f) - radius * radius
        var discriminant = b2 * b2 - 4 * a2 * c2
        if discriminant < 0 { return false }
        discriminant = sqrt(discriminant)
        let t1 = (-b2 - discriminant) / (2 * a2)
        let t2 = (-b2 + discriminant) / (2 * a2)
        return (t1 >= 0 && t1 <= 1) || (t2 >= 0 && t2 <= 1) || (t1 < 0 && t2 > 1)
    }

    // MARK: - State Management & Rollback

    func computeStateChecksum() -> Int {
        #if DEBUG
        diagnosticChecksumBuildCount += 1
        #endif
        var hasher = TankArenaStateHasher()
        hasher.combine(tickValue)
        hasher.combine(randomState)
        hasher.combine(winnerPlayerIndex)

        for tank in tanksByPlayerIndex.values.sorted(by: { $0.id < $1.id }) {
            hasher.combine(tank.id)
            hasher.combine(tank.position.x)
            hasher.combine(tank.position.y)
            hasher.combine(tank.health)
            hasher.combine(tank.kills)
            hasher.combine(defensesByPlayer[tank.playerIndex])
        }

        for gun in pillboxes.sorted(by: { $0.id < $1.id }) {
            hasher.combine(gun.id)
            hasher.combine(gun.ownerPlayerIndex)
            hasher.combine(gun.health)
            hasher.combine(gun.respawnTicksRemaining)
            hasher.combine(gun.defense?.ticks)
        }

        for projectile in projectiles.sorted(by: { $0.id < $1.id }) {
            hasher.combine(projectile.id)
            hasher.combine(projectile.position.x)
            hasher.combine(projectile.position.y)
        }

        for pickup in pickups.sorted(by: { $0.id < $1.id }) {
            hasher.combine(pickup.id)
            hasher.combine(pickup.isActive)
        }

        for mine in mines.sorted(by: { $0.id < $1.id }) {
            hasher.combine(mine.id)
            hasher.combine(mine.position.x)
            hasher.combine(mine.position.y)
        }

        return hasher.finalize()
    }

    func restoreState(from snapshot: TankArenaSnapshot) {
        commonSnapshotCache = nil
        self.tickValue = snapshot.tick
        self.winnerPlayerIndex = snapshot.winnerPlayerIndex
        self.terrain = snapshot.terrain
        knownTerrain.removeAll(keepingCapacity: true)
        revealedChanges.removeAll(keepingCapacity: true)
        unseenChanges.removeAll(keepingCapacity: true)
        terrainChangesByTileIndexThisTick.removeAll(keepingCapacity: true)
        for player in botMemories.keys { botMemories[player]?.currentPath = nil }
        self.players = snapshot.players
        inputsByPlayerIndex.removeAll()
        inputQueueByPlayerIndex.removeAll()
        actionInboxes = players.filter { $0.value == .human }.mapValues { _ in TankArenaActionInbox() }

        self.tanksByPlayerIndex.removeAll()
        for tank in snapshot.tanks {
            self.tanksByPlayerIndex[tank.playerIndex] = tank
        }

        self.projectiles = snapshot.projectiles
        self.impacts = snapshot.impacts
        impactAudience.removeAll(keepingCapacity: true)
        combatCues.removeAll(keepingCapacity: true)
        self.pickups = snapshot.pickups
        self.mines = snapshot.mines
        
        self.smokeClouds = snapshot.smokeClouds
        self.radarPings = snapshot.radarPings
        self.artilleryStrikes = snapshot.artilleryStrikes
        self.pillboxes = snapshot.pillboxes
        defensesByPlayer.removeAll(keepingCapacity: true)
        for score in snapshot.scores {
            defensesByPlayer[score.playerIndex] = score.defenses
        }

        self.randomState = snapshot.randomState
        self.currentBotUpdateIndex = 0
        self.pathCache.removeAll()
        refreshVisibleTileCache()
    }
}
