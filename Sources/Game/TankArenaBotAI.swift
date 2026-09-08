import Foundation

enum TankArenaBotState: String, Codable, Equatable {
    case patrol
    case engage
    case retreat
    case pursue
    case collectPickup
    case capture
    case defend
}

struct TankArenaBotMemory {
    var knownObjectives: [Int: TankArenaPillboxState] = [:]
    var objectiveID: Int?
    var objectiveCooldownUntil: Int = 0
    var state: TankArenaBotState = .patrol
    var targetPlayerIndex: Int?
    var lastKnownEnemyPositions: [Int: TankArenaVector2] = [:]
    var lastKnownEnemyTicks: [Int: Int] = [:]
    var currentPath: TankArenaPath?
    var pathWaypointIndex: Int = 0
    var patrolWaypointIndex: Int = 0
    var stateEntryTick: Int = 0
    var pathRecomputeTick: Int = 0
}

enum TankArenaBotAI {
    private static let pathRecomputeInterval = 30
    private static let pursueTimeoutTicks = 90
    private static let retreatHPThreshold = 0.30
    private static let reengageHPThreshold = 0.60

    static func computeBotInput(
        botTank: TankArenaTankState,
        memory: inout TankArenaBotMemory,
        allTanks: [Int: TankArenaTankState],
        pickups: [TankArenaPickupState],
        observedObjectives: [TankArenaPillboxState] = [],
        terrain: [TankArenaTileType],
        arenaWidth: Int, arenaHeight: Int,
        tick: Int, visionRange: Double,
        config: TankArenaV1Config,
        hasLineOfSight: (TankArenaVector2, TankArenaVector2) -> Bool,
        findPath: (TankArenaVector2, TankArenaVector2) -> TankArenaPath?,
        rng: inout UInt64
    ) -> TankArenaInputState {
        let isHard = config.bots.difficulty == .hard

        let visibleEnemies = findVisibleEnemies(
            botTank: botTank, allTanks: allTanks,
            visionRange: visionRange, hasLineOfSight: hasLineOfSight
        )

        for enemy in visibleEnemies {
            memory.lastKnownEnemyPositions[enemy.playerIndex] = enemy.position
            memory.lastKnownEnemyTicks[enemy.playerIndex] = tick
        }

        let hpRatio = Double(botTank.health) / Double(max(1, botTank.maxHealth))
        let closestEnemy = visibleEnemies.min(by: {
            ($0.position - botTank.position).lengthSquared < ($1.position - botTank.position).lengthSquared
        })

        // Ownership and health are refreshed only by the simulation's observation filter.
        for objective in observedObjectives { memory.knownObjectives[objective.id] = objective }
        let previousState = memory.state
        updateState(
            memory: &memory, botTank: botTank,
            visibleEnemies: visibleEnemies, closestEnemy: closestEnemy,
            pickups: pickups, hpRatio: hpRatio, tick: tick
        )

        if hpRatio < retreatHPThreshold || visibleEnemies.count >= 2 {
            memory.state = .retreat
            memory.objectiveID = nil
            memory.objectiveCooldownUntil = tick + 180
        } else if memory.state == .patrol, tick >= memory.objectiveCooldownUntil {
            let candidates = memory.knownObjectives.values.sorted {
                let a = ($0.position - botTank.position).lengthSquared
                let b = ($1.position - botTank.position).lengthSquared
                return a == b ? $0.id < $1.id : a < b
            }
            if let objective = candidates.first(where: { $0.ownerPlayerIndex != botTank.playerIndex }) {
                memory.objectiveID = objective.id
                memory.state = .capture
            }
        }

        if memory.state != previousState {
            memory.stateEntryTick = tick
            memory.currentPath = nil
            memory.pathWaypointIndex = 0
        }

        switch memory.state {
        case .capture, .defend:
            guard let id = memory.objectiveID, let objective = memory.knownObjectives[id] else {
                memory.state = .patrol
                return .idle
            }
            if objective.ownerPlayerIndex == botTank.playerIndex, memory.state == .capture {
                memory.state = .defend
                memory.stateEntryTick = tick
                memory.currentPath = nil
            }
            if memory.state == .defend {
                if tick - memory.stateEntryTick >= 90 {
                    memory.state = .patrol
                    memory.objectiveID = nil
                    memory.objectiveCooldownUntil = tick + 180
                    // Rejoin at a useful distance. A waypoint just outside the arrival
                    // radius makes a slow hull pivot twice for only centimetres of travel.
                    let points = patrolWaypoints(terrain: terrain, width: arenaWidth, height: arenaHeight)
                    if let next = points.indices.filter({ (points[$0] - botTank.position).lengthSquared > 36 })
                        .min(by: { (points[$0] - botTank.position).lengthSquared < (points[$1] - botTank.position).lengthSquared }) {
                        memory.patrolWaypointIndex = next
                    }
                    memory.currentPath = nil
                    memory.pathWaypointIndex = 0
                }
                return .idle
            }
            // Capture is by cannon damage, not proximity. Stop at a reachable firing
            // position; never use navigation's direct fallback through blocked terrain.
            let distance = (objective.position - botTank.position).length
            let observed = observedObjectives.contains { $0.id == id }
            if observed, distance <= 7, hasLineOfSight(botTank.position, objective.position) {
                var input = TankArenaInputState.idle
                input.aim = (objective.position - botTank.position).normalized()
                input.firing = objective.health > 0
                return input
            }
            if memory.currentPath == nil || tick - memory.pathRecomputeTick > pathRecomputeInterval {
                let candidates = (0..<16).map { index in
                    let angle = Double(index) * .pi / 8
                    return objective.position + TankArenaVector2(x: cos(angle), y: sin(angle)) * 5
                }.sorted { ($0 - botTank.position).lengthSquared < ($1 - botTank.position).lengthSquared }
                memory.currentPath = nil
                for point in candidates {
                    guard hasLineOfSight(point, objective.position),
                        TankArenaPathfinder.hasHullClearance(from: point, to: point,
                            radius: TankArenaCollision.hullRadius(for: botTank.tankClass),
                            terrain: terrain, width: arenaWidth, height: arenaHeight),
                        let path = findPath(botTank.position, point) else { continue }
                    memory.currentPath = path
                    break
                }
                memory.pathWaypointIndex = 0
                memory.pathRecomputeTick = tick
            }
            guard let destination = memory.currentPath?.waypoints.last else {
                memory.state = .patrol
                memory.objectiveID = nil
                memory.objectiveCooldownUntil = tick + 90
                return .idle
            }
            return navigateToward(botTank: botTank, target: destination, memory: &memory,
                terrain: terrain, arenaWidth: arenaWidth, arenaHeight: arenaHeight,
                tick: tick, firing: false, findPath: findPath, rng: &rng)

        case .patrol:
            return executePatrol(
                botTank: botTank, memory: &memory,
                terrain: terrain, arenaWidth: arenaWidth, arenaHeight: arenaHeight,
                tick: tick, findPath: findPath, rng: &rng
            )

        case .engage:
            var input = executeEngage(
                botTank: botTank, memory: &memory,
                target: closestEnemy, allTanks: allTanks,
                terrain: terrain, arenaWidth: arenaWidth, arenaHeight: arenaHeight,
                tick: tick, hasLineOfSight: hasLineOfSight, findPath: findPath,
                aimErrorDegrees: config.bots.aimErrorDegrees,
                isHard: isHard, rng: &rng
            )
            let reactionTicks = Int(ceil(config.bots.reactionDelaySeconds * Double(config.physics.ticksPerSecond)))
            if tick - memory.stateEntryTick < reactionTicks { input.firing = false }
            return input

        case .retreat:
            return executeRetreat(
                botTank: botTank, memory: &memory,
                pickups: pickups,
                terrain: terrain, arenaWidth: arenaWidth, arenaHeight: arenaHeight,
                tick: tick, findPath: findPath, rng: &rng
            )

        case .pursue:
            return executePursue(
                botTank: botTank, memory: &memory,
                terrain: terrain, arenaWidth: arenaWidth, arenaHeight: arenaHeight,
                tick: tick, findPath: findPath, rng: &rng
            )

        case .collectPickup:
            return executeCollectPickup(
                botTank: botTank, memory: &memory,
                pickups: pickups,
                terrain: terrain, arenaWidth: arenaWidth, arenaHeight: arenaHeight,
                tick: tick, findPath: findPath, rng: &rng
            )
        }
    }

