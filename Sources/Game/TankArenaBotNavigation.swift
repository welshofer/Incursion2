import Foundation

/// Only the static field and observations supplied by the host belong in a route
/// decision. Dynamic objects (in particular hidden mines) never enter the grid.
struct TankArenaBotField {
    let terrain: [TankArenaTileType]
    let width: Int
    let height: Int
    let radius: Double

    func clear(_ from: TankArenaVector2, _ to: TankArenaVector2, radius override: Double? = nil) -> Bool {
        TankArenaPathfinder.hasHullClearance(from: from, to: to, radius: override ?? radius,
            terrain: terrain, width: width, height: height)
    }

    func valid(_ point: TankArenaVector2) -> Bool {
        point.x >= 1.2 && point.y >= 1.2 && point.x <= Double(width) - 1.2
            && point.y <= Double(height) - 1.2 && clear(point, point)
    }

    /// A collision can leave a tank beside a wall inside the extra clearance
    /// reserved for planning. Allow only a swept, legal exit into free space.
    func localExit(from start: TankArenaVector2, toward target: TankArenaVector2,
                   attempt: Int, occupied: [TankArenaVector2], seekShot: Bool = false) -> TankArenaVector2? {
        let heading = (target - start).normalized()
        let side = TankArenaVector2(x: -heading.y, y: heading.x) * (attempt.isMultiple(of: 2) ? 1 : -1)
        let margin = clear(start, start) ? radius : TankArenaPhysicsConfig.v1.tankCollisionRadius
        var fallback: TankArenaVector2?
        for distance in [2.6, 1.35, 0.75] {
            for direction in [side, side * -1, (side - heading).normalized(), (side + heading).normalized(),
                              heading * -1, (side * -1 - heading).normalized(), (heading - side).normalized(), heading] {
                let end = start + direction * distance
                guard valid(end), clear(start, end, radius: margin) else { continue }
                if occupied.allSatisfy({ other in
                    (end - other).lengthSquared > 3.24 &&
                        ((start - other).dot(direction) >= 0 ||
                         TankArenaCollision.circleEntry(from: start, to: end, center: other, radius: 1.8) == nil)
                }) {
                    if !seekShot || openShot(end, target) { return end }
                    if fallback == nil { fallback = end }
                }
            }
        }
        return fallback
    }

    /// Use the actual center-line roads. Their rows differ between River
    /// Valley and Canyon Pass. Smaller/test fields fall back to a local circuit.
    func patrol(from spawn: TankArenaVector2, player: Int, middlePatrol: Int = 2, deaths: Int = 0) -> [TankArenaVector2] {
        let middle = width / 2
        var lanes: [Double] = []
        var first: Int?
        for row in 0...height {
            let tile = row < height ? terrain[row * width + middle] : .rock
            if tile == .bridge || tile == .road {
                if first == nil { first = row }
            } else if let start = first {
                if row - start >= 2 { lanes.append(Double(start + row) / 2) }
                first = nil
            }
        }
        let w = Double(width), h = Double(height)
        if lanes.count < 2 { lanes = [h * 0.23, h * 0.5, h * 0.77] }
        let near = spawn.y < h / 2 ? 0 : lanes.count - 1
        // One seat heads for the central road. The others start on their
        // nearest crossing, then circle around the opposite bank.
        let primary = player == middlePatrol ? lanes.count / 2 : near
        let opening = (primary + max(0, deaths) % lanes.count) % lanes.count
        let side = spawn.x < w / 2 ? 1.0 : -1.0
        let bank = w * 0.27
        var points: [TankArenaVector2] = []
        for step in lanes.indices {
            let lane = lanes[(opening + (near == 0 ? step : lanes.count - step)) % lanes.count]
            let direction = step.isMultiple(of: 2) ? side : -side
            for offset in [0.0, bank * direction] {
                let point = TankArenaVector2(x: w * 0.5 + offset, y: lane)
                if valid(point) { points.append(point) }
            }
        }
        // Keep a reachable route even if a custom arena is split in two.
        for x in [w * 0.18, w * 0.82] {
            for y in lanes {
                let point = TankArenaVector2(x: x, y: y)
                if valid(point) { points.append(point) }
            }
        }
        return points
    }
}

struct TankArenaBotProgress {
    var waypoint: TankArenaVector2
    var anchor: TankArenaVector2
    var distance: Double
    var alignment: Double
    var tick: Int

    /// Measure progress at the hull, not requested speed. Count a genuine
    /// pivot while it reduces heading error, but never indefinite spinning.
    mutating func blocked(at position: TankArenaVector2, toward point: TankArenaVector2,
                          alignment newAlignment: Double, tick now: Int) -> Bool {
        let remaining = (point - position).length
        if (waypoint - point).lengthSquared > 1 || (distance - remaining > 0.22 && (anchor - position).lengthSquared > 0.04)
            || (alignment < 0.85 && newAlignment > alignment + 0.12) {
            self = .init(waypoint: point, anchor: position, distance: remaining, alignment: newAlignment, tick: now)
        }
        return now - tick > 84
    }
}

