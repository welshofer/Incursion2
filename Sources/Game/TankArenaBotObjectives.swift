import Foundation

extension TankArenaBotAI {
    /// Estimate whether we can finish the job before the gun wins the
    /// exchange. Otherwise take a passing shot and stay on the crossing.
    static func shouldAssault(_ tank: TankArenaTankState, gun: TankArenaPillboxState,
                              memory: TankArenaBotMemory, tick: Int) -> Bool {
        if memory.objectiveID == gun.id { return tick - memory.assaultStarted < 1200 }
        if tick < memory.commitToRouteUntil && gun.health > 40 { return false }
        let health = Double(tank.health) / Double(max(1, tank.maxHealth))
        let fraction = Double(gun.health) / Double(max(1, gun.maxHealth))
        let power: Double = switch tank.tankClass {
        case .light: 0.32
        case .medium: 0.56
        case .heavy: 0.92
        }
        let boosted = tank.attackBoostTicksRemaining > 90 || tank.invulnerabilityTicksRemaining > 90
        return fraction <= power * health + (boosted ? 0.30 : 0)
    }

    static func defend(_ tank: TankArenaTankState, objective: TankArenaPillboxState, holding: Bool,
                       memory: inout TankArenaBotMemory, field: TankArenaBotField, tick: Int,
                       findPath: (TankArenaVector2, TankArenaVector2) -> TankArenaPath?) -> TankArenaInputState {
        let delta = objective.position - tank.position
        if holding, delta.length > TankArenaTurretDefense.radius - 0.6 {
            let point = objective.position - delta.normalized() * 3.5
            let target = field.valid(point) ? point : objective.position
            return drive(tank, to: target, memory: &memory, field: field, tick: tick, findPath: findPath)
        }
        var input = TankArenaInputState.idle
        input.aim = (TankArenaVector2(x: Double(field.width) / 2, y: Double(field.height) / 2) - tank.position).normalized()
        return input
    }

    static func attackGun(_ tank: TankArenaTankState, gun: TankArenaPillboxState, seen: Bool,
                          memory: inout TankArenaBotMemory, field: TankArenaBotField, tick: Int,
                          config: TankArenaV1Config,
                          findPath: (TankArenaVector2, TankArenaVector2) -> TankArenaPath?) -> TankArenaInputState {
        let delta = gun.position - tank.position
        let distance = delta.length
        let bearing = delta.normalized()
        let canShoot = seen && field.openShot(tank.position, gun.position)
        let loading = tank.reloadTicksRemaining > 42
        var input = TankArenaInputState.idle
        // Back into cover while reloading, then take a shot from the nearest
        // reachable firing lane. A sighting never authorizes a shot through rock.
        if loading {
            if tick >= memory.maneuverUntil {
                memory.maneuver = field.shelter(from: tank.position, threat: gun.position,
                                              range: config.pillbox.rangeTiles, requireCover: true)
                memory.maneuverUntil = tick + tank.reloadTicksRemaining
            }
            if let cover = memory.maneuver, (cover - tank.position).length > 0.6 {
                input = drive(tank, to: cover, memory: &memory, field: field, tick: tick,
                              findPath: findPath, backUp: true)
            }
            if tank.tankClass == .light && canShoot && tank.abilityCooldownTicksRemaining == 0 {
                input.abilityActivated = true
            }
        } else if canShoot && distance <= 7 {
            memory.progress = nil
            input.firing = tick >= memory.gunReactionUntil
        } else {
            let baseline = atan2(-delta.y, -delta.x)
            var position: TankArenaVector2?
            for offset in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6, -6, 7, -7, 8] {
                let angle = baseline + Double(offset) * .pi / 8
                let point = gun.position + TankArenaVector2(x: cos(angle), y: sin(angle)) * 5
                if field.valid(point), field.openShot(point, gun.position), !memory.avoids(point, tick: tick) {
                    position = point
                    break
                }
            }
            if let position {
                input = drive(tank, to: position, memory: &memory, field: field, tick: tick, findPath: findPath)
            }
            if position == nil || memory.rejectedPoint == position && tick < memory.rejectedUntil ||
                tick - memory.stateEntryTick > 600 && !seen {
                memory.enter(.patrol, at: tick)
                memory.objectiveID = nil
                memory.objectiveCooldownUntil = tick + 150
                return .idle
            }
        }
        input.aim = bearing
        return input
    }
}
