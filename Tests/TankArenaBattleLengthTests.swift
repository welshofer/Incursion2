import GameKit
import XCTest
@testable import Incursion2

final class TankArenaBattleLengthTests: XCTestCase {
    private func roundTrip<T: Codable>(_ value: T, type: TankArenaMessageType) throws -> T {
        let data = try XCTUnwrap(TankArenaMessageSerializer.encode(value, type: type))
        let packet = try XCTUnwrap(TankArenaMessageSerializer.decode(data: data))
        return try XCTUnwrap(TankArenaMessageSerializer.decodePayload(T.self, from: packet.payload))
    }

    func testExactRulesSurviveLobbyReadyAndStartHandshake() throws {
        let short = TankArenaCompatibility.current(map: .riverValley)
        let strategic = TankArenaCompatibility.current(map: .riverValley, battleLength: .strategic)
        XCTAssertEqual(short.matchRules.killTarget, 10)
        XCTAssertEqual(short.matchRules.timeLimitSeconds, 720)
        XCTAssertEqual(strategic.matchRules.killTarget, 50)
        XCTAssertEqual(strategic.matchRules.timeLimitSeconds, 1800)
        XCTAssertFalse(strategic.accepts(short))
        var altered = strategic; altered.matchRules.killTarget = 49
        XCTAssertFalse(strategic.accepts(altered))
        let ready = TankArenaLobbyReadyMessage(gamePlayerID: "guest", isReady: true, selectedClass: .medium, compatibility: strategic)
        let start = TankArenaStartMatchMessage(randomSeed: 9, humanPlayerIndices: [1, 2], classSelections: [:], playerIndexByGamePlayerID: ["host": 1, "guest": 2], compatibility: strategic, swapApproaches: true)
        let update = TankArenaLobbyUpdateMessage(players: [], hostGamePlayerID: "host", compatibility: strategic)
        XCTAssertEqual(try roundTrip(ready, type: .lobbyReady).compatibility, strategic)
        XCTAssertEqual(try roundTrip(start, type: .startMatch).compatibility, strategic)
        XCTAssertEqual(try roundTrip(start, type: .startMatch).swapApproaches, true)
        XCTAssertEqual(try roundTrip(update, type: .lobbyUpdate).compatibility, strategic)
    }

    private func battle(_ length: TankArenaBattleLength) throws -> TankArenaSimulation {
        let map = TankArenaMapGenerator.GeneratedMap(
            terrain: Array(repeating: .groundA, count: 4096), width: 64, height: 64,
            spawnPoints: [.init(x: 10.5, y: 10.5), .init(x: 16.5, y: 10.5),
                          .init(x: 10.5, y: 16.5), .init(x: 16.5, y: 16.5)],
            pickupSpawnPoints: [], pillboxSpawnPoints: [])
        return try TankArenaSimulation(config: TankArenaMapSelection.riverValley.config(battleLength: length),
            humanPlayerCount: 4, arenaWidthTiles: 64, arenaHeightTiles: 64, battlefield: map)
    }

    @MainActor
    private func checkTerminalViews(_ simulation: TankArenaSimulation, length: TankArenaBattleLength) throws {
        let end = simulation.snapshot()
        for player in 1...4 {
            let view = try roundTrip(simulation.playerSnapshot(forPlayerIndex: player), type: .terminalResult)
            XCTAssertEqual(view.winnerPlayerIndex, end.winnerPlayerIndex)
            XCTAssertEqual(view.scores, end.scores)
            if player == 1 { continue }

            let session = TankArenaNetworkSession(match: GKMatch())
            let client = try TankArenaMatchDriver(mode: .client(session), localPlayerIndex: player,
                classSelections: nil, humanPlayerIndices: [1, 2, 3, 4], randomSeed: 9, battleLength: length)
            defer { client.stop() }
            var results: [TankArenaSnapshot] = []
            client.onMatchEnded = { results.append($0) }
            let deliver = try XCTUnwrap(session.onFullSnapshotReceived)
            deliver(view)
            deliver(view)
            XCTAssertEqual(results, [view])
        }
    }