    // MARK: - State Transitions

    private static func updateState(
        memory: inout TankArenaBotMemory,
        botTank: TankArenaTankState,
        visibleEnemies: [TankArenaTankState],
        closestEnemy: TankArenaTankState?,
        pickups: [TankArenaPickupState],
        hpRatio: Double,
        tick: Int
    ) {
        switch memory.state {
        case .capture, .defend:
            if let enemy = closestEnemy {
                memory.targetPlayerIndex = enemy.playerIndex
                memory.state = .engage
            }

        case .patrol:
            if let enemy = closestEnemy {
                memory.targetPlayerIndex = enemy.playerIndex
                memory.state = .engage
            } else if hpRatio < 0.5 {
                let nearbyPickup = pickups.first { p in
                    p.isActive && p.type == .health && (p.position - botTank.position).lengthSquared < 225
                }
                if nearbyPickup != nil {
                    memory.state = .collectPickup
                }
            }

        case .engage:
            if hpRatio < retreatHPThreshold {
                memory.state = .retreat
            } else if visibleEnemies.isEmpty {
                if memory.targetPlayerIndex != nil {
                    memory.state = .pursue
                } else {
                    memory.state = .patrol
                }
            } else if let enemy = closestEnemy {
                memory.targetPlayerIndex = enemy.playerIndex
            }

        case .retreat:
            if hpRatio > reengageHPThreshold, tick >= memory.objectiveCooldownUntil {
                memory.state = .patrol
            } else if let enemy = closestEnemy {
                let dist = (enemy.position - botTank.position).length
                if dist < 3.0, hpRatio > 0.15 {
                    memory.targetPlayerIndex = enemy.playerIndex
                    memory.state = .engage
                }
            }

        case .pursue:
            if let enemy = closestEnemy {
                memory.targetPlayerIndex = enemy.playerIndex
                memory.state = .engage
            } else if tick - memory.stateEntryTick > pursueTimeoutTicks {
                memory.state = .patrol
                memory.targetPlayerIndex = nil
            }

        case .collectPickup:
            if let enemy = closestEnemy {
                let dist = (enemy.position - botTank.position).length
                if dist < 8.0 {
                    memory.targetPlayerIndex = enemy.playerIndex
                    memory.state = .engage
                }
            }
            if tick - memory.stateEntryTick > 90 {
                memory.state = .patrol
            }
        }
    }