extension TankArenaBotAI {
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
        let field = TankArenaBotField(terrain: terrain, width: arenaWidth, height: arenaHeight,
                                     radius: TankArenaCollision.hullRadius(for: botTank.tankClass))
        return drive(botTank, to: target, memory: &memory, field: field, tick: tick, findPath: findPath,
                     firing: firing)
    }

    static func drive(_ tank: TankArenaTankState, to target: TankArenaVector2,
                      memory: inout TankArenaBotMemory, field: TankArenaBotField, tick: Int,
                      findPath: (TankArenaVector2, TankArenaVector2) -> TankArenaPath?,
                      firing: Bool = false, backUp: Bool = false) -> TankArenaInputState {
        let start = tank.position
        let forward = TankArenaVector2(x: -sin(tank.bodyAngle), y: cos(tank.bodyAngle))
        guard field.valid(target) else {
            memory.reject(target, tick: tick, player: tank.playerIndex)
            return .idle
        }
        // This independent clock also catches two goals alternating faster
        // than the hull can pivot. An intentional stop resets the clock.
        if memory.drivingAnchor.map({ ($0 - start).lengthSquared > 0.25 }) != false {
            memory.drivingAnchor = start
            memory.drivingSince = tick
        } else if tick - memory.drivingSince > 240 && memory.escape == nil {
            memory.drivingSince = tick
            memory.recover(from: start, target: target, field: field, tick: tick, player: tank.playerIndex)
            return .idle
        }
        if let exit = memory.escape {
            if tick >= memory.escapeUntil || (exit - start).lengthSquared < 0.32 {
                memory.escape = nil
                memory.progress = nil
            } else {
                let direction = (exit - start).normalized()
                var input = TankArenaInputState.idle
                input.move = direction
                input.aim = (target - start).normalized()
                input.throttle = direction.dot(forward) < -0.45 ? -0.8 : 0.7
                return input
            }
        }

        guard tick >= memory.retryTick else { return .idle }
        if !field.clear(start, start) {
            memory.recover(from: start, target: target, field: field, tick: tick, player: tank.playerIndex)
            return .idle
        }
        if let path = memory.currentPath, let end = path.waypoints.last,
           (end - target).lengthSquared > 1 || path.hullRadius < field.radius {
            memory.currentPath = nil
        }
        if memory.currentPath == nil {
            // One search per decision. On failure, brake and let the caller
            // choose a new goal after a staggered retry, never drive blind.
            guard let path = findPath(start, target), !path.waypoints.isEmpty else {
                memory.reject(target, tick: tick, player: tank.playerIndex)
                return .idle
            }
            memory.currentPath = path
            memory.pathWaypointIndex = path.waypoints.count > 1 ? 1 : 0
        }
        guard let path = memory.currentPath else { return .idle }
        var index = memory.pathWaypointIndex
        while index + 1 < path.waypoints.count,
              (path.waypoints[index] - start).lengthSquared < 2.25,
              field.clear(start, path.waypoints[index + 1]) {
            index += 1
        }
        memory.pathWaypointIndex = index
        let point = path.waypoints[index]
        let travel = point - start
        if travel.lengthSquared < 0.09 {
            memory.currentPath = nil
            memory.progress = nil
            return .idle
        }
        let direction = travel.normalized()
        let reverse = backUp && direction.dot(forward) < -0.35
        let alignment = direction.dot(forward) * (reverse ? -1 : 1)
        if memory.progress == nil {
            memory.progress = .init(waypoint: point, anchor: start, distance: travel.length,
                                    alignment: alignment, tick: tick)
        }
        if memory.progress?.blocked(at: start, toward: point, alignment: alignment, tick: tick) == true {
            memory.recover(from: start, target: target, field: field, tick: tick, player: tank.playerIndex)
            return .idle
        }
        // Brake before a bend instead of coasting past it during a slow pivot.
        let speed = min(1, max(0.25, travel.length * 0.55))
        var input = TankArenaInputState.idle
        input.move = direction
        input.aim = direction
        input.throttle = reverse ? -speed : speed
        input.firing = firing
        return input
    }
}

extension TankArenaBotMemory {
    mutating func reject(_ point: TankArenaVector2, tick: Int, player: Int) {
        currentPath = nil
        progress = nil
        retryTick = tick + 8 + (player * 5 + tick) % 13
        rejectedPoint = point
        rejectedUntil = tick + 240
        if state == .patrol { patrolWaypointIndex += 1 }
    }

    mutating func recover(from start: TankArenaVector2, target: TankArenaVector2,
                          field: TankArenaBotField, tick: Int, player: Int) {
        currentPath = nil
        drivingAnchor = nil
        progress = nil
        recoveryCount += 1
        if recoveryCount.isMultiple(of: 3) { reject(target, tick: tick, player: player) }
        escape = field.localExit(from: start, toward: target, attempt: recoveryCount, occupied: occupied)
        escapeUntil = tick + 155
        retryTick = tick + 12 + player
        if escape == nil { reject(target, tick: tick, player: player) }
    }
}
