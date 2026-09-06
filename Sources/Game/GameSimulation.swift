import Foundation

enum GameFaction: String, Codable, Equatable {
    case human
    case alien
}

enum GameUnitRole: String, CaseIterable, Codable, Equatable {
    case worker
    case scout
    case trooper

    var shortLabel: String {
        switch self {
        case .worker:
            return "W"
        case .scout:
            return "S"
        case .trooper:
            return "T"
        }
    }
}

enum GameResourceType: String, Codable, Equatable {
    case ore
    case biomass

    var shortLabel: String {
        switch self {
        case .ore:
            return "Ore"
        case .biomass:
            return "Bio"
        }
    }
}

enum GameBuildingType: String, Codable, Equatable {
    case commandHub
    case barracks
    case xenoHatch

    var shortLabel: String {
        switch self {
        case .commandHub:
            return "HQ"
        case .barracks:
            return "BAR"
        case .xenoHatch:
            return "XEN"
        }
    }
}

struct GameResourceCost: Equatable {
    var ore: Int
    var biomass: Int
}

struct ProductionQueueItem: Equatable {
    var role: GameUnitRole
    var remainingTicks: Int
}

struct GameWorldPoint: Equatable {
    var xMilli: Int
    var yMilli: Int
}

enum WorkerHarvestPhase: Equatable {
    case toResource
    case gathering(remainingTicks: Int)
    case toDropoff
}

enum WorkerBuildPhase: Equatable {
    case toSite
    case building
}

enum WorkerTask: Equatable {
    case harvest(resourceID: Int, phase: WorkerHarvestPhase)
    case construct(buildingID: Int, phase: WorkerBuildPhase)
}

struct GameUnit: Identifiable, Equatable {
    var id: Int
    var ownerPlayerIndex: Int
    var faction: GameFaction
    var role: GameUnitRole
    var health: Int
    var position: GameWorldPoint
    var destination: GameWorldPoint?
    var attackCooldownTicks: Int
    var cargoType: GameResourceType?
    var cargoAmount: Int
    var workerTask: WorkerTask?
    var attackMoveDestination: GameWorldPoint?
}

struct GameResourceNode: Identifiable, Equatable {
    var id: Int
    var type: GameResourceType
    var amount: Int
    var col: Int
    var row: Int
}

struct GameBuilding: Identifiable, Equatable {
    var id: Int
    var ownerPlayerIndex: Int
    var faction: GameFaction
    var type: GameBuildingType
    var health: Int
    var col: Int
    var row: Int
    var isCompleted: Bool
    var constructionRemainingTicks: Int
    var constructionTotalTicks: Int
    var rallyCol: Int?
    var rallyRow: Int?
    var queue: [ProductionQueueItem]
}

enum FogTileState: UInt8, Equatable {
    case hidden
    case explored
    case visible
}

struct GamePlayerState: Equatable {
    var playerIndex: Int
    var techLevel: Int
    var techProgress: Int
    var supplyUsed: Int
    var supplyCap: Int
    var ore: Int
    var biomass: Int
}

struct GameSimulationSnapshot: Equatable {
    var tick: Int
    var width: Int
    var height: Int
    var units: [GameUnit]
    var resources: [GameResourceNode]
    var buildings: [GameBuilding]
    var localPlayerIndex: Int
    var fog: [FogTileState]
    var localPlayer: GamePlayerState
}

private struct GameUnitProfile {
    var maxHealth: Int
    var moveSpeedMilliPerTick: Int
    var sightRangeTiles: Int
    var attackRangeMilli: Int
    var attackDamage: Int
    var attackCooldownTicks: Int
}

private struct TileCoordinateKey: Hashable {
    var col: Int
    var row: Int
}

final class GameSimulation {
    static let ticksPerSecond: Int = 20
    static let milliTile: Int = 1000

    private enum CombatTarget {
        case unit(Int)
        case building(Int)
    }

    private let map: RTSMap
    private let localPlayerIndex: Int

    private var tickValue = 0
    private var nextUnitID = 1
    private var nextResourceID = 1
    private var nextBuildingID = 1

    private var unitsByID: [Int: GameUnit] = [:]
    private var resourcesByID: [Int: GameResourceNode] = [:]
    private var buildingsByID: [Int: GameBuilding] = [:]
    private var playerStateByIndex: [Int: GamePlayerState] = [:]
    private var fallbackDropoffByPlayer: [Int: TileCoordinateKey] = [:]

    private var fogVisible: [Bool]
    private var fogExplored: [Bool]

    init(map: RTSMap, localPlayerIndex: Int = 1) {
        self.map = map
        self.localPlayerIndex = localPlayerIndex

        let tileCount = max(1, map.width * map.height)
        fogVisible = Array(repeating: false, count: tileCount)
        fogExplored = Array(repeating: false, count: tileCount)

        seedInitialState()
        rebuildFogOfWar()
    }

    func snapshot() -> GameSimulationSnapshot {
        let localDefault = GamePlayerState(
            playerIndex: localPlayerIndex,
            techLevel: 1,
            techProgress: 0,
            supplyUsed: 0,
            supplyCap: 10,
            ore: 0,
            biomass: 0
        )

        let fog: [FogTileState] = fogVisible.enumerated().map { index, isVisible in
            if isVisible {
                return .visible
            }
            return fogExplored[index] ? .explored : .hidden
        }

        return GameSimulationSnapshot(
            tick: tickValue,
            width: map.width,
            height: map.height,
            units: unitsByID.values.sorted { $0.id < $1.id },
            resources: resourcesByID.values.sorted { $0.id < $1.id },
            buildings: buildingsByID.values.sorted { $0.id < $1.id },
            localPlayerIndex: localPlayerIndex,
            fog: fog,
            localPlayer: playerStateByIndex[localPlayerIndex] ?? localDefault
        )
    }

    @discardableResult
    func issueMove(unitIDs: [Int], targetCol: Int, targetRow: Int, issuingPlayerIndex: Int) -> Bool {
        guard map.isInBounds(col: targetCol, row: targetRow) else { return false }

        let offsets: [(Int, Int)] = [
            (0, 0),
            (1, 0),
            (0, 1),
            (-1, 0),
            (0, -1),
            (1, 1),
            (-1, 1),
            (1, -1),
            (-1, -1)
        ]

        var changed = false
        let uniqueUnitIDs = Array(Set(unitIDs)).sorted()
        for (formationIndex, unitID) in uniqueUnitIDs.enumerated() {
            guard var unit = unitsByID[unitID], unit.ownerPlayerIndex == issuingPlayerIndex else { continue }

            let desiredOffset = offsets[formationIndex % offsets.count]
            let desiredCol = targetCol + desiredOffset.0
            let desiredRow = targetRow + desiredOffset.1
            let destinationTile = nearestWalkableTile(aroundCol: desiredCol, row: desiredRow, maxRadius: 2)
                ?? nearestWalkableTile(aroundCol: targetCol, row: targetRow, maxRadius: 4)

            guard let destinationTile else { continue }

            unit.destination = worldPoint(col: destinationTile.col, row: destinationTile.row)
            unit.workerTask = nil
            unit.attackMoveDestination = nil
            unitsByID[unitID] = unit
            changed = true
        }

        return changed
    }