    // MARK: - State Executors

    private static func executePatrol(
        botTank: TankArenaTankState,
        memory: inout TankArenaBotMemory,
        terrain: [TankArenaTileType],
        arenaWidth: Int, arenaHeight: Int,
        tick: Int,
        findPath: (TankArenaVector2, TankArenaVector2) -> TankArenaPath?,
        rng: inout UInt64
    ) -> TankArenaInputState {
        let patrolPoints = patrolWaypoints(terrain: terrain, width: arenaWidth, height: arenaHeight)
        guard !patrolPoints.isEmpty else { return .idle }

        if memory.patrolWaypointIndex >= patrolPoints.count {
            memory.patrolWaypointIndex = 0
        }

        var target = patrolPoints[memory.patrolWaypointIndex]
        let delta = target - botTank.position

        if delta.lengthSquared < 9.0 {
            memory.patrolWaypointIndex = (memory.patrolWaypointIndex + 1) % patrolPoints.count
            target = patrolPoints[memory.patrolWaypointIndex]
            memory.currentPath = nil
        }

        return navigateToward(
            botTank: botTank, target: target, memory: &memory,
            terrain: terrain, arenaWidth: arenaWidth, arenaHeight: arenaHeight,
            tick: tick, firing: false, findPath: findPath, rng: &rng
        )
    }

    private static func executeEngage(
        botTank: TankArenaTankState,
        memory: inout TankArenaBotMemory,
        target: TankArenaTankState?,
        allTanks: [Int: TankArenaTankState],
        terrain: [TankArenaTileType],
        arenaWidth: Int, arenaHeight: Int,
        tick: Int,
        hasLineOfSight: (TankArenaVector2, TankArenaVector2) -> Bool,
        findPath: (TankArenaVector2, TankArenaVector2) -> TankArenaPath?,
        aimErrorDegrees: Double,
        isHard: Bool,
        rng: inout UInt64
    ) -> TankArenaInputState {
        guard let targetIndex = memory.targetPlayerIndex,
              let targetTank = target ?? allTanks[targetIndex],
              targetTank.isAlive else {
            memory.state = .patrol
            return .idle
        }

        let toTarget = targetTank.position - botTank.position
        let distance = toTarget.length
        let canSee = hasLineOfSight(botTank.position, targetTank.position)

        let aimDir = toTarget.normalized()
        let errorRad = (aimErrorDegrees * (.pi / 180.0)) * (nextRandom(&rng) - 0.5) * 2.0
        let jitterX = cos(errorRad) * aimDir.x - sin(errorRad) * aimDir.y
        let jitterY = sin(errorRad) * aimDir.x + cos(errorRad) * aimDir.y

        let moveTarget: TankArenaVector2
        if distance > 7.0 {
            moveTarget = targetTank.position
        } else if distance < 3.5 {
            moveTarget = botTank.position - aimDir * 5.0
        } else if isHard && distance < 5.0 {
            // Hard bots kite: move backward while maintaining aim
            moveTarget = botTank.position - aimDir * 3.0
        } else {
            let strafeDir = TankArenaVector2(x: -aimDir.y, y: aimDir.x)
            moveTarget = botTank.position + strafeDir * 4.0
        }

        var input = navigateToward(
            botTank: botTank, target: moveTarget, memory: &memory,
            terrain: terrain, arenaWidth: arenaWidth, arenaHeight: arenaHeight,
            tick: tick, firing: canSee && distance < 12.0, findPath: findPath, rng: &rng
        )

        input.aim = TankArenaVector2(x: jitterX, y: jitterY)
        return input
    }

