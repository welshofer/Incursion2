/// A reliable visibility change and a fast action acknowledgment belong to
/// the recipient. An unrelated extra packet would disclose a hidden event.
enum TankArenaPublication {
    case full, dynamic

    init?(for player: Int, in simulation: TankArenaSimulation) {
        let tick = simulation.currentTick
        if tick.isMultiple(of: 30) || simulation.revealedTerrain(for: player) {
            self = .full
        } else if tick.isMultiple(of: 2) || simulation.resolvedAction(for: player) {
            self = .dynamic
        } else {
            return nil
        }
    }
}

protocol TankArenaTransientView {
    var tick: Int { get }
    var projectiles: [TankArenaProjectileState] { get set }
    var impacts: [TankArenaImpactState] { get set }
    var mines: [TankArenaMineState] { get set }
    var smokeClouds: [TankArenaSmokeCloudState] { get set }
    var radarPings: [TankArenaRadarPingState] { get set }
    var artilleryStrikes: [TankArenaArtilleryStrikeState] { get set }
}

extension TankArenaSnapshot: TankArenaTransientView {}
extension TankArenaDynamicSnapshot: TankArenaTransientView {}

/// Assign IDs only after visibility filtering. A gap in the host's global
/// impact or mine counter must never tell another player what happened in fog.
/// A brief loss of sight retains the same ID up to the object's original expiry.
struct TankArenaPeerIDs {
    private struct Key: Hashable {
        let type: ObjectIdentifier
        let id: Int
    }
    private var next = 1
    private var active: [Key: (id: Int, expires: Int)] = [:]
    var count: Int { active.count }

    mutating func assign(to view: inout some TankArenaTransientView) {
        let tick = view.tick
        if active.values.contains(where: { $0.expires < tick }) {
            active = active.filter { $0.value.expires >= tick }
        }
        assign(&view.projectiles, \.id, tick, \.lifeTicksRemaining)
        assign(&view.impacts, \.id, tick, \.lifeTicksRemaining)
        assign(&view.mines, \.id, tick, \.lifeTicksRemaining)
        assign(&view.smokeClouds, \.id, tick, \.lifeTicksRemaining)
        assign(&view.radarPings, \.id, tick, \.lifeTicksRemaining)
        assign(&view.artilleryStrikes, \.id, tick, \.delayTicksRemaining)
    }

    private mutating func assign<T>(_ items: inout [T], _ id: WritableKeyPath<T, Int>,
                                    _ tick: Int, _ life: KeyPath<T, Int>) {
        for i in items.indices {
            let key = Key(type: ObjectIdentifier(T.self), id: items[i][keyPath: id])
            if let known = active[key] {
                items[i][keyPath: id] = known.id
            } else {
                active[key] = (next, tick + items[i][keyPath: life])
                items[i][keyPath: id] = next
                next += 1
            }
        }
    }
}