    @MainActor
    func testSimultaneousTargetCrossingsUseAllHitsRegardlessOfOrder() throws {
        for length in TankArenaBattleLength.allCases {
            let goal = length.killTarget
            for extraKill in [false, true] {
                let simulation = try battle(length)
                var state = simulation.snapshot()
                state.tanks[0].kills = goal - 1
                state.tanks[1].kills = goal - 1
                state.tanks[1].deaths = 3
                state.scores[0].defenses = 2
                for index in state.tanks.indices {
                    state.tanks[index].invulnerabilityTicksRemaining = 0
                    state.tanks[index].health = 1
                }
                // Two lethal shells are already in flight. A third can take player 2 past the target.
                let shots = extraKill ? [(1, 3), (2, 4), (2, 1)] : [(1, 3), (2, 4)]
                state.projectiles = shots.enumerated().map { index, shot in
                    let (owner, victim) = shot
                    let target = state.tanks[victim - 1].position
                    let direction = (target - state.tanks[owner - 1].position).normalized()
                    return TankArenaProjectileState(id: index + 1, ownerPlayerIndex: owner,
                        position: target - direction * 0.8, velocity: direction * 0.2,
                        damage: 100, impactType: .cannon, lifeTicksRemaining: 5, bouncesRemaining: 0)
                }
                for reversed in [false, true] {
                    if reversed { state.tanks.reverse(); state.projectiles.reverse() }
                    simulation.restoreState(from: state)
                    simulation.advanceTick()
                    let end = simulation.snapshot()
                    XCTAssertEqual(end.damageEvents.count, shots.count)
                    XCTAssertEqual(end.scores.map(\.kills), [goal, extraKill ? goal + 1 : goal, 0, 0])
                    XCTAssertEqual(end.winnerPlayerIndex, extraKill ? 2 : 0, "\(length), reversed: \(reversed)")
                    try checkTerminalViews(simulation, length: length)
                    simulation.advanceTick()
                    XCTAssertEqual(simulation.snapshot(), end)
                }
            }
        }
    }

    func testTimeLimitUsesKillsOnlyAndDoesNotEndEarly() throws {
        for length in TankArenaBattleLength.allCases {
            for tied in [false, true] {
                let simulation = try battle(length)
                var state = simulation.snapshot()
                state.tick = length.timeLimitSeconds * TankArenaSimulation.ticksPerSecond - 2
                state.tanks[0].kills = 4
                state.tanks[1].kills = tied ? 4 : 5
                state.tanks[1].deaths = 3
                state.scores[0].defenses = 2
                simulation.restoreState(from: state)
                simulation.advanceTick()
                XCTAssertNil(simulation.snapshot().winnerPlayerIndex)
                simulation.advanceTick()
                XCTAssertEqual(simulation.snapshot().winnerPlayerIndex, tied ? 0 : 2)
            }
        }
    }

    @MainActor
    func testOnlyAChangedBattlefieldResetsHostReadiness() throws {
        let lobby = TankArenaLobbyState()
        lobby.connect(GKMatch(), attempt: lobby.beginMatchmakingAttempt())
        defer { lobby.leaveMatch() }
        let session = try XCTUnwrap(lobby.networkSession)
        XCTAssertTrue(lobby.isHost)
        lobby.toggleReady()
        let river = session.expectedCompatibility
        XCTAssertTrue(lobby.allPlayersReady)

        lobby.selectMap(.riverValley)
        XCTAssertTrue(lobby.isReady)
        XCTAssertTrue(lobby.allPlayersReady)
        XCTAssertEqual(session.expectedCompatibility, river)

        lobby.selectMap(.canyonPass)
        XCTAssertFalse(lobby.isReady)
        XCTAssertFalse(lobby.allPlayersReady)
        XCTAssertEqual(session.expectedCompatibility.map, .canyonPass)
        session.onLobbyReadyReceived?(.init(gamePlayerID: session.localGamePlayerID, isReady: true,
                                            selectedClass: .medium, compatibility: river))
        XCTAssertFalse(lobby.allPlayersReady)
    }

    @MainActor
    func testHostRuleChangeClearsReadinessAndRejectsStaleAcknowledgment() throws {
        let lobby = TankArenaLobbyState()
        lobby.connect(GKMatch(), attempt: lobby.beginMatchmakingAttempt())
        defer { lobby.leaveMatch() }
        let session = try XCTUnwrap(lobby.networkSession)
        XCTAssertTrue(lobby.isHost)
        lobby.toggleReady()
        XCTAssertTrue(lobby.isReady)
        let old = session.expectedCompatibility
        lobby.selectBattleLength(.strategic)
        XCTAssertFalse(lobby.isReady)
        XCTAssertTrue(lobby.lobbyPlayers.allSatisfy { !$0.isReady })
        XCTAssertEqual(session.expectedCompatibility.battleLength, .strategic)
        session.onLobbyReadyReceived?(.init(gamePlayerID: session.localGamePlayerID, isReady: true, selectedClass: .medium, compatibility: old))
        XCTAssertTrue(lobby.lobbyPlayers.allSatisfy { !$0.isReady })
        // Exercise the receiver callback with a host update carrying a changed preset.
        var players = lobby.lobbyPlayers
        for index in players.indices { players[index].isReady = true }
        session.onLobbyUpdateReceived?(.init(players: players, hostGamePlayerID: session.localGamePlayerID, compatibility: old))
        XCTAssertEqual(lobby.selectedBattleLength, .short)
        XCTAssertFalse(lobby.isReady)
        XCTAssertTrue(lobby.lobbyPlayers.allSatisfy { !$0.isReady })
    }