    @discardableResult
    func issueAttackMove(unitIDs: [Int], targetCol: Int, targetRow: Int, issuingPlayerIndex: Int) -> Bool {
        guard map.isInBounds(col: targetCol, row: targetRow) else { return false }

        let offsets: [(Int, Int)] = [
            (0, 0),
            (1, 0),
            (0, 1),
            (-1, 0),
            (0, -1),
            (1, 1),
            (-1, 1),
            (1, -1),
            (-1, -1)
        ]

        var changed = false
        let uniqueUnitIDs = Array(Set(unitIDs)).sorted()
        for (formationIndex, unitID) in uniqueUnitIDs.enumerated() {
            guard var unit = unitsByID[unitID], unit.ownerPlayerIndex == issuingPlayerIndex else { continue }

            let desiredOffset = offsets[formationIndex % offsets.count]
            let desiredCol = targetCol + desiredOffset.0
            let desiredRow = targetRow + desiredOffset.1
            let destinationTile = nearestWalkableTile(aroundCol: desiredCol, row: desiredRow, maxRadius: 2)
                ?? nearestWalkableTile(aroundCol: targetCol, row: targetRow, maxRadius: 4)

            guard let destinationTile else { continue }

            let destination = worldPoint(col: destinationTile.col, row: destinationTile.row)
            unit.destination = destination
            unit.workerTask = nil
            unit.attackMoveDestination = destination
            unitsByID[unitID] = unit
            changed = true
        }

        return changed
    }

    @discardableResult
    func issueHarvest(unitIDs: [Int], resourceID: Int, issuingPlayerIndex: Int) -> Bool {
        guard let resource = resourcesByID[resourceID], resource.amount > 0 else { return false }

        var changed = false
        let uniqueUnitIDs = Array(Set(unitIDs)).sorted()
        for unitID in uniqueUnitIDs {
            guard var unit = unitsByID[unitID], unit.ownerPlayerIndex == issuingPlayerIndex else { continue }
            guard unit.role == .worker else { continue }

            unit.workerTask = .harvest(resourceID: resourceID, phase: .toResource)
            unit.destination = worldPoint(col: resource.col, row: resource.row)
            unit.attackMoveDestination = nil
            unitsByID[unitID] = unit
            changed = true
        }

        return changed
    }

    @discardableResult
    func issueBuild(unitIDs: [Int], buildingType: GameBuildingType, targetCol: Int, targetRow: Int, issuingPlayerIndex: Int) -> Bool {
        guard map.isInBounds(col: targetCol, row: targetRow) else { return false }
        guard buildingType == .barracks || buildingType == .xenoHatch else { return false }

        let builderID = Array(Set(unitIDs)).sorted().first { unitID in
            guard let unit = unitsByID[unitID] else { return false }
            return unit.ownerPlayerIndex == issuingPlayerIndex && unit.role == .worker
        }

        guard let builderID,
              var builder = unitsByID[builderID],
              var player = playerStateByIndex[issuingPlayerIndex]
        else {
            return false
        }

        let playerFaction = faction(for: issuingPlayerIndex)
        if playerFaction == .human, buildingType != .barracks {
            return false
        }
        if playerFaction == .alien, buildingType != .xenoHatch {
            return false
        }

        let cost = buildCost(for: buildingType)
        guard player.ore >= cost.ore, player.biomass >= cost.biomass else {
            return false
        }

        let buildSite = nearestWalkableTile(aroundCol: targetCol, row: targetRow, maxRadius: 4) { candidate in
            !self.tileOccupiedByBuildingOrResource(col: candidate.col, row: candidate.row)
        }

        guard let buildSite else { return false }

        player.ore -= cost.ore
        player.biomass -= cost.biomass
        playerStateByIndex[issuingPlayerIndex] = player

        let buildTime = constructionTicks(for: buildingType)
        let building = GameBuilding(
            id: nextBuildingID,
            ownerPlayerIndex: issuingPlayerIndex,
            faction: playerFaction,
            type: buildingType,
            health: 1,
            col: buildSite.col,
            row: buildSite.row,
            isCompleted: false,
            constructionRemainingTicks: buildTime,
            constructionTotalTicks: buildTime,
            rallyCol: nil,
            rallyRow: nil,
            queue: []
        )
        buildingsByID[nextBuildingID] = building

        builder.workerTask = .construct(buildingID: nextBuildingID, phase: .toSite)
        builder.destination = worldPoint(col: buildSite.col, row: buildSite.row)
        builder.attackMoveDestination = nil
        unitsByID[builderID] = builder

        nextBuildingID += 1
        return true
    }

    @discardableResult
    func issueSetRally(buildingIDs: [Int], targetCol: Int, targetRow: Int, issuingPlayerIndex: Int) -> Bool {
        guard map.isInBounds(col: targetCol, row: targetRow) else { return false }

        let rallyTile = nearestWalkableTile(aroundCol: targetCol, row: targetRow, maxRadius: 2)
            ?? TileCoordinateKey(col: targetCol, row: targetRow)

        var changed = false
        for buildingID in Array(Set(buildingIDs)).sorted() {
            guard var building = buildingsByID[buildingID] else { continue }
            guard building.ownerPlayerIndex == issuingPlayerIndex, building.isCompleted else { continue }
            guard building.type == .barracks || building.type == .xenoHatch else { continue }

            building.rallyCol = rallyTile.col
            building.rallyRow = rallyTile.row
            buildingsByID[buildingID] = building
            changed = true
        }

        return changed
    }

    @discardableResult
    func enqueueProduction(buildingIDs: [Int], unitRole: GameUnitRole, issuingPlayerIndex: Int) -> Bool {
        let uniqueBuildingIDs = Array(Set(buildingIDs)).sorted()
        guard !uniqueBuildingIDs.isEmpty else { return false }

        let targetBuildingID = uniqueBuildingIDs.first { buildingID in
            guard let building = buildingsByID[buildingID] else { return false }
            guard building.ownerPlayerIndex == issuingPlayerIndex else { return false }
            guard building.isCompleted else { return false }
            return canProduce(unitRole: unitRole, in: building.type)
        }

        guard let targetBuildingID,
              var building = buildingsByID[targetBuildingID],
              var player = playerStateByIndex[issuingPlayerIndex]
        else {
            return false
        }

        let cost = unitCost(for: unitRole)
        guard player.ore >= cost.ore, player.biomass >= cost.biomass else {
            return false
        }

        let projectedSupply = player.supplyUsed + queuedUnitCount(for: issuingPlayerIndex)
        guard projectedSupply + 1 <= player.supplyCap else {
            return false
        }

        player.ore -= cost.ore
        player.biomass -= cost.biomass
        playerStateByIndex[issuingPlayerIndex] = player

        let item = ProductionQueueItem(role: unitRole, remainingTicks: productionTicks(for: unitRole))
        building.queue.append(item)
        buildingsByID[targetBuildingID] = building
        return true
    }

