import Foundation

extension TankArenaBotField {
    func openShot(_ from: TankArenaVector2, _ to: TankArenaVector2) -> Bool {
        TankArenaCollision.firstShellObstacle(from: from, to: to, width: width, height: height, terrain: terrain) == nil
    }

    /// Prefer a bank or wall over a longer retreat across open ground. Never
    /// project a six-tile escape through the edge of the map.
    func shelter(from origin: TankArenaVector2, threat: TankArenaVector2, range: Double,
                 requireCover: Bool = false) -> TankArenaVector2? {
        let away = (origin - threat).normalized()
        var best: TankArenaVector2?
        var score = -Double.infinity
        for radius in [4.8, 2.4] {
            for step in 0..<16 {
                let angle = Double(step) * .pi / 8
                let direction = TankArenaVector2(x: cos(angle), y: sin(angle))
                let point = origin + direction * radius
                guard valid(point), clear(origin, point) else { continue }
                let distance = (point - threat).length
                let covered = !openShot(threat, point) || distance > range + 0.3
                guard !requireCover || covered else { continue }
                let utility = (covered ? 10.0 : 0) + away.dot(direction) * 2 + distance - radius * 0.45
                if utility > score { score = utility; best = point }
            }
        }
        return best
    }

    func flank(_ rival: TankArenaTankState, from origin: TankArenaVector2) -> TankArenaVector2? {
        let nose = TankArenaVector2(x: -sin(rival.bodyAngle), y: cos(rival.bodyAngle))
        let side = TankArenaVector2(x: -nose.y, y: nose.x)
        let near = (origin - rival.position).dot(side) >= 0 ? 1.0 : -1.0
        for sign in [near, -near] {
            let point = rival.position - nose * 3.5 + side * (sign * 3.8)
            if valid(point), TankArenaCollision.circleEntry(from: origin, to: point, center: rival.position, radius: 1.8) == nil {
                return point
            }
            let lane = rival.position + side * (sign * 4.5)
            if valid(lane) { return lane }
        }
        return nil
    }
}

extension TankArenaBotAI {
    static func preferredEnemy(for tank: TankArenaTankState, among visible: [TankArenaTankState],
                               current: Int?) -> TankArenaTankState? {
        func cost(_ rival: TankArenaTankState) -> Double {
            let wounded = Double(rival.health) / Double(max(1, rival.maxHealth)) < 0.45
            let finish = tank.tankClass == .medium && wounded ? 5.0 : 0
            let protection = rival.invulnerabilityTicksRemaining > 0 ? 12.0 : 0
            return (rival.position - tank.position).length - finish + protection - (current == rival.playerIndex ? 1.0 : 0)
        }
        return visible.min { cost($0) < cost($1) }
    }

    static func preferredPickup(for tank: TankArenaTankState, pickups: [TankArenaPickupState],
                                visible: [TankArenaTankState], gun: TankArenaPillboxState?,
                                memory: TankArenaBotMemory, tick: Int, config: TankArenaV1Config) -> TankArenaPickupState? {
        var cases = pickups
        if let repair = memory.repair, !cases.contains(where: { $0.id == repair.id }) { cases.append(repair) }
        var best: TankArenaPickupState?
        var score = 0.0
        let speed = config.classTuning[tank.tankClass]?.moveSpeedTilesPerSecond ?? 1
        for item in cases where item.isActive && !memory.avoids(item.position, tick: tick) {
            let distance = (item.position - tank.position).length
            let utility: Double
            switch item.type {
            case .health:
                guard tank.health < tank.maxHealth else { continue }
                utility = min(18, Double(tank.maxHealth - tank.health) * 0.42)
            case .shield:
                guard tank.invulnerabilityTicksRemaining < 30 else { continue }
                utility = gun == nil && visible.isEmpty ? 6 : 12
            case .speed:
                guard tank.speedBoostTicksRemaining < 30 else { continue }
                utility = 4
            case .ammo:
                let arrival = max(0, distance - config.physics.pickupConsumeRadius) / speed
                guard Double(tank.reloadTicksRemaining) / 30 > arrival + 0.35 else { continue }
                utility = 6
            case .attackBoost:
                guard tank.attackBoostTicksRemaining < 30 else { continue }
                utility = 6
            case .nuke:
                guard visible.contains(where: { $0.invulnerabilityTicksRemaining == 0 &&
                    ($0.position - item.position).length <= config.physics.nukeRadiusTiles }) else { continue }
                utility = 13
            }
            let exposed = gun.map { ($0.position - item.position).length + 1 < ($0.position - tank.position).length } ?? false
            let danger = visible.contains { ($0.position - item.position).lengthSquared < 9 }
            let penalty = (exposed ? 5.0 : 0) + (danger && item.type != .nuke ? 8.0 : 0)
            let value = utility - distance - penalty
            if value > score || (value == score && item.id < (best?.id ?? -1)) {
                best = item
                score = value
            }
        }
        return best
    }