    @MainActor
    func testSoloRoundRulesReachDriverAndFrameWhileTrainingRemainsExempt() throws {
        let lobby = TankArenaLobbyState()
        lobby.selectBattleLength(.strategic); lobby.startSoloMatch()
        XCTAssertEqual(lobby.matchBattleLength, .strategic)
        let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1, classSelections: nil,
            humanPlayerIndices: [1], randomSeed: 9, map: lobby.matchMap, battleLength: lobby.matchBattleLength)
        defer { driver.stop() }
        XCTAssertEqual(driver.latest?.matchTimerSeconds, 1800)
        let frame = GodotFrame(matchRules: driver.matchRules, localPlayer: 1, solo: true,
            snapshot: try XCTUnwrap(driver.latest), pillboxMemory: [])
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(frame)) as? [String: Any])
        let rules = try XCTUnwrap(json["matchRules"] as? [String: Any])
        XCTAssertEqual(rules["killTarget"] as? Int, 50)
        XCTAssertEqual(rules["timeLimitSeconds"] as? Int, 1800)
        for length in TankArenaBattleLength.allCases {
            let config = TankArenaMapSelection.trainingGround.config(battleLength: length)
            XCTAssertEqual(config.rules.killTarget, 100_000)
            XCTAssertEqual(config.rules.timeLimitSeconds, 86_400)
            try config.validate()
        }
    }

    @MainActor
    func testStrategicBenchmarkCompletesOnceAfterWarmupAndTenMinuteSample() throws {
        let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1,
            classSelections: [1: .medium, 2: .light, 3: .heavy, 4: .medium], humanPlayerIndices: [1],
            randomSeed: 9, map: .canyonPass, battleLength: .strategic)
        defer { driver.stop() }
        driver.ready = true; driver.advance(at: 0)
        var results: [TankArenaSnapshot] = []
        driver.onMatchEnded = { results.append($0) }
        func step(_ tick: Int) {
            let time = Double(tick) / 30
            var input = TankArenaInputState.idle
            input.aim = .init(x: 1, y: 0)
            input.throttle = time.truncatingRemainder(dividingBy: 12) < 6 ? 1 : -1
            input.firing = true
            driver.setInput(input, at: time); driver.advance(at: time)
        }
        for tick in 1...18_900 { step(tick) }
        let snapshot = try XCTUnwrap(driver.latest)
        XCTAssertEqual(snapshot.tick, 18_900)
        XCTAssertNil(snapshot.winnerPlayerIndex)
        XCTAssertFalse(driver.benchmarking)
        XCTAssertTrue(snapshot.tanks.allSatisfy { $0.invulnerabilityTicksRemaining < 10_000 })
        let deadline = driver.matchRules.timeLimitSeconds * 30
        for tick in 18_901...deadline {
            step(tick)
            if !results.isEmpty { break }
        }
        let result = try XCTUnwrap(results.first)
        let winner = try XCTUnwrap(result.winnerPlayerIndex)
        let best = try XCTUnwrap(result.scores.map(\.kills).max())
        let leaders = result.scores.filter { $0.kills == best }
        XCTAssertTrue(best >= driver.matchRules.killTarget || result.tick == deadline)
        XCTAssertEqual(winner, leaders.count == 1 ? leaders[0].playerIndex : 0)
        XCTAssertEqual(result.matchTimerSeconds, Double(deadline - result.tick) / 30, accuracy: 0.0001)
        step(result.tick + 1)
        XCTAssertEqual(driver.latest, result)
        XCTAssertEqual(results.count, 1)
        print("STRATEGIC_RESULT tick=\(result.tick) winner=\(winner) kills=\(result.scores.map(\.kills))")
    }
}