    func advanceTick() {
        tickValue += 1

        processAttackMoveOneTick()
        moveUnitsOneTick()
        processWorkersOneTick()
        processProductionQueuesOneTick()
        resolveCombatOneTick()
        updatePlayerProgressionOneTick()
        runAIOneTick()
        rebuildFogOfWar()
    }

    private func seedInitialState() {
        let starts = map.objects
            .filter { $0.kind == .playerStart }
            .sorted {
                let lhs = $0.playerIndex ?? 0
                let rhs = $1.playerIndex ?? 0
                if lhs == rhs {
                    return $0.id.uuidString < $1.id.uuidString
                }
                return lhs < rhs
            }

        var knownPlayers = Set(starts.compactMap(\.playerIndex).filter { $0 >= 1 && $0 <= 4 })
        if knownPlayers.isEmpty {
            knownPlayers = [1, 2]
        }

        for playerIndex in knownPlayers.sorted() {
            playerStateByIndex[playerIndex] = GamePlayerState(
                playerIndex: playerIndex,
                techLevel: 1,
                techProgress: 0,
                supplyUsed: 0,
                supplyCap: 10,
                ore: 80,
                biomass: 60
            )
        }

        var spawnByPlayer: [Int: TileCoordinateKey] = [:]
        for start in starts {
            guard let playerIndex = start.playerIndex, playerStateByIndex[playerIndex] != nil else { continue }
            if spawnByPlayer[playerIndex] == nil {
                spawnByPlayer[playerIndex] = TileCoordinateKey(col: start.col, row: start.row)
            }
        }

        if spawnByPlayer.isEmpty {
            let left = TileCoordinateKey(col: max(1, map.width / 4), row: map.height / 2)
            let right = TileCoordinateKey(col: min(map.width - 2, (map.width * 3) / 4), row: map.height / 2)
            spawnByPlayer[1] = left
            spawnByPlayer[2] = right
        }

        for playerIndex in knownPlayers.sorted() {
            let fallback = playerIndex == 1
                ? TileCoordinateKey(col: max(1, map.width / 4), row: map.height / 2)
                : TileCoordinateKey(col: min(map.width - 2, (map.width * 3) / 4), row: map.height / 2)
            let spawnTile = spawnByPlayer[playerIndex] ?? fallback
            let playerFaction = faction(for: playerIndex)
            let hubTile = spawnCommandHub(for: playerIndex, aroundCol: spawnTile.col, row: spawnTile.row, faction: playerFaction)
            spawnInitialRoster(for: playerIndex, faction: playerFaction, aroundCol: hubTile.col, row: hubTile.row)
        }

        seedResourceNodes(spawnByPlayer: spawnByPlayer)
        updateSupplyState()
    }

    private func faction(for playerIndex: Int) -> GameFaction {
        if let building = buildingsByID.values.first(where: { $0.ownerPlayerIndex == playerIndex }) {
            return building.faction
        }
        if let unit = unitsByID.values.first(where: { $0.ownerPlayerIndex == playerIndex }) {
            return unit.faction
        }
        return playerIndex == 1 ? .human : .alien
    }

    private func spawnCommandHub(for playerIndex: Int, aroundCol col: Int, row: Int, faction: GameFaction) -> TileCoordinateKey {
        let tile = nearestWalkableTile(aroundCol: col, row: row, maxRadius: 4) ?? TileCoordinateKey(col: col, row: row)
        let building = GameBuilding(
            id: nextBuildingID,
            ownerPlayerIndex: playerIndex,
            faction: faction,
            type: .commandHub,
            health: maxHealth(for: .commandHub),
            col: tile.col,
            row: tile.row,
            isCompleted: true,
            constructionRemainingTicks: 0,
            constructionTotalTicks: 0,
            rallyCol: nil,
            rallyRow: nil,
            queue: []
        )
        buildingsByID[nextBuildingID] = building
        nextBuildingID += 1
        fallbackDropoffByPlayer[playerIndex] = tile
        return tile
    }

    private func spawnInitialRoster(for playerIndex: Int, faction: GameFaction, aroundCol col: Int, row: Int) {
        let desiredRoles: [GameUnitRole] = [.worker, .worker, .scout, .trooper]
        let placementOffsets: [(Int, Int)] = [
            (1, 0),
            (0, 1),
            (-1, 0),
            (0, -1),
            (1, 1),
            (-1, -1)
        ]

        var usedTiles: Set<TileCoordinateKey> = Set(
            unitsByID.values.compactMap { tileCoordinate(for: $0.position) }
                .map { TileCoordinateKey(col: $0.col, row: $0.row) }
        )

        for (roleIndex, role) in desiredRoles.enumerated() {
            let offset = placementOffsets[roleIndex % placementOffsets.count]
            let preferredCol = col + offset.0
            let preferredRow = row + offset.1
            let spawnTile = nearestWalkableTile(aroundCol: preferredCol, row: preferredRow, maxRadius: 4) { candidate in
                !usedTiles.contains(TileCoordinateKey(col: candidate.col, row: candidate.row))
            }

            guard let spawnTile else { continue }
            usedTiles.insert(TileCoordinateKey(col: spawnTile.col, row: spawnTile.row))
            spawnUnit(playerIndex: playerIndex, faction: faction, role: role, col: spawnTile.col, row: spawnTile.row)
        }
    }

    private func seedResourceNodes(spawnByPlayer: [Int: TileCoordinateKey]) {
        var usedTiles = Set(buildingsByID.values.map { TileCoordinateKey(col: $0.col, row: $0.row) })
        for unit in unitsByID.values {
            if let tile = tileCoordinate(for: unit.position) {
                usedTiles.insert(TileCoordinateKey(col: tile.col, row: tile.row))
            }
        }

        var placedAny = false

        for object in map.objects {
            let type: GameResourceType
            switch object.kind {
            case .oreField:
                type = .ore
            case .biomassField:
                type = .biomass
            case .playerStart:
                continue
            }

            let amountDefault = type == .ore ? 700 : 550
            let amount = max(50, object.resourceAmount ?? amountDefault)
            if spawnResource(type: type, aroundCol: object.col, row: object.row, amount: amount, usedTiles: &usedTiles) {
                placedAny = true
            }
        }

        if placedAny {
            return
        }

        for (playerIndex, spawnTile) in spawnByPlayer.sorted(by: { $0.key < $1.key }) {
            let oreOffset = playerIndex % 2 == 0 ? (3, 1) : (-3, 1)
            let bioOffset = playerIndex % 2 == 0 ? (1, -3) : (-1, -3)
            _ = spawnResource(
                type: .ore,
                aroundCol: spawnTile.col + oreOffset.0,
                row: spawnTile.row + oreOffset.1,
                amount: 650,
                usedTiles: &usedTiles
            )
            _ = spawnResource(
                type: .biomass,
                aroundCol: spawnTile.col + bioOffset.0,
                row: spawnTile.row + bioOffset.1,
                amount: 520,
                usedTiles: &usedTiles
            )
        }

        let centerCol = map.width / 2
        let centerRow = map.height / 2
        let contested: [(GameResourceType, Int, Int, Int)] = [
            (.ore, centerCol - 2, centerRow, 900),
            (.ore, centerCol + 2, centerRow, 900),
            (.biomass, centerCol, centerRow - 2, 760),
            (.biomass, centerCol, centerRow + 2, 760)
        ]

        for (type, col, row, amount) in contested {
            _ = spawnResource(type: type, aroundCol: col, row: row, amount: amount, usedTiles: &usedTiles)
        }
    }

