import Foundation

enum TankArenaBotState: String, Codable, Equatable {
    case patrol, engage, retreat, ambush, pursue, collectPickup, capture, defend
}

struct TankArenaBotMemory {
    var knownObjectives: [Int: TankArenaPillboxState] = [:]
    var objectiveID: Int?
    var objectiveCooldownUntil = 0
    var sightedGun: Int?
    var gunReactionUntil = 0
    var assaultStarted = 0
    var commitToRouteUntil = 0
    var localAnchor: TankArenaVector2?
    var localSince = 0
    var drivingAnchor: TankArenaVector2?
    var drivingSince = 0
    var state: TankArenaBotState = .patrol
    var stateEntryTick = 0
    var targetPlayerIndex: Int?
    var lastKnownEnemyPositions: [Int: TankArenaVector2] = [:]
    var lastKnownEnemyTicks: [Int: Int] = [:]
    var reactionUntil = 0
    var repair: TankArenaPickupState?
    var repairUntil = 0
    var withdrawalUntil = 0
    var reassessAfter = 0
    var threat: TankArenaVector2?
    var maneuver: TankArenaVector2?
    var maneuverUntil = 0
    var warnedStrike: Int?
    var evadeAfter = 0
    var lastMine: TankArenaVector2?

    var patrolPoints: [TankArenaVector2] = []
    var patrolWaypointIndex = 0
    var currentPath: TankArenaPath?
    var pathWaypointIndex = 0
    var progress: TankArenaBotProgress?
    var retryTick = 0
    var rejectedPoint: TankArenaVector2?
    var rejectedUntil = 0
    var escape: TankArenaVector2?
    var escapeUntil = 0
    var recoveryCount = 0
    var occupied: [TankArenaVector2] = []

    mutating func enter(_ next: TankArenaBotState, at tick: Int) {
        guard state != next else { return }
        state = next
        stateEntryTick = tick
        currentPath = nil
        progress = nil
        if next != .pursue {
            maneuver = nil
            maneuverUntil = 0
        }
    }

    func avoids(_ point: TankArenaVector2, tick: Int) -> Bool {
        guard tick < rejectedUntil, let rejectedPoint else { return false }
        return (point - rejectedPoint).lengthSquared < 1
    }
}

