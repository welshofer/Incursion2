import Foundation
import CoreGraphics

// Run with Benchmarks/scripts/run_bot_rounds.py. No renderer, game settings or player data.
struct QuietInterval {
    var anchor = TankArenaVector2.zero
    var start: Int?

    mutating func sample(_ point: TankArenaVector2, tick: Int, eligible: Bool) -> Int {
        var closed = 0
        if let start, !eligible || (point - anchor).lengthSquared > 1 {
            if tick - start >= 1800 { closed = tick - start }
            self.start = nil
        }
        if eligible && start == nil {
            start = tick
            anchor = point
        }
        return closed
    }
}

struct Round: Encodable {
    let field: String
    let seed: UInt64
    let swapped: Bool
    let scoutSlot: Int
    let juggernautSlot: Int
    var ticks = 0, winner = 0, deaths = 0, neutralDeaths = 0, captures = 0, contests = 0, defenses = 0
    var kills = [Int]()
    var firstSight = Array(repeating: -1, count: 4)
    var live = Array(repeating: 0, count: 4)
    var contact = Array(repeating: 0, count: 4)
    var quiet = Array(repeating: 0, count: 4)
    var stalledSeconds = Array(repeating: 0, count: 4)
    var standoffTicks = Array(repeating: 0, count: 4)
    var tools = [String: Int]()
    var bySlot = Array(repeating: [String: Int](), count: 4)
    var trace = [[[Int]]]()
}

let args = CommandLine.arguments
guard args.count == 4 || args.count == 6, let map = TankArenaMapSelection(rawValue: args[1]), !map.isTraining,
      let seed = UInt64(args[2]), ["0", "1"].contains(args[3]),
      let scout = Int(args.count == 6 ? args[4] : "3"), let juggernaut = Int(args.count == 6 ? args[5] : "2"),
      (1...4).contains(scout), (1...4).contains(juggernaut), scout != juggernaut else {
    fatalError("Expected map seed swap [scout_slot juggernaut_slot]")
}
let simAbility = map.config.classTuning.mapValues { $0.abilityType.rawValue }
let swapped = args[3] == "1"
var roster: [Int: TankClass] = [1: .medium, 2: .medium, 3: .medium, 4: .medium]
roster[scout] = .light
roster[juggernaut] = .heavy
let sim = try TankArenaSimulation(config: map.config, humanPlayerCount: 1, arenaWidthTiles: 64,
    arenaHeightTiles: 64, randomSeed: seed, humanPlayerIndices: [1],
    classSelections: roster,
    battlefield: try map.makeMap(swapApproaches: swapped))
sim.convertPlayerToBot(1)
var result = Round(field: map.rawValue, seed: seed, swapped: swapped, scoutSlot: scout, juggernautSlot: juggernaut)
var quiet = Array(repeating: QuietInterval(), count: 4)
var previous = sim.snapshot()
var anchors = previous.tanks.map(\.position)
var stationary = Array(repeating: 0, count: 4)
var standoffOrigin = anchors
var standoff = Array(repeating: 0, count: 4)
for tick in 1...(map.config.rules.timeLimitSeconds * 30) {
    sim.advanceTick()
    let state = sim.snapshot()
    // Inspect once per second, outside the shipping app. The same runner can measure Build 7.
    let inputs = tick % 30 == 0 ? Mirror(reflecting: sim).descendant("inputsByPlayerIndex") as? [Int: TankArenaInputState] : nil
    if tick % 30 == 0 { precondition(inputs != nil, "Bot input diagnostics unavailable") }
    var frame = [[Int]]()
    for (i, tank) in state.tanks.enumerated() {
        let before = previous.tanks[i]
        let id = tank.playerIndex
        let rivals = sim.playerSnapshot(forPlayerIndex: id).tanks.count - 1
        if tank.isAlive {
            result.live[i] += 1
            if rivals > 0 {
                result.contact[i] += 1
                if result.firstSight[i] == -1 { result.firstSight[i] = tick }
            }
        }
        let guarding = state.pillboxes.contains { gun in
            gun.ownerPlayerIndex == id && (gun.defense?.status == .holding || gun.defense?.status == .contested)
        }
        let idle = tank.isAlive && rivals == 0 && tank.health == before.health && tank.discharge?.tick != tick && !guarding
        result.quiet[i] += quiet[i].sample(tank.position, tick: tick, eligible: idle)
        // Sight alone can mask a pair of bots staring through a gap too
        // narrow to fire. Keep this independent of the original quiet test.
        if !tank.isAlive || rivals == 0 || tank.health != before.health || tank.discharge?.tick == tick ||
            (tank.position - standoffOrigin[i]).lengthSquared > 1 {
            standoffOrigin[i] = tank.position
            standoff[i] = 0
        } else {
            standoff[i] += 1
            result.standoffTicks[i] = max(result.standoffTicks[i], standoff[i])
        }
        if let inputs {
            let driving = tank.isAlive && (inputs[id]?.move.lengthSquared ?? 0) > 0.001
            if !driving || (tank.position - anchors[i]).lengthSquared > 0.25 {
                anchors[i] = tank.position
                stationary[i] = 0
            } else {
                stationary[i] += 1
                result.stalledSeconds[i] = max(result.stalledSeconds[i], stationary[i])
            }
            frame.append([Int((tank.position.x * 10).rounded()), Int((tank.position.y * 10).rounded()),
                          tank.health, rivals, driving ? 1 : 0])
        }
        if tank.discharge?.tick == tick {
            result.tools["shots", default: 0] += 1
            result.bySlot[i]["shots", default: 0] += 1
        }
        if tank.abilityCooldownTicksRemaining > before.abilityCooldownTicksRemaining {
            let type = simAbility[tank.tankClass]!
            result.tools[type, default: 0] += 1
        }
        if tank.mineCooldownTicksRemaining > before.mineCooldownTicksRemaining { result.tools["mines", default: 0] += 1 }
        if tank.deaths > before.deaths {
            result.deaths += 1
            result.bySlot[i]["deaths", default: 0] += 1
            if state.damageEvents.last(where: { $0.targetPlayerIndex == id })?.sourcePlayerIndex == 0 {
                result.neutralDeaths += 1
                result.bySlot[i]["neutralDeaths", default: 0] += 1
            }
        }
    }
    // Damage here includes fire from a captured gun owned by this slot.
    for event in state.damageEvents where (1...4).contains(event.sourcePlayerIndex) {
        let i = event.sourcePlayerIndex - 1
        result.bySlot[i]["damage", default: 0] += event.damage
        if event.impactType == .bullet || event.impactType == .cannon {
            result.bySlot[i][event.hitZone.rawValue, default: 0] += 1
        }
    }
    if !frame.isEmpty { result.trace.append(frame) }
    for p in state.pickups where p.collection?.tick == tick { result.tools[p.type.rawValue, default: 0] += 1 }
    for (i, gun) in state.pillboxes.enumerated() {
        if gun.ownerPlayerIndex != previous.pillboxes[i].ownerPlayerIndex { result.captures += 1 }
        if gun.defense?.status == .contested { result.contests += 1 }
    }
    previous = state
    if state.winnerPlayerIndex != nil { break }
}
result.ticks = previous.tick
for i in quiet.indices {
    result.quiet[i] += quiet[i].sample(.zero, tick: result.ticks + 1, eligible: false)
}
result.kills = previous.scores.map(\.kills)
result.defenses = previous.scores.reduce(0) { $0 + ($1.defenses ?? 0) }
result.winner = previous.winnerPlayerIndex!
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(result))