    private func spawnResource(
        type: GameResourceType,
        aroundCol col: Int,
        row: Int,
        amount: Int,
        usedTiles: inout Set<TileCoordinateKey>
    ) -> Bool {
        let tile = nearestWalkableTile(aroundCol: col, row: row, maxRadius: 5) { candidate in
            !usedTiles.contains(TileCoordinateKey(col: candidate.col, row: candidate.row))
        }

        guard let tile else { return false }

        let node = GameResourceNode(
            id: nextResourceID,
            type: type,
            amount: amount,
            col: tile.col,
            row: tile.row
        )
        resourcesByID[nextResourceID] = node
        usedTiles.insert(TileCoordinateKey(col: tile.col, row: tile.row))
        nextResourceID += 1
        return true
    }

    private func spawnUnit(
        playerIndex: Int,
        faction: GameFaction,
        role: GameUnitRole,
        col: Int,
        row: Int,
        initialDestination: GameWorldPoint? = nil
    ) {
        let profile = profile(for: role)
        let unit = GameUnit(
            id: nextUnitID,
            ownerPlayerIndex: playerIndex,
            faction: faction,
            role: role,
            health: profile.maxHealth,
            position: worldPoint(col: col, row: row),
            destination: initialDestination,
            attackCooldownTicks: 0,
            cargoType: nil,
            cargoAmount: 0,
            workerTask: nil,
            attackMoveDestination: nil
        )
        unitsByID[nextUnitID] = unit
        nextUnitID += 1
    }

    private func processAttackMoveOneTick() {
        let completionRadiusSquared = 180 * 180

        for unitID in unitsByID.keys.sorted() {
            guard var unit = unitsByID[unitID], let attackMoveDestination = unit.attackMoveDestination else { continue }

            if distanceSquared(unit.position, attackMoveDestination) <= completionRadiusSquared {
                unit.attackMoveDestination = nil
                unit.destination = nil
                unitsByID[unitID] = unit
                continue
            }

            let profile = profile(for: unit.role)
            let scanRangeMilli = max(profile.attackRangeMilli, profile.sightRangeTiles * Self.milliTile)
            if let enemyPoint = nearestEnemyPoint(for: unit, withinMilli: scanRangeMilli) {
                let attackRangeSquared = profile.attackRangeMilli * profile.attackRangeMilli
                if distanceSquared(unit.position, enemyPoint) <= attackRangeSquared {
                    unit.destination = nil
                } else {
                    unit.destination = enemyPoint
                }
            } else if unit.destination == nil {
                unit.destination = attackMoveDestination
            }

            unitsByID[unitID] = unit
        }
    }

    private func moveUnitsOneTick() {
        for unitID in unitsByID.keys.sorted() {
            guard var unit = unitsByID[unitID], let destination = unit.destination else { continue }
            let speed = profile(for: unit.role).moveSpeedMilliPerTick

            let dx = destination.xMilli - unit.position.xMilli
            let dy = destination.yMilli - unit.position.yMilli
            let distance = max(abs(dx), abs(dy))

            if distance <= speed {
                unit.position = destination
                unit.destination = nil
                unitsByID[unitID] = unit
                continue
            }

            let divisor = max(1, distance)
            var stepX = (dx * speed) / divisor
            var stepY = (dy * speed) / divisor

            if stepX == 0, dx != 0 {
                stepX = dx > 0 ? 1 : -1
            }
            if stepY == 0, dy != 0 {
                stepY = dy > 0 ? 1 : -1
            }

            let candidate = GameWorldPoint(
                xMilli: clampX(unit.position.xMilli + stepX),
                yMilli: clampY(unit.position.yMilli + stepY)
            )

            guard let tile = tileCoordinate(for: candidate), map.tileIsWalkable(col: tile.col, row: tile.row) else {
                unit.destination = nil
                unitsByID[unitID] = unit
                continue
            }

            unit.position = candidate
            unitsByID[unitID] = unit
        }
    }

