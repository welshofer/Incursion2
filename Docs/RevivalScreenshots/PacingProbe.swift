import Foundation

@main
struct ReviewProbe {
    static func main() throws {
        if CommandLine.arguments.contains("checksum") {
            let simulation = try TankArenaSimulation(randomSeed: 0xC0FFEE)
            print("initial checksum: \(simulation.computeStateChecksum())")
            return
        }
        for seed: UInt64 in [0xC0FFEE, 0xA11CE, 0xBEEF] {
            let simulation = try TankArenaSimulation(config: .arcade, arenaWidthTiles: 32, arenaHeightTiles: 24, randomSeed: seed, usesCanalArena: true)
            simulation.convertPlayerToBot(1)
            var firstShot: Double?
            var firstKill: Double?
            var firstEnemyVisible: Double?
            var snapshot = simulation.snapshot()
            let started = Date()
            for _ in 0 ..< 14_400 {
                simulation.advanceTick()
                snapshot = simulation.snapshot()
                if firstShot == nil && !snapshot.projectiles.isEmpty {
                    firstShot = snapshot.elapsedSeconds
                }
                if firstKill == nil && snapshot.tanks.contains(where: { $0.kills > 0 }) {
                    firstKill = snapshot.elapsedSeconds
                }
                if firstEnemyVisible == nil {
                    let visible = Set(snapshot.visibleTileIndicesByPlayer[1] ?? [])
                    if snapshot.tanks.contains(where: { $0.playerIndex != 1 && $0.isAlive && visible.contains(Int($0.position.y) * 32 + Int($0.position.x)) }) {
                        firstEnemyVisible = snapshot.elapsedSeconds
                    }
                }
                if snapshot.winnerPlayerIndex != nil { break }
            }
            func seconds(_ value: Double?) -> String { value.map { String(format: "%.1f", $0) } ?? "never" }
            print("seed=\(seed) elapsed=\(seconds(snapshot.elapsedSeconds)) firstShot=\(seconds(firstShot)) firstKill=\(seconds(firstKill)) firstEnemyVisibleToP1=\(seconds(firstEnemyVisible)) winner=\(snapshot.winnerPlayerIndex ?? -1) scores=\(snapshot.tanks.map { "P\($0.playerIndex):\($0.kills)/\($0.deaths)" }.joined(separator: ",")) wallSeconds=\(seconds(Date().timeIntervalSince(started)))")
        }
    }
}