    private static func executeRetreat(
        botTank: TankArenaTankState,
        memory: inout TankArenaBotMemory,
        pickups: [TankArenaPickupState],
        terrain: [TankArenaTileType],
        arenaWidth: Int, arenaHeight: Int,
        tick: Int,
        findPath: (TankArenaVector2, TankArenaVector2) -> TankArenaPath?,
        rng: inout UInt64
    ) -> TankArenaInputState {
        let healthPickup = pickups
            .filter { $0.isActive && $0.type == .health }
            .min(by: { ($0.position - botTank.position).lengthSquared < ($1.position - botTank.position).lengthSquared })

        let target: TankArenaVector2
        if let pickup = healthPickup {
            target = pickup.position
        } else {
            let threat = memory.lastKnownEnemyPositions.values.min {
                ($0 - botTank.position).lengthSquared < ($1 - botTank.position).lengthSquared
            } ?? memory.knownObjectives.values.min {
                ($0.position - botTank.position).lengthSquared < ($1.position - botTank.position).lengthSquared
            }?.position
            if let threat {
                target = botTank.position + (botTank.position - threat).normalized() * 6
            } else {
                target = TankArenaVector2(x: Double(arenaWidth) * 0.5, y: Double(arenaHeight) * 0.5)
            }
        }

        return navigateToward(
            botTank: botTank, target: target, memory: &memory,
            terrain: terrain, arenaWidth: arenaWidth, arenaHeight: arenaHeight,
            tick: tick, firing: false, findPath: findPath, rng: &rng
        )
    }

    private static func executePursue(
        botTank: TankArenaTankState,
        memory: inout TankArenaBotMemory,
        terrain: [TankArenaTileType],
        arenaWidth: Int, arenaHeight: Int,
        tick: Int,
        findPath: (TankArenaVector2, TankArenaVector2) -> TankArenaPath?,
        rng: inout UInt64
    ) -> TankArenaInputState {
        guard let targetIndex = memory.targetPlayerIndex,
              let lastKnown = memory.lastKnownEnemyPositions[targetIndex] else {
            memory.state = .patrol
            return .idle
        }

        return navigateToward(
            botTank: botTank, target: lastKnown, memory: &memory,
            terrain: terrain, arenaWidth: arenaWidth, arenaHeight: arenaHeight,
            tick: tick, firing: false, findPath: findPath, rng: &rng
        )
    }

    private static func executeCollectPickup(
        botTank: TankArenaTankState,
        memory: inout TankArenaBotMemory,
        pickups: [TankArenaPickupState],
        terrain: [TankArenaTileType],
        arenaWidth: Int, arenaHeight: Int,
        tick: Int,
        findPath: (TankArenaVector2, TankArenaVector2) -> TankArenaPath?,
        rng: inout UInt64
    ) -> TankArenaInputState {
        let nearestPickup = pickups
            .filter(\.isActive)
            .min(by: { ($0.position - botTank.position).lengthSquared < ($1.position - botTank.position).lengthSquared })

        guard let pickup = nearestPickup else {
            memory.state = .patrol
            return .idle
        }

        return navigateToward(
            botTank: botTank, target: pickup.position, memory: &memory,
            terrain: terrain, arenaWidth: arenaWidth, arenaHeight: arenaHeight,
            tick: tick, firing: false, findPath: findPath, rng: &rng
        )
    }

    // MARK: - Navigation