    private func processWorkersOneTick() {
        let gatherDurationTicks = 24
        let gatherAmountPerCycle = 12
        let carryCapacity = 40
        let gatherRangeSquared = 260 * 260
        let dropoffRangeSquared = 320 * 320
        let buildRangeSquared = 280 * 280

        for unitID in unitsByID.keys.sorted() {
            guard var unit = unitsByID[unitID], unit.role == .worker else { continue }
            guard let task = unit.workerTask else { continue }

            switch task {
            case let .harvest(resourceID, phase):
                let maybeResource = resourcesByID[resourceID]

                switch phase {
                case .toResource:
                    guard let resource = maybeResource, resource.amount > 0 else {
                        unit.workerTask = nil
                        unit.destination = nil
                        unitsByID[unitID] = unit
                        continue
                    }

                    let target = worldPoint(col: resource.col, row: resource.row)
                    if unit.destination == nil {
                        unit.destination = target
                    }

                    if distanceSquared(unit.position, target) <= gatherRangeSquared {
                        unit.destination = nil
                        unit.workerTask = .harvest(resourceID: resourceID, phase: .gathering(remainingTicks: gatherDurationTicks))
                    }

                case let .gathering(remainingTicks):
                    guard var resource = maybeResource, resource.amount > 0 else {
                        unit.workerTask = nil
                        unit.destination = nil
                        unitsByID[unitID] = unit
                        continue
                    }

                    if remainingTicks > 1 {
                        unit.workerTask = .harvest(resourceID: resourceID, phase: .gathering(remainingTicks: remainingTicks - 1))
                    } else {
                        let freeCapacity = max(0, carryCapacity - unit.cargoAmount)
                        let minedAmount = min(freeCapacity, min(gatherAmountPerCycle, resource.amount))

                        if minedAmount > 0 {
                            unit.cargoAmount += minedAmount
                            unit.cargoType = resource.type
                            resource.amount -= minedAmount

                            if resource.amount > 0 {
                                resourcesByID[resource.id] = resource
                            } else {
                                resourcesByID.removeValue(forKey: resource.id)
                            }
                        }

                        if unit.cargoAmount > 0, let dropoffTile = nearestDropoffTile(for: unit.ownerPlayerIndex, near: unit.position) {
                            unit.destination = worldPoint(col: dropoffTile.col, row: dropoffTile.row)
                            unit.workerTask = .harvest(resourceID: resourceID, phase: .toDropoff)
                        } else if let remainingResource = resourcesByID[resourceID] {
                            unit.destination = worldPoint(col: remainingResource.col, row: remainingResource.row)
                            unit.workerTask = .harvest(resourceID: resourceID, phase: .toResource)
                        } else {
                            unit.workerTask = nil
                            unit.destination = nil
                        }
                    }

                case .toDropoff:
                    guard unit.cargoAmount > 0 else {
                        if let resource = maybeResource {
                            unit.destination = worldPoint(col: resource.col, row: resource.row)
                            unit.workerTask = .harvest(resourceID: resourceID, phase: .toResource)
                        } else {
                            unit.workerTask = nil
                            unit.destination = nil
                        }
                        unitsByID[unitID] = unit
                        continue
                    }

                    guard let dropoffTile = nearestDropoffTile(for: unit.ownerPlayerIndex, near: unit.position) else {
                        unitsByID[unitID] = unit
                        continue
                    }

                    let dropoffPoint = worldPoint(col: dropoffTile.col, row: dropoffTile.row)
                    if unit.destination == nil {
                        unit.destination = dropoffPoint
                    }

                    if distanceSquared(unit.position, dropoffPoint) <= dropoffRangeSquared {
                        depositCargo(of: &unit)

                        if let resource = resourcesByID[resourceID], resource.amount > 0 {
                            unit.destination = worldPoint(col: resource.col, row: resource.row)
                            unit.workerTask = .harvest(resourceID: resourceID, phase: .toResource)
                        } else {
                            unit.workerTask = nil
                            unit.destination = nil
                        }
                    }
                }

            case let .construct(buildingID, phase):
                guard var building = buildingsByID[buildingID] else {
                    unit.workerTask = nil
                    unit.destination = nil
                    unitsByID[unitID] = unit
                    continue
                }

                if building.isCompleted {
                    unit.workerTask = nil
                    unit.destination = nil
                    unitsByID[unitID] = unit
                    continue
                }

                let sitePoint = worldPoint(col: building.col, row: building.row)

                switch phase {
                case .toSite:
                    if unit.destination == nil {
                        unit.destination = sitePoint
                    }

                    if distanceSquared(unit.position, sitePoint) <= buildRangeSquared {
                        unit.destination = nil
                        unit.workerTask = .construct(buildingID: buildingID, phase: .building)
                    }

                case .building:
                    if distanceSquared(unit.position, sitePoint) > buildRangeSquared {
                        unit.destination = sitePoint
                        unit.workerTask = .construct(buildingID: buildingID, phase: .toSite)
                        unitsByID[unitID] = unit
                        continue
                    }

                    building.constructionRemainingTicks = max(0, building.constructionRemainingTicks - 1)
                    let completedTicks = max(0, building.constructionTotalTicks - building.constructionRemainingTicks)
                    let maxHP = maxHealth(for: building.type)
                    if building.constructionTotalTicks > 0 {
                        building.health = max(1, (maxHP * completedTicks) / building.constructionTotalTicks)
                    }

                    if building.constructionRemainingTicks == 0 {
                        building.isCompleted = true
                        building.health = maxHP
                        unit.workerTask = nil
                        unit.destination = nil
                    }

                    buildingsByID[buildingID] = building
                }
            }

            unitsByID[unitID] = unit
        }
    }

    private func processProductionQueuesOneTick() {
        let buildingIDs = buildingsByID.keys.sorted()

        for buildingID in buildingIDs {
            guard var building = buildingsByID[buildingID], building.isCompleted, !building.queue.isEmpty else { continue }

            var first = building.queue[0]
            if first.remainingTicks > 0 {
                first.remainingTicks -= 1
                building.queue[0] = first
                buildingsByID[buildingID] = building
                continue
            }

            guard canProduce(unitRole: first.role, in: building.type) else {
                building.queue.removeFirst()
                buildingsByID[buildingID] = building
                continue
            }

            let spawnTile = nearestWalkableTile(aroundCol: building.col, row: building.row, maxRadius: 3) { candidate in
                !self.tileOccupiedByBuildingOrResource(col: candidate.col, row: candidate.row)
            }

            guard let spawnTile else {
                buildingsByID[buildingID] = building
                continue
            }

            var rallyDestination: GameWorldPoint?
            if let rallyCol = building.rallyCol, let rallyRow = building.rallyRow, map.isInBounds(col: rallyCol, row: rallyRow) {
                let rallyTile = nearestWalkableTile(aroundCol: rallyCol, row: rallyRow, maxRadius: 1)
                    ?? TileCoordinateKey(col: rallyCol, row: rallyRow)
                rallyDestination = worldPoint(col: rallyTile.col, row: rallyTile.row)
            }

            spawnUnit(
                playerIndex: building.ownerPlayerIndex,
                faction: building.faction,
                role: first.role,
                col: spawnTile.col,
                row: spawnTile.row,
                initialDestination: rallyDestination
            )
            building.queue.removeFirst()
            buildingsByID[buildingID] = building
        }
    }

    private func depositCargo(of unit: inout GameUnit) {
        guard unit.cargoAmount > 0, let cargoType = unit.cargoType else { return }
        guard var player = playerStateByIndex[unit.ownerPlayerIndex] else {
            unit.cargoAmount = 0
            unit.cargoType = nil
            return
        }

        switch cargoType {
        case .ore:
            player.ore += unit.cargoAmount
        case .biomass:
            player.biomass += unit.cargoAmount
        }

        playerStateByIndex[unit.ownerPlayerIndex] = player
        unit.cargoAmount = 0
        unit.cargoType = nil
    }

    private func resolveCombatOneTick() {
        var pendingUnitDamage: [Int: Int] = [:]
        var pendingBuildingDamage: [Int: Int] = [:]

        for unitID in unitsByID.keys.sorted() {
            guard var attacker = unitsByID[unitID] else { continue }

            if attacker.attackCooldownTicks > 0 {
                attacker.attackCooldownTicks -= 1
                unitsByID[unitID] = attacker
            }

            if attacker.health <= 0 || attacker.attackCooldownTicks > 0 {
                continue
            }

            let attackerProfile = profile(for: attacker.role)
            guard let target = nearestEnemyTarget(for: attacker, rangeMilli: attackerProfile.attackRangeMilli) else { continue }

            switch target {
            case let .unit(targetID):
                pendingUnitDamage[targetID, default: 0] += attackerProfile.attackDamage
            case let .building(targetID):
                pendingBuildingDamage[targetID, default: 0] += attackerProfile.attackDamage
            }
            attacker.attackCooldownTicks = attackerProfile.attackCooldownTicks
            unitsByID[unitID] = attacker
        }

        for (targetID, damage) in pendingUnitDamage {
            guard var target = unitsByID[targetID] else { continue }
            target.health -= damage
            unitsByID[targetID] = target
        }

        var destroyedBuildings: [Int] = []
        for (targetID, damage) in pendingBuildingDamage {
            guard var target = buildingsByID[targetID] else { continue }
            target.health -= damage
            if target.health <= 0 {
                destroyedBuildings.append(targetID)
            }
            buildingsByID[targetID] = target
        }

        for (unitID, unit) in unitsByID where unit.health <= 0 {
            unitsByID.removeValue(forKey: unitID)
        }

        for buildingID in destroyedBuildings {
            guard let building = buildingsByID.removeValue(forKey: buildingID) else { continue }
            if building.type == .commandHub, let fallback = fallbackDropoffByPlayer[building.ownerPlayerIndex], fallback.col == building.col, fallback.row == building.row {
                fallbackDropoffByPlayer[building.ownerPlayerIndex] = nil
            }
        }
    }