enum TankArenaBotAI {
    static func computeBotInput(
        botTank tank: TankArenaTankState,
        memory: inout TankArenaBotMemory,
        allTanks: [Int: TankArenaTankState],
        pickups: [TankArenaPickupState],
        observedObjectives: [TankArenaPillboxState] = [],
        warnings: [TankArenaArtilleryStrikeState] = [],
        repairTileVisible: Bool? = nil,
        middlePatrol: Int = 2,
        terrain: [TankArenaTileType],
        arenaWidth: Int, arenaHeight: Int,
        tick: Int, visionRange: Double,
        config: TankArenaV1Config,
        hasLineOfSight: (TankArenaVector2, TankArenaVector2) -> Bool,
        findPath: (TankArenaVector2, TankArenaVector2) -> TankArenaPath?,
        rng: inout UInt64
    ) -> TankArenaInputState {
        let field = TankArenaBotField(terrain: terrain, width: arenaWidth, height: arenaHeight,
                                     radius: TankArenaCollision.hullRadius(for: tank.tankClass))
        let visible = findVisibleEnemies(botTank: tank, allTanks: allTanks, visionRange: visionRange,
                                         hasLineOfSight: hasLineOfSight)
        let origin = tank.position
        let delay = Int(ceil(config.bots.reactionDelaySeconds * Double(config.physics.ticksPerSecond)))
        let hp = Double(tank.health) / Double(max(1, tank.maxHealth))
        let previous = memory.state
        let enemy = preferredEnemy(for: tank, among: visible, current: memory.targetPlayerIndex)
        let gun = observedObjectives.filter { $0.health > 0 && $0.ownerPlayerIndex != tank.playerIndex }
            .min { ($0.position - origin).lengthSquared < ($1.position - origin).lengthSquared }
        if gun?.id != memory.sightedGun {
            memory.sightedGun = gun?.id
            memory.gunReactionUntil = tick + delay
        }
        memory.occupied = visible.map(\.position)
        for id in memory.lastKnownEnemyTicks.keys where tick - (memory.lastKnownEnemyTicks[id] ?? 0) > config.physics.ghostMaxAgeTicks {
            memory.lastKnownEnemyPositions[id] = nil
            memory.lastKnownEnemyTicks[id] = nil
        }
        for rival in visible {
            memory.lastKnownEnemyPositions[rival.playerIndex] = rival.position
            memory.lastKnownEnemyTicks[rival.playerIndex] = tick
        }
        if let enemy {
            if tank.tankClass == .light, enemy.playerIndex != memory.targetPlayerIndex, previous == .engage {
                memory.maneuver = nil
                memory.maneuverUntil = 0
            }
            if enemy.playerIndex != memory.targetPlayerIndex || (previous != .engage && previous != .retreat) {
                memory.reactionUntil = tick + delay
            }
            memory.targetPlayerIndex = enemy.playerIndex
        }
        for objective in observedObjectives { memory.knownObjectives[objective.id] = objective }
        if let repair = memory.repair, tick >= memory.repairUntil ||
            ((repairTileVisible ?? hasLineOfSight(origin, repair.position)) &&
                !pickups.contains { $0.id == repair.id && $0.isActive && $0.type == .health }) {
            memory.repair = nil
        }
        if let repair = pickups.filter({ $0.type == .health && $0.isActive }).min(by: {
            ($0.position - origin).lengthSquared < ($1.position - origin).lengthSquared
        }) {
            memory.repair = repair
            memory.repairUntil = tick + 900
        }
        if memory.patrolPoints.isEmpty {
            // A fast Scout can try a new crossing after losing a duel.
            // Preserve the shorter approach for the slower armored hulls.
            let attempts = tank.tankClass == .light ? tank.deaths : 0
            memory.patrolPoints = field.patrol(from: origin, player: tank.playerIndex,
                                               middlePatrol: middlePatrol, deaths: attempts)
        }
        let warning = warnings.filter {
            (origin - $0.targetPosition).length <= $0.radiusTiles + 0.35 &&
                tank.invulnerabilityTicksRemaining <= $0.delayTicksRemaining
        }.min { $0.delayTicksRemaining < $1.delayTicksRemaining }
        if memory.warnedStrike != warning?.id {
            memory.warnedStrike = warning?.id
            memory.evadeAfter = tick + delay
        }
        if let warning, tick >= memory.evadeAfter,
           var order = evade(tank, strike: warning, field: field, occupied: memory.occupied) {
            memory.progress = nil
            memory.currentPath = nil
            if let enemy, tick >= memory.reactionUntil {
                order.aim = (enemy.position - origin).normalized()
                order.firing = enemy.invulnerabilityTicksRemaining == 0 && field.openShot(origin, enemy.position)
            }
            return order
        }
        // A supply case can disappear in fog partway through a turn. If
        // repeatedly changing goals keeps us on the same little patch, leave
        // the case and pick a different road. A defense is intentional.
        if enemy != nil || previous == .defend || memory.localAnchor.map({ ($0 - origin).lengthSquared > 25 }) != false {
            memory.localAnchor = origin
            memory.localSince = tick
        } else if tick - memory.localSince > 900 {
            memory.commitToRouteUntil = tick + 480
            memory.objectiveCooldownUntil = tick + 480
            memory.objectiveID = nil
            memory.patrolWaypointIndex += 1
            memory.currentPath = nil
            memory.localSince = tick
        }
        let pickup = preferredPickup(for: tank, pickups: pickups, visible: visible, gun: gun,
                                     memory: memory, tick: tick, config: config)
        let lastSeen = memory.targetPlayerIndex.flatMap { memory.lastKnownEnemyPositions[$0] }
        let threat = enemy?.position ?? gun?.position
        let losing = hp < 0.30 || (visible.count > 1 && hp < 0.75)
        if losing, let threat, tick >= memory.reassessAfter {
            memory.threat = threat
            memory.withdrawalUntil = tick + 270
            memory.reassessAfter = tick + 630
            memory.objectiveCooldownUntil = tick + 600
            memory.objectiveID = nil
            memory.enter(.retreat, at: tick)
        }
        if memory.state == .retreat, hp < 0.60, tick < memory.withdrawalUntil,
           let source = threat ?? memory.threat {
            if memory.maneuver == nil || memory.maneuver.map({ memory.avoids($0, tick: tick) }) == true {
                memory.maneuver = field.shelter(from: origin, threat: source, range: config.pillbox.rangeTiles)
            }
            let supply = pickup.flatMap { $0.type == .health || $0.type == .shield ? $0.position : nil }
            if let goal = supply ?? memory.maneuver, (goal - origin).lengthSquared > 0.49,
               !memory.avoids(goal, tick: tick) {
                var input = drive(tank, to: goal, memory: &memory, field: field, tick: tick,
                                  findPath: findPath, backUp: true)
                input.aim = (source - origin).normalized()
                if let enemy, tick >= memory.reactionUntil {
                    input.firing = enemy.invulnerabilityTicksRemaining == 0 && field.openShot(origin, enemy.position)
                    useEquipment(&input, tank: tank, enemy: enemy, memory: &memory, field: field, config: config)
                }
                return input
            }
            memory.withdrawalUntil = tick
        }
        if memory.state == .retreat, enemy == nil { memory.enter(.ambush, at: tick) }
        if memory.state == .ambush, tick - memory.stateEntryTick < 75, enemy == nil, let threat = memory.threat {
            var wait = TankArenaInputState.idle
            wait.aim = (threat - origin).normalized()
            return wait
        }
        memory.threat = nil
        if let enemy {
            memory.enter(.engage, at: tick)
            return engage(tank, enemy: enemy, pickup: pickup, objectives: observedObjectives,
                          memory: &memory, field: field, tick: tick, config: config, findPath: findPath, rng: &rng)
        }
        if let lastSeen, (lastSeen - origin).lengthSquared > 1.44, !memory.avoids(lastSeen, tick: tick) {
            let scan = tank.tankClass == .medium && previous == .engage && tank.abilityCooldownTicksRemaining == 0
                && tick >= memory.reactionUntil
            memory.enter(.pursue, at: tick)
            let goal = memory.maneuverUntil > tick ? memory.maneuver ?? lastSeen : lastSeen
            var input = drive(tank, to: goal, memory: &memory, field: field, tick: tick, findPath: findPath)
            input.abilityActivated = scan
            input.aim = (lastSeen - origin).normalized()
            return input
        }
        memory.targetPlayerIndex = nil

        if let id = memory.objectiveID, let objective = memory.knownObjectives[id],
           objective.ownerPlayerIndex == tank.playerIndex {
            memory.enter(.defend, at: tick)
            let holding = config.rules.turretDefenseSeconds != nil
            let elapsed = tick - memory.stateEntryTick
            let limit = (Int(config.pillbox.respawnDelaySeconds) + (config.rules.turretDefenseSeconds ?? 0) + 20) * 30
            if holding ? objective.defense?.status != .secured && elapsed < limit : elapsed < 90 {
                return defend(tank, objective: objective, holding: holding, memory: &memory, field: field,
                              tick: tick, findPath: findPath)
            }
            memory.objectiveID = nil
            memory.objectiveCooldownUntil = tick + 180
        }
        // A single hit shouldn't send a tank repeatedly back to a repair
        // case while a gun on the road keeps taking the same shot.
        let urgent = hp < 0.45 && pickup?.type == .health && tick >= memory.commitToRouteUntil
        if let pickup, urgent || (tick >= memory.commitToRouteUntil &&
            (gun == nil || pickup.type == .shield || pickup.type == .ammo || (hp < 0.68 && pickup.type == .health))) {
            memory.enter(.collectPickup, at: tick)
            return drive(tank, to: pickup.position, memory: &memory, field: field, tick: tick, findPath: findPath)
        }
        if tick >= memory.objectiveCooldownUntil, hp >= 0.3,
           let objective = gun ?? memory.objectiveID.flatMap({ memory.knownObjectives[$0] }),
           objective.ownerPlayerIndex != tank.playerIndex, objective.health > 0,
           shouldAssault(tank, gun: objective, memory: memory, tick: tick) {
            if objective.id != memory.objectiveID {
                memory.objectiveID = objective.id
                memory.assaultStarted = tick
                memory.maneuver = nil
            }
            memory.enter(.capture, at: tick)
            let seen = observedObjectives.contains { $0.id == objective.id }
            return attackGun(tank, gun: objective, seen: seen, memory: &memory, field: field,
                             tick: tick, config: config, findPath: findPath)
        }
        if memory.objectiveID != nil {
            memory.objectiveID = nil
            memory.objectiveCooldownUntil = tick + 600
            memory.commitToRouteUntil = tick + 420
        }
        memory.enter(.patrol, at: tick)
        guard !memory.patrolPoints.isEmpty else { return .idle }
        for _ in memory.patrolPoints.indices {
            memory.patrolWaypointIndex %= memory.patrolPoints.count
            let target = memory.patrolPoints[memory.patrolWaypointIndex]
            if (target - origin).lengthSquared > 3.24, !memory.avoids(target, tick: tick) {
                var input = drive(tank, to: target, memory: &memory, field: field, tick: tick, findPath: findPath)
                if let gun, hp >= 0.3, tick >= memory.gunReactionUntil, field.openShot(origin, gun.position) {
                    input.aim = (gun.position - origin).normalized()
                    input.firing = true
                    memory.commitToRouteUntil = tick + 270
                    input.abilityActivated = tank.tankClass == .light && tank.reloadTicksRemaining > 60
                        && tank.abilityCooldownTicksRemaining == 0
                }
                return input
            }
            memory.patrolWaypointIndex += 1
        }
        return .idle
    }

    static func findVisibleEnemies(
        botTank: TankArenaTankState,
        allTanks: [Int: TankArenaTankState],
        visionRange: Double,
        hasLineOfSight: (TankArenaVector2, TankArenaVector2) -> Bool
    ) -> [TankArenaTankState] {
        allTanks.values.filter {
            $0.playerIndex != botTank.playerIndex && $0.isAlive &&
                ($0.position - botTank.position).lengthSquared <= visionRange * visionRange &&
                hasLineOfSight(botTank.position, $0.position)
        }.sorted { $0.playerIndex < $1.playerIndex }
    }

    static func nextRandom(_ state: inout UInt64) -> Double {
        state = state &* 2862933555777941757 &+ 3037000493
        return Double(state >> 11) / Double(UInt64.max >> 11)
    }
}