    static func engage(_ tank: TankArenaTankState, enemy: TankArenaTankState, pickup: TankArenaPickupState?,
                       objectives: [TankArenaPillboxState], memory: inout TankArenaBotMemory,
                       field: TankArenaBotField, tick: Int, config: TankArenaV1Config,
                       findPath: (TankArenaVector2, TankArenaVector2) -> TankArenaPath?,
                       rng: inout UInt64) -> TankArenaInputState {
        let delta = enemy.position - tank.position
        let distance = delta.length
        let bearing = delta.normalized()
        let loading = tank.reloadTicksRemaining > 30
        let ready = tick >= memory.reactionUntil
        let defender = objectives.first {
            $0.ownerPlayerIndex == enemy.playerIndex &&
                (enemy.position - $0.position).length <= TankArenaTurretDefense.radius
        }
        if let own = objectives.first(where: {
            $0.ownerPlayerIndex == tank.playerIndex && $0.defense?.status != .secured &&
                ($0.position - tank.position).length < 6
        }) { memory.objectiveID = own.id }
        let holding = memory.objectiveID.flatMap { memory.knownObjectives[$0] }.map {
            $0.ownerPlayerIndex == tank.playerIndex && (tank.position - $0.position).length < 5
        } ?? false
        var goal: TankArenaVector2?
        var reverse = false
        if let pickup, [.health, .shield, .nuke, .ammo].contains(pickup.type),
           (pickup.position - tank.position).length < 4 && (loading || pickup.type == .nuke) {
            goal = pickup.position
        } else if let defender, (defender.position - tank.position).length > 4.6, !holding {
            let contest = defender.position + (tank.position - defender.position).normalized() * 3.5
            if field.valid(contest) { goal = contest }
        } else if loading && !holding {
            if tick >= memory.maneuverUntil {
                if tank.tankClass == .light {
                    memory.maneuver = field.flank(enemy, from: tank.position)
                } else {
                    memory.maneuver = field.shelter(from: tank.position, threat: enemy.position,
                                                  range: config.physics.visionRange, requireCover: true)
                }
                memory.maneuverUntil = tick + min(150, tank.reloadTicksRemaining)
            }
            goal = memory.maneuver
            reverse = tank.tankClass != .light
        }
        if goal == nil {
            if distance > 5.5 && !holding {
                goal = enemy.position - bearing * 3.6
            } else if distance < 3.0 || (loading && (tank.tankClass == .heavy || config.bots.difficulty == .hard)) {
                goal = tank.position - bearing * 2.5
                reverse = true
            } else if tank.tankClass == .heavy {
                // Take a short step to square the glacis to the opponent.
                let nose = TankArenaVector2(x: -sin(tank.bodyAngle), y: cos(tank.bodyAngle))
                if nose.dot(bearing) < 0.97 { goal = tank.position + bearing * 1.0 }
            }
        }
        var input = TankArenaInputState.idle
        if let goal, field.valid(goal), !memory.avoids(goal, tick: tick), (goal - tank.position).length > 0.6 {
            input = drive(tank, to: goal, memory: &memory, field: field, tick: tick, findPath: findPath, backUp: reverse)
        } else {
            memory.progress = nil
            memory.drivingAnchor = nil
        }
        let error = config.bots.aimErrorDegrees * .pi / 180 * (nextRandom(&rng) * 2 - 1)
        input.aim = .init(x: cos(error) * bearing.x - sin(error) * bearing.y,
                          y: sin(error) * bearing.x + cos(error) * bearing.y)
        if ready {
            input.firing = enemy.invulnerabilityTicksRemaining == 0 && field.openShot(tank.position, enemy.position)
            useEquipment(&input, tank: tank, enemy: enemy, memory: &memory, field: field, config: config,
                         defending: defender != nil)
        }
        return input
    }

    static func useEquipment(_ input: inout TankArenaInputState, tank: TankArenaTankState, enemy: TankArenaTankState,
                             memory: inout TankArenaBotMemory, field: TankArenaBotField, config: TankArenaV1Config,
                             defending: Bool = false) {
        let delta = enemy.position - tank.position
        let distance = delta.length
        if tank.abilityCooldownTicksRemaining == 0 {
            switch tank.tankClass {
            case .light:
                input.abilityActivated = (tank.reloadTicksRemaining > 60 || memory.state == .retreat) && input.move != .zero
            case .medium:
                break // Radar is useful after breaking contact.
            case .heavy:
                // A passing hull isn't a defender. Give it time to commit
                // to a position before spending the barrage.
                let dugIn = tank.reloadTicksRemaining > 0 && memory.state == .engage
                    && memory.lastKnownEnemyTicks[enemy.playerIndex, default: 0] - memory.stateEntryTick >= 90
                    && abs(enemy.currentSpeed) < 0.3
                if distance <= config.physics.artilleryTargetDistance, distance > config.physics.artilleryRadiusTiles + 0.7,
                   enemy.invulnerabilityTicksRemaining == 0, defending || dugIn {
                    input.abilityActivated = true
                    input.abilityTarget = enemy.position
                }
            }
        }

        let nose = TankArenaVector2(x: -sin(tank.bodyAngle), y: cos(tank.bodyAngle))
        let pursuit = TankArenaVector2(x: -sin(enemy.bodyAngle), y: cos(enemy.bodyAngle)) * enemy.currentSpeed
        let placement = tank.position - nose * config.physics.minePlacementBackwardOffset
        guard tank.minesRemaining > 0, tank.mineCooldownTicksRemaining == 0, tank.currentSpeed > 0.45,
              input.throttle > 0, input.move.dot(nose) > 0.8, (2.5...8).contains(distance),
              delta.normalized().dot(nose) < -0.55, pursuit.dot(delta.normalized()) < -0.2,
              (memory.lastMine.map { ($0 - placement).length > 3 } ?? true),
              field.valid(placement), field.clear(tank.position, tank.position + nose * 2.5) else { return }
        input.dropMine = true
        memory.lastMine = placement
    }
}