    private func nearestEnemyTarget(for attacker: GameUnit, rangeMilli: Int) -> CombatTarget? {
        let rangeSquared = rangeMilli * rangeMilli
        var best: (distanceSquared: Int, kindPriority: Int, id: Int, target: CombatTarget)?

        for candidate in unitsByID.values where candidate.ownerPlayerIndex != attacker.ownerPlayerIndex {
            let dx = candidate.position.xMilli - attacker.position.xMilli
            let dy = candidate.position.yMilli - attacker.position.yMilli
            let distanceSquared = (dx * dx) + (dy * dy)

            guard distanceSquared <= rangeSquared else { continue }

            let candidateScore = (distanceSquared: distanceSquared, kindPriority: 0, id: candidate.id, target: CombatTarget.unit(candidate.id))
            if let currentBest = best {
                if candidateScore.distanceSquared < currentBest.distanceSquared
                    || (candidateScore.distanceSquared == currentBest.distanceSquared && candidateScore.kindPriority < currentBest.kindPriority)
                    || (candidateScore.distanceSquared == currentBest.distanceSquared && candidateScore.kindPriority == currentBest.kindPriority && candidateScore.id < currentBest.id)
                {
                    best = candidateScore
                }
            } else {
                best = candidateScore
            }
        }

        for building in buildingsByID.values where building.ownerPlayerIndex != attacker.ownerPlayerIndex {
            let center = worldPoint(col: building.col, row: building.row)
            let dx = center.xMilli - attacker.position.xMilli
            let dy = center.yMilli - attacker.position.yMilli
            let distanceSquared = (dx * dx) + (dy * dy)

            guard distanceSquared <= rangeSquared else { continue }

            let candidateScore = (distanceSquared: distanceSquared, kindPriority: 1, id: building.id, target: CombatTarget.building(building.id))
            if let currentBest = best {
                if candidateScore.distanceSquared < currentBest.distanceSquared
                    || (candidateScore.distanceSquared == currentBest.distanceSquared && candidateScore.kindPriority < currentBest.kindPriority)
                    || (candidateScore.distanceSquared == currentBest.distanceSquared && candidateScore.kindPriority == currentBest.kindPriority && candidateScore.id < currentBest.id)
                {
                    best = candidateScore
                }
            } else {
                best = candidateScore
            }
        }

        return best?.target
    }

    private func nearestEnemyPoint(for attacker: GameUnit, withinMilli rangeMilli: Int) -> GameWorldPoint? {
        let rangeSquared = rangeMilli * rangeMilli
        var best: (distanceSquared: Int, id: Int, point: GameWorldPoint)?

        for candidate in unitsByID.values where candidate.ownerPlayerIndex != attacker.ownerPlayerIndex {
            let dx = candidate.position.xMilli - attacker.position.xMilli
            let dy = candidate.position.yMilli - attacker.position.yMilli
            let distanceSquared = (dx * dx) + (dy * dy)

            guard distanceSquared <= rangeSquared else { continue }
            let candidateScore = (distanceSquared: distanceSquared, id: candidate.id, point: candidate.position)

            if let currentBest = best {
                if candidateScore.distanceSquared < currentBest.distanceSquared
                    || (candidateScore.distanceSquared == currentBest.distanceSquared && candidateScore.id < currentBest.id)
                {
                    best = candidateScore
                }
            } else {
                best = candidateScore
            }
        }

        for building in buildingsByID.values where building.ownerPlayerIndex != attacker.ownerPlayerIndex {
            let point = worldPoint(col: building.col, row: building.row)
            let dx = point.xMilli - attacker.position.xMilli
            let dy = point.yMilli - attacker.position.yMilli
            let distanceSquared = (dx * dx) + (dy * dy)

            guard distanceSquared <= rangeSquared else { continue }
            let candidateScore = (distanceSquared: distanceSquared, id: building.id, point: point)

            if let currentBest = best {
                if candidateScore.distanceSquared < currentBest.distanceSquared
                    || (candidateScore.distanceSquared == currentBest.distanceSquared && candidateScore.id < currentBest.id)
                {
                    best = candidateScore
                }
            } else {
                best = candidateScore
            }
        }

        return best?.point
    }

    private func runAIOneTick() {
        let interval = 20
        guard tickValue % interval == 0 else { return }

        let aiPlayers = playerStateByIndex.keys.sorted().filter { $0 != localPlayerIndex }
        for aiPlayer in aiPlayers {
            runAI(for: aiPlayer)
        }
    }

    private func runAI(for playerIndex: Int) {
        assignIdleWorkersToHarvest(for: playerIndex)
        ensureProductionBuilding(for: playerIndex)
        enqueueAIProduction(for: playerIndex)
        issueAIAttackOrders(for: playerIndex)
    }

    private func assignIdleWorkersToHarvest(for playerIndex: Int) {
        let workers = unitsByID.values
            .filter { $0.ownerPlayerIndex == playerIndex && $0.role == .worker && $0.workerTask == nil }
            .sorted { $0.id < $1.id }

        let availableResources = resourcesByID.values
            .filter { $0.amount > 0 }
            .sorted { lhs, rhs in
                if lhs.type == rhs.type {
                    return lhs.id < rhs.id
                }
                return lhs.type.rawValue < rhs.type.rawValue
            }

        guard !availableResources.isEmpty else { return }

        for worker in workers {
            var bestResource: (id: Int, distance: Int)?
            for resource in availableResources {
                let resourcePoint = worldPoint(col: resource.col, row: resource.row)
                let distance = distanceSquared(worker.position, resourcePoint)
                if let currentBest = bestResource {
                    if distance < currentBest.distance || (distance == currentBest.distance && resource.id < currentBest.id) {
                        bestResource = (id: resource.id, distance: distance)
                    }
                } else {
                    bestResource = (id: resource.id, distance: distance)
                }
            }

            if let bestResource {
                _ = issueHarvest(unitIDs: [worker.id], resourceID: bestResource.id, issuingPlayerIndex: playerIndex)
            }
        }
    }