    static func navigateToward(
        botTank: TankArenaTankState,
        target: TankArenaVector2,
        memory: inout TankArenaBotMemory,
        terrain: [TankArenaTileType],
        arenaWidth: Int, arenaHeight: Int,
        tick: Int, firing: Bool,
        findPath: (TankArenaVector2, TankArenaVector2) -> TankArenaPath?,
        rng: inout UInt64
    ) -> TankArenaInputState {
        let needsRecompute = memory.currentPath == nil
            || (memory.currentPath?.hullRadius ?? 0) < TankArenaCollision.hullRadius(for: botTank.tankClass)
            || (tick - memory.pathRecomputeTick) > pathRecomputeInterval

        if needsRecompute {
            memory.currentPath = findPath(botTank.position, target)
            memory.pathRecomputeTick = tick
            memory.pathWaypointIndex = 0
        }

        let nextWaypoint: TankArenaVector2
        if let path = memory.currentPath, !path.waypoints.isEmpty {
            if memory.pathWaypointIndex >= path.waypoints.count {
                memory.pathWaypointIndex = max(0, path.waypoints.count - 1)
            }

            while memory.pathWaypointIndex < path.waypoints.count
                && (path.waypoints[memory.pathWaypointIndex] - botTank.position).lengthSquared < 1.5 {
                let nextIndex = memory.pathWaypointIndex + 1
                let destination = nextIndex < path.waypoints.count ? path.waypoints[nextIndex] : target
                guard TankArenaPathfinder.hasHullClearance(
                    from: botTank.position, to: destination, radius: path.hullRadius,
                    terrain: terrain, width: arenaWidth, height: arenaHeight
                ) else { break }
                memory.pathWaypointIndex += 1
            }

            if memory.pathWaypointIndex < path.waypoints.count {
                nextWaypoint = path.waypoints[memory.pathWaypointIndex]
            } else {
                memory.currentPath = nil
                memory.pathWaypointIndex = 0
                nextWaypoint = target
            }
        } else {
            nextWaypoint = target
            memory.pathWaypointIndex = 0
        }

        let direction = (nextWaypoint - botTank.position).normalized()
        let jitter = (nextRandom(&rng) - 0.5) * 0.08

        return TankArenaInputState(
            move: TankArenaVector2(x: direction.x + jitter, y: direction.y - jitter),
            aim: direction,
            throttle: 0,
            hullTurn: 0,
            turretTurn: 0,
            firing: firing,
            abilityActivated: false,
            dropMine: false
        )
    }

    // MARK: - Helpers

    static func findVisibleEnemies(
        botTank: TankArenaTankState,
        allTanks: [Int: TankArenaTankState],
        visionRange: Double,
        hasLineOfSight: (TankArenaVector2, TankArenaVector2) -> Bool
    ) -> [TankArenaTankState] {
        let rangeSquared = visionRange * visionRange
        return allTanks.values.filter { tank in
            guard tank.playerIndex != botTank.playerIndex, tank.isAlive else { return false }
            let delta = tank.position - botTank.position
            guard delta.lengthSquared <= rangeSquared else { return false }
            return hasLineOfSight(botTank.position, tank.position)
        }
    }

    private static func patrolWaypoints(terrain: [TankArenaTileType], width: Int, height: Int) -> [TankArenaVector2] {
        generatePatrolWaypoints(arenaWidth: width, arenaHeight: height).filter {
            let index = Int(floor($0.y)) * width + Int(floor($0.x))
            return terrain.indices.contains(index) && terrain[index].isPassable
        }
    }

    private static func generatePatrolWaypoints(arenaWidth: Int, arenaHeight: Int) -> [TankArenaVector2] {
        let w = Double(arenaWidth)
        let h = Double(arenaHeight)
        let m = 8.0
        return [
            TankArenaVector2(x: m, y: m),
            TankArenaVector2(x: w * 0.5, y: m),
            TankArenaVector2(x: w - m, y: m),
            TankArenaVector2(x: w - m, y: h * 0.5),
            TankArenaVector2(x: w - m, y: h - m),
            TankArenaVector2(x: w * 0.5, y: h - m),
            TankArenaVector2(x: m, y: h - m),
            TankArenaVector2(x: m, y: h * 0.5),
            TankArenaVector2(x: w * 0.5, y: h * 0.5),
        ]
    }

    private static func nextRandom(_ state: inout UInt64) -> Double {
        state = state &* 2862933555777941757 &+ 3037000493
        let upper = state >> 11
        return Double(upper) / Double(UInt64.max >> 11)
    }
}
