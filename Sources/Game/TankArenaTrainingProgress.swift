import Foundation

/// Only completion flags cross the renderer boundary; unseen target state stays in Swift.
struct TankArenaTrainingProgress: Codable, Sendable {
    private(set) var completed: Set<String> = []
    private var origin: TankArenaVector2?
    private var initialTurret: Double?
    private var fired = false
    private var abilityObserved = false
    private var lastAbilityCooldown = 0
    private var previewOpen = false

    mutating func observeLessonAction(_ action: String, tank: TankArenaTankState) {
        guard tank.tankClass == .heavy, tank.health > 0, tank.respawnTicksRemaining == 0,
              tank.abilityCooldownTicksRemaining == 0 else { return }
        if action == "artilleryPreview" {
            previewOpen = true; completed.insert("artilleryPreview")
        } else if action == "artilleryCancel", previewOpen {
            previewOpen = false; completed.insert("artilleryCancel")
        }
    }
    private enum CodingKeys: String, CodingKey { case completed }

    mutating func observe(_ snapshot: TankArenaSnapshot, player: Int) {
        guard let tank = snapshot.tanks.first(where: { $0.playerIndex == player }) else { return }
        if origin == nil { origin = tank.position; initialTurret = tank.turretAngle }
        if let origin, (tank.position - origin).lengthSquared > 2.25 { completed.insert("drive") }
        if let initialTurret, abs(atan2(sin(tank.turretAngle - initialTurret), cos(tank.turretAngle - initialTurret))) > .pi / 6 { completed.insert("aim") }
        if tank.reloadTicksRemaining > 0 { fired = true }
        if fired && tank.reloadTicksRemaining == 0 { completed.insert("reload") }
        for cue in snapshot.combatCues ?? [] where cue.tick == snapshot.tick {
            if cue.kind == .blocked { completed.insert("blocked") }
            if cue.kind == .strike, let zone = cue.zone, zone != .side { completed.insert(zone.rawValue) }
        }
        if snapshot.mines.contains(where: { $0.ownerPlayerIndex == player }) { completed.insert("mine") }
        if snapshot.pillboxes.contains(where: { $0.ownerPlayerIndex == player }) { completed.insert("capture") }
        let alive = tank.health > 0 && tank.respawnTicksRemaining == 0
        let abilityKey: String
        let effectActive: Bool
        switch tank.tankClass {
        case .light:
            abilityKey = "smoke"
            effectActive = snapshot.smokeClouds.contains { $0.ownerPlayerIndex == player }
        case .medium:
            abilityKey = "radar"
            effectActive = snapshot.radarPings.contains { $0.ownerPlayerIndex == player }
        case .heavy:
            abilityKey = "artillery"
            effectActive = snapshot.artilleryStrikes.contains { $0.ownerPlayerIndex == player }
        }
        if alive && effectActive && tank.abilityCooldownTicksRemaining > 0 {
            abilityObserved = true
            completed.insert(abilityKey)
            if tank.tankClass == .heavy, previewOpen {
                completed.insert("artilleryConfirm"); previewOpen = false
            }
        }
        if alive && abilityObserved && lastAbilityCooldown == 1 && tank.abilityCooldownTicksRemaining == 0 {
            completed.insert("abilityCooldown")
        }
        if !alive { abilityObserved = false; previewOpen = false }
        lastAbilityCooldown = tank.abilityCooldownTicksRemaining
        // Teach the shot itself. Crediting unseen damage would turn the lesson
        // into a hidden-target detector, even with all hit cues suppressed.
        if !completed.contains("blind"), let origin, (tank.position - origin).length <= 1.5 {
            let visible = snapshot.visibleTileIndicesByPlayer[player] ?? []
            for shell in snapshot.projectiles where shell.ownerPlayerIndex == player && shell.velocity.x > 0 {
                let delta = shell.position - origin
                if delta.x > 10, abs(delta.y) < 1.5,
                   !visible.contains(Int(shell.position.y) * 64 + Int(shell.position.x)) {
                    completed.insert("blind")
                }
            }
        }
    }
}