    private func ensureProductionBuilding(for playerIndex: Int) {
        let playerFaction = faction(for: playerIndex)
        let desiredType: GameBuildingType = playerFaction == .human ? .barracks : .xenoHatch

        let hasBuilding = buildingsByID.values.contains {
            $0.ownerPlayerIndex == playerIndex && $0.type == desiredType
        }
        if hasBuilding {
            return
        }

        let workers = unitsByID.values
            .filter { $0.ownerPlayerIndex == playerIndex && $0.role == .worker }
            .sorted { $0.id < $1.id }
        guard let worker = workers.first else { return }

        let anchor = buildingsByID.values
            .filter { $0.ownerPlayerIndex == playerIndex && $0.type == .commandHub }
            .sorted { $0.id < $1.id }
            .first

        let anchorTile: TileCoordinateKey
        if let anchor {
            anchorTile = TileCoordinateKey(col: anchor.col, row: anchor.row)
        } else if let workerTile = tileCoordinate(for: worker.position) {
            anchorTile = TileCoordinateKey(col: workerTile.col, row: workerTile.row)
        } else {
            anchorTile = TileCoordinateKey(col: map.width / 2, row: map.height / 2)
        }

        let buildOffsets: [(Int, Int)] = [(2, 0), (0, 2), (-2, 0), (0, -2), (3, 1), (-3, -1)]
        for offset in buildOffsets {
            let targetCol = anchorTile.col + offset.0
            let targetRow = anchorTile.row + offset.1
            if issueBuild(
                unitIDs: [worker.id],
                buildingType: desiredType,
                targetCol: targetCol,
                targetRow: targetRow,
                issuingPlayerIndex: playerIndex
            ) {
                return
            }
        }
    }

    private func enqueueAIProduction(for playerIndex: Int) {
        let playerFaction = faction(for: playerIndex)
        let productionType: GameBuildingType = playerFaction == .human ? .barracks : .xenoHatch

        let productionBuildings = buildingsByID.values
            .filter { $0.ownerPlayerIndex == playerIndex && $0.type == productionType && $0.isCompleted }
            .sorted { $0.id < $1.id }

        guard !productionBuildings.isEmpty else { return }

        if let target = primaryAttackTargetTile(for: playerIndex) {
            let ids = productionBuildings.map(\.id)
            _ = issueSetRally(buildingIDs: ids, targetCol: target.col, targetRow: target.row, issuingPlayerIndex: playerIndex)
        }

        for building in productionBuildings where building.queue.count < 2 {
            let role: GameUnitRole = (tickValue + building.id) % 2 == 0 ? .trooper : .scout
            _ = enqueueProduction(buildingIDs: [building.id], unitRole: role, issuingPlayerIndex: playerIndex)
        }
    }

    private func issueAIAttackOrders(for playerIndex: Int) {
        guard let target = primaryAttackTargetTile(for: playerIndex) else { return }

        let assaultUnits = unitsByID.values
            .filter {
                $0.ownerPlayerIndex == playerIndex
                    && ($0.role == .scout || $0.role == .trooper)
                    && $0.destination == nil
            }
            .sorted { $0.id < $1.id }

        guard !assaultUnits.isEmpty else { return }
        _ = issueMove(
            unitIDs: assaultUnits.map(\.id),
            targetCol: target.col,
            targetRow: target.row,
            issuingPlayerIndex: playerIndex
        )
    }

    private func primaryAttackTargetTile(for playerIndex: Int) -> TileCoordinateKey? {
        let enemyBuildings = buildingsByID.values
            .filter { $0.ownerPlayerIndex != playerIndex }
            .sorted { lhs, rhs in
                if lhs.type == rhs.type {
                    return lhs.id < rhs.id
                }
                if lhs.type == .commandHub {
                    return true
                }
                if rhs.type == .commandHub {
                    return false
                }
                return lhs.id < rhs.id
            }

        if let firstEnemyBuilding = enemyBuildings.first {
            return TileCoordinateKey(col: firstEnemyBuilding.col, row: firstEnemyBuilding.row)
        }

        let enemyUnits = unitsByID.values
            .filter { $0.ownerPlayerIndex != playerIndex }
            .sorted { $0.id < $1.id }

        if let firstEnemyUnit = enemyUnits.first, let tile = tileCoordinate(for: firstEnemyUnit.position) {
            return TileCoordinateKey(col: tile.col, row: tile.row)
        }

        return nil
    }

    private func updatePlayerProgressionOneTick() {
        let players = playerStateByIndex.keys.sorted()

        for playerIndex in players {
            guard var player = playerStateByIndex[playerIndex] else { continue }

            switch player.techLevel {
            case 1:
                let oreCost = 120
                let biomassCost = 80
                if player.ore >= oreCost, player.biomass >= biomassCost {
                    player.ore -= oreCost
                    player.biomass -= biomassCost
                    player.techLevel = 2
                    player.techProgress = 0
                } else {
                    player.techProgress = progressPercent(ore: player.ore, biomass: player.biomass, oreGoal: oreCost, biomassGoal: biomassCost)
                }
            case 2:
                let oreCost = 260
                let biomassCost = 180
                if player.ore >= oreCost, player.biomass >= biomassCost {
                    player.ore -= oreCost
                    player.biomass -= biomassCost
                    player.techLevel = 3
                    player.techProgress = 0
                } else {
                    player.techProgress = progressPercent(ore: player.ore, biomass: player.biomass, oreGoal: oreCost, biomassGoal: biomassCost)
                }
            default:
                player.techProgress = 100
            }

            playerStateByIndex[playerIndex] = player
        }

        updateSupplyState()
    }

    private func progressPercent(ore: Int, biomass: Int, oreGoal: Int, biomassGoal: Int) -> Int {
        let orePct = min(100, (ore * 100) / max(1, oreGoal))
        let bioPct = min(100, (biomass * 100) / max(1, biomassGoal))
        return (orePct + bioPct) / 2
    }

    private func updateSupplyState() {
        for playerIndex in playerStateByIndex.keys.sorted() {
            guard var player = playerStateByIndex[playerIndex] else { continue }
            player.supplyUsed = unitsByID.values.filter { $0.ownerPlayerIndex == playerIndex }.count
            player.supplyCap = 10 + max(0, player.techLevel - 1) * 8
            playerStateByIndex[playerIndex] = player
        }
    }

    private func queuedUnitCount(for playerIndex: Int) -> Int {
        buildingsByID.values
            .filter { $0.ownerPlayerIndex == playerIndex }
            .reduce(0) { partial, building in
                partial + building.queue.count
            }
    }

    private func canProduce(unitRole: GameUnitRole, in buildingType: GameBuildingType) -> Bool {
        switch buildingType {
        case .barracks, .xenoHatch:
            return unitRole == .scout || unitRole == .trooper
        case .commandHub:
            return false
        }
    }

    private func unitCost(for role: GameUnitRole) -> GameResourceCost {
        switch role {
        case .worker:
            return GameResourceCost(ore: 50, biomass: 20)
        case .scout:
            return GameResourceCost(ore: 70, biomass: 35)
        case .trooper:
            return GameResourceCost(ore: 95, biomass: 55)
        }
    }

    private func productionTicks(for role: GameUnitRole) -> Int {
        switch role {
        case .worker:
            return 100
        case .scout:
            return 110
        case .trooper:
            return 130
        }
    }

    private func buildCost(for buildingType: GameBuildingType) -> GameResourceCost {
        switch buildingType {
        case .commandHub:
            return GameResourceCost(ore: 0, biomass: 0)
        case .barracks:
            return GameResourceCost(ore: 140, biomass: 80)
        case .xenoHatch:
            return GameResourceCost(ore: 110, biomass: 110)
        }
    }

    private func constructionTicks(for buildingType: GameBuildingType) -> Int {
        switch buildingType {
        case .commandHub:
            return 0
        case .barracks:
            return 240
        case .xenoHatch:
            return 220
        }
    }

    private func maxHealth(for buildingType: GameBuildingType) -> Int {
        switch buildingType {
        case .commandHub:
            return 350
        case .barracks:
            return 240
        case .xenoHatch:
            return 220
        }
    }

    private func rebuildFogOfWar() {
        fogVisible = Array(repeating: false, count: fogVisible.count)

        let localUnits = unitsByID.values.filter { $0.ownerPlayerIndex == localPlayerIndex }
        for unit in localUnits {
            guard let centerTile = tileCoordinate(for: unit.position) else { continue }
            revealCircle(centerCol: centerTile.col, centerRow: centerTile.row, radiusTiles: profile(for: unit.role).sightRangeTiles)
        }

        let localBuildings = buildingsByID.values.filter { $0.ownerPlayerIndex == localPlayerIndex }
        for building in localBuildings {
            revealCircle(centerCol: building.col, centerRow: building.row, radiusTiles: 7)
        }
    }

    private func revealCircle(centerCol: Int, centerRow: Int, radiusTiles: Int) {
        let minCol = max(0, centerCol - radiusTiles)
        let maxCol = min(map.width - 1, centerCol + radiusTiles)
        let minRow = max(0, centerRow - radiusTiles)
        let maxRow = min(map.height - 1, centerRow + radiusTiles)

        for row in minRow ... maxRow {
            for col in minCol ... maxCol {
                let dx = col - centerCol
                let dy = row - centerRow
                guard (dx * dx) + (dy * dy) <= radiusTiles * radiusTiles else { continue }
                guard let index = map.tileIndex(col: col, row: row), fogVisible.indices.contains(index) else { continue }

                fogVisible[index] = true
                fogExplored[index] = true
            }
        }
    }

    private func nearestDropoffTile(for playerIndex: Int, near position: GameWorldPoint) -> TileCoordinateKey? {
        let dropoffs = buildingsByID.values.filter { $0.ownerPlayerIndex == playerIndex && $0.type == .commandHub }
        if !dropoffs.isEmpty {
            let nearest = dropoffs.min { lhs, rhs in
                let lhsPoint = worldPoint(col: lhs.col, row: lhs.row)
                let rhsPoint = worldPoint(col: rhs.col, row: rhs.row)
                return distanceSquared(position, lhsPoint) < distanceSquared(position, rhsPoint)
            }
            if let nearest {
                return TileCoordinateKey(col: nearest.col, row: nearest.row)
            }
        }

        return fallbackDropoffByPlayer[playerIndex]
    }

    private func tileOccupiedByBuildingOrResource(col: Int, row: Int) -> Bool {
        let occupiedByBuilding = buildingsByID.values.contains { $0.col == col && $0.row == row }
        if occupiedByBuilding {
            return true
        }

        let occupiedByResource = resourcesByID.values.contains { $0.col == col && $0.row == row }
        return occupiedByResource
    }

    private func nearestWalkableTile(
        aroundCol col: Int,
        row: Int,
        maxRadius: Int,
        predicate: ((col: Int, row: Int)) -> Bool = { _ in true }
    ) -> TileCoordinateKey? {
        if map.isInBounds(col: col, row: row), map.tileIsWalkable(col: col, row: row), predicate((col, row)) {
            return TileCoordinateKey(col: col, row: row)
        }

        guard maxRadius > 0 else { return nil }

        for radius in 1 ... maxRadius {
            let minCol = max(0, col - radius)
            let maxCol = min(map.width - 1, col + radius)
            let minRow = max(0, row - radius)
            let maxRow = min(map.height - 1, row + radius)

            for scanRow in minRow ... maxRow {
                for scanCol in minCol ... maxCol {
                    if abs(scanCol - col) != radius, abs(scanRow - row) != radius {
                        continue
                    }
                    guard map.tileIsWalkable(col: scanCol, row: scanRow), predicate((scanCol, scanRow)) else { continue }
                    return TileCoordinateKey(col: scanCol, row: scanRow)
                }
            }
        }

        return nil
    }

    private func profile(for role: GameUnitRole) -> GameUnitProfile {
        switch role {
        case .worker:
            return GameUnitProfile(
                maxHealth: 40,
                moveSpeedMilliPerTick: 68,
                sightRangeTiles: 5,
                attackRangeMilli: 700,
                attackDamage: 2,
                attackCooldownTicks: 14
            )
        case .scout:
            return GameUnitProfile(
                maxHealth: 32,
                moveSpeedMilliPerTick: 108,
                sightRangeTiles: 8,
                attackRangeMilli: 1_400,
                attackDamage: 2,
                attackCooldownTicks: 10
            )
        case .trooper:
            return GameUnitProfile(
                maxHealth: 58,
                moveSpeedMilliPerTick: 82,
                sightRangeTiles: 6,
                attackRangeMilli: 1_800,
                attackDamage: 7,
                attackCooldownTicks: 16
            )
        }
    }

    private func distanceSquared(_ a: GameWorldPoint, _ b: GameWorldPoint) -> Int {
        let dx = b.xMilli - a.xMilli
        let dy = b.yMilli - a.yMilli
        return (dx * dx) + (dy * dy)
    }

    private func worldPoint(col: Int, row: Int) -> GameWorldPoint {
        GameWorldPoint(
            xMilli: (col * Self.milliTile) + (Self.milliTile / 2),
            yMilli: ((map.height - 1 - row) * Self.milliTile) + (Self.milliTile / 2)
        )
    }

    private func tileCoordinate(for worldPoint: GameWorldPoint) -> (col: Int, row: Int)? {
        let col = worldPoint.xMilli / Self.milliTile
        let rowFromBottom = worldPoint.yMilli / Self.milliTile
        let row = map.height - 1 - rowFromBottom

        guard map.isInBounds(col: col, row: row) else { return nil }
        return (col, row)
    }

    private func clampX(_ value: Int) -> Int {
        let minValue = 0
        let maxValue = max(0, map.width * Self.milliTile - 1)
        return min(max(value, minValue), maxValue)
    }

    private func clampY(_ value: Int) -> Int {
        let minValue = 0
        let maxValue = max(0, map.height * Self.milliTile - 1)
        return min(max(value, minValue), maxValue)
    }
}
