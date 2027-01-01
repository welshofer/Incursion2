import AppKit
import Foundation
import Network
import Observation
import QuartzCore

struct GodotCommand: Decodable {
    var type: String
    var token: String?
    var version: Int?
    var input: TankArenaInputState?
    var tap: TankArenaAction?
    var inputGeneration: Int?
    var focused: Bool?
    var paused: Bool?
    var lessonAction: String?
}

struct GodotFrame: Encodable {
    struct Timing: Encodable {
        var simulationMS: [Double] = []
        var previousEncodeMS: Double?
        var sendGapMS: Double?
        var droppedTicks = 0
    }

    struct TurnSteps: Encodable {
        let hull: Double
        let turret: Double

        private static let config = Incursion2Battlefield.config
        init?(tank: TankArenaTankState?) {
            let config = Self.config
            guard let tank, let tuning = config.classTuning[tank.tankClass] else { return nil }
            let speedRatio = abs(tank.currentSpeed) / max(0.001, tuning.moveSpeedTilesPerSecond)
            let turnScale = 1 - speedRatio * config.physics.hullTurnSpeedLossFactor
            let step = Double.pi / 180 / Double(config.physics.ticksPerSecond)
            hull = tuning.turnRateDegreesPerSecond * turnScale * step
            turret = tuning.turretTraverseDegreesPerSecond * step
        }
    }
    var studyVariant: String? = nil
    var studyRound: Int? = nil
    let type = "frame"
    let version = 1
    var map: TankArenaMapSelection = .riverValley
    var training: TankArenaTrainingProgress? = nil
    var matchRules: TankArenaMatchRules = TankArenaMapSelection.riverValley.config.rules
    var localPlayer: Int
    var solo: Bool
    var snapshot: TankArenaSnapshot
    var terrain: [TankArenaTileType]?
    var fog: Data?
    var pillboxMemory: [TankArenaPillboxState]
    var turnSteps: TurnSteps? = nil
    var timing: Timing? = nil
    var visibleCover: TankArenaVector2? = nil
    private static let physics = Incursion2Battlefield.config.physics
    let artilleryRangeTiles = Self.physics.artilleryTargetDistance
    let artilleryRadiusTiles = Self.physics.artilleryRadiusTiles
    let cannonRangeTiles = Self.physics.maximumShellRangeTiles ?? 22
    static func firstVisibleCover(tank: TankArenaTankState?, terrain: [TankArenaTileType],
                                  arena: TankArenaVector2, visible: Set<Int>) -> TankArenaVector2? {
        guard let tank, tank.isAlive, let (width, height) = TankArenaNetworkLimits.dimensions(arena),
              terrain.count == width * height, !visible.isEmpty else { return nil }
        let barrel = TankArenaVector2(x: -sin(tank.turretAngle), y: cos(tank.turretAngle))
        let end = tank.position + barrel * (physics.maximumShellRangeTiles ?? 22)
        return TankArenaCollision.firstShellObstacle(from: tank.position, to: end, width: width, height: height,
                                                     terrain: terrain, visible: visible)
    }
    let pickupGuide = Self.defaultPickupGuide

    private static let defaultPickupGuide: [String: String] = {
        let effects = Incursion2Battlefield.config.pickupEffects
        return ["health": "REPAIR\n+\(effects.healthRestore) HEALTH",
                "ammo": String(format: "AMMO\nRELOAD −%.1fs", effects.reloadReductionSeconds),
                "shield": String(format: "SHIELD\nPROTECTION %.0fs", effects.shieldDurationSeconds),
                "speed": String(format: "SPEED\nFASTER DRIVE %.0fs", effects.speedBoostDurationSeconds),
                "attackBoost": String(format: "FIREPOWER\n+%.0f%% DAMAGE · %.0fs", (effects.attackBoostMultiplier - 1) * 100, effects.attackBoostDurationSeconds),
                "nuke": "AREA BLAST\nDAMAGES NEARBY ENEMIES"]
    }()
}

/// A private loopback connection lets the native lobby retain the tested Swift simulation
/// and Game Center authority while Godot owns its own rendering window and event loop.
@MainActor @Observable
final class GodotMatchBridge {
    private(set) var status = "Preparing battlefield…"
    private(set) var failure: String?
    private(set) var connected = false
    private let driver: TankArenaMatchDriver
    private let token = UUID().uuidString
    private var listener: NWListener?
    private var connection: NWConnection?
    private struct Candidate {
        var connection: NWConnection
        var buffer = Data()
        var deadline: Task<Void, Never>?
    }
    private var candidates: [UUID: Candidate] = [:]
    private var heartbeat: Task<Void, Never>?
    private var exitDeadline: Task<Void, Never>?
    private var lastHeartbeat = 0.0
    private var heartbeatSent = 0.0
    private var wakeObserver: NSObjectProtocol?
    private var process: Process?
    private var benchmarkOutput: String?
    private var timing: GodotFrame.Timing?
    private var previousSendStart: Double?
    private let encoder = JSONEncoder()
    private var receiveBuffer = Data()
    private var authenticated = false
    private var stopped = false
    private var sending = false
    private var forcePending = false
    private var framePending = false
    private var terminationObserver: NSObjectProtocol?
    private var fog = TankArenaFogOfWarModel()
    private var studyVariant: String?
    private var studyRound = 0
    private var swappedStudyStarts = false
    private var sentTerrain: [TankArenaTileType] = []
    private var sentMask = Data()
    private var log: FileHandle?
    var onLeave: (() -> Void)?
    var onRestartTraining: (() -> Void)?

    init(mode: TankArenaSceneMode, localPlayerIndex: Int, classSelections: [Int: TankClass]?,
         humanPlayerIndices: Set<Int>?, randomSeed: UInt64, map: TankArenaMapSelection = .riverValley,
         battleLength: TankArenaBattleLength = .short,
         swapApproaches: Bool = false,
         onMatchEnded: @escaping (TankArenaSnapshot) -> Void) throws {
        driver = try TankArenaMatchDriver(mode: mode, localPlayerIndex: localPlayerIndex,
            classSelections: classSelections, humanPlayerIndices: humanPlayerIndices, randomSeed: randomSeed,
            map: map, battleLength: battleLength, swapApproaches: swapApproaches)
        driver.onRemoteHostStalled = { [weak self] stalled in
            guard let self else { return }
            status = stalled ? "Waiting for host…" : "Battlefield active"
            sendHostStatus(stalled)
        }
        driver.onMatchEnded = { [weak self] snapshot in
            guard let self, studyVariant == nil else { return }
            if !connected || exitDeadline != nil { stop() }
            onMatchEnded(snapshot)
        }
        driver.onSnapshot = { [weak self] snapshot in
            guard let self else { return }
            fog.ingest(snapshot, playerIndex: driver.localPlayerIndex)
            if snapshot.tick.isMultiple(of: 2) || snapshot.winnerPlayerIndex != nil ||
                snapshot.actionReceipts?.last?.tick == snapshot.tick { sendSnapshot() }
        }
    }

    @discardableResult
    func start(headless: Bool = false, testOutput: String? = nil, benchmarkOutput: String? = nil,
               normalBenchmark: Bool = false, fourTanks: Bool = false) throws -> Bool {
        guard listener == nil, !stopped else { return false }
        self.benchmarkOutput = benchmarkOutput
        if benchmarkOutput != nil {
            timing = .init()
            driver.onSimulationSample = { [weak self] cost in
                guard let self else { return }
                if (timing?.simulationMS.count ?? 0) < 12 { timing?.simulationMS.append(cost) }
                else { timing?.droppedTicks += 1 }
            }
        }
        if benchmarkOutput != nil && !normalBenchmark { driver.prepareBenchmark(fourTanks: fourTanks) }
        terminationObserver = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        let listener = try NWListener(using: parameters)
        self.listener = listener
        listener.newConnectionHandler = { [weak self] connection in
            Task { @MainActor [weak self] in self?.accept(connection) }
        }
        listener.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                guard let self, !stopped else { return }
                switch state {
                case .ready:
                    guard let port = listener.port else { fail("The battlefield connection has no port."); return }
                    do { try launch(port: port.rawValue, headless: headless, testOutput: testOutput) }
                    catch { fail(error.localizedDescription) }
                case .failed(let error): fail(error.localizedDescription)
                default: break
                }
            }
        }
        listener.start(queue: .global(qos: .userInitiated))
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification,
            object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.lastHeartbeat = CACurrentMediaTime() }
            }
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                self?.checkHeartbeat()
            }
        }
        driver.start()
        return true
    }

    private func launch(port: UInt16, headless: Bool, testOutput: String?) throws {
        let resources = Bundle.main.resourceURL!
        let helper = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/IncursionBattlefield")
        let hasHelper = FileManager.default.isExecutableFile(atPath: helper.path)
        let executable = hasHelper ? helper : resources.appendingPathComponent("GodotRuntime/Godot.app/Contents/MacOS/Godot")
        let project = resources.appendingPathComponent("GodotGame")
        let needsCrossingPack = Bundle.main.bundleIdentifier != "com.welshofer.incursion2.crossing"
        let packs = executable.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources")
        let exported = FileManager.default.fileExists(atPath: packs.appendingPathComponent(executable.lastPathComponent + ".pck").path)
        let crossingPack = (exported ? packs : resources).appendingPathComponent("Crossing.pck")
        guard FileManager.default.isExecutableFile(atPath: executable.path),
              !needsCrossingPack || FileManager.default.fileExists(atPath: crossingPack.path),
              exported || (!hasHelper && FileManager.default.fileExists(atPath: project.appendingPathComponent("project.godot").path)) else {
            throw NSError(domain: "Incursion2", code: 1, userInfo: [NSLocalizedDescriptionKey:
                "The Godot runtime is missing. Run Scripts/build-godot-app.sh to prepare this build."])
        }
        let p = Process(); p.executableURL = executable
        // Release templates select the PCK matching their executable name. Only the
        // development editor accepts --path on the command line.
        p.arguments = ["--rendering-method", "forward_plus", "--rendering-driver", "metal"]
        if !exported {
            p.arguments? += ["--path", project.path]
        }
        if headless { p.arguments?.append("--headless") }
        p.arguments? += ["--", "--port", String(port), "--token", token, "--map", driver.mapSelection.rawValue]
        if let testOutput { p.arguments? += ["--test-output", testOutput] }
        if let benchmarkOutput { p.arguments? += ["--playable-benchmark", benchmarkOutput] }
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Incursion2/Logs")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let path = directory.appendingPathComponent("renderer.log")
        FileManager.default.createFile(atPath: path.path, contents: nil)
        log = try FileHandle(forWritingTo: path); p.standardOutput = log; p.standardError = log
        p.terminationHandler = { [weak self] process in
            Task { @MainActor [weak self] in
                self?.handleEnd(.exited(process.terminationStatus))
            }
        }
        process = p; try p.run()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(30))
            guard let self, !connected, !stopped else { return }
            fail("The battlefield did not connect. Close it and try deploying again.")
        }
    }

    private func accept(_ candidate: NWConnection) {
        guard connection == nil, !stopped, candidates.count < 4 else { candidate.cancel(); return }
        let id = UUID()
        candidates[id] = Candidate(connection: candidate)
        candidates[id]?.deadline = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.rejectCandidate(id)
        }
        candidate.start(queue: .global(qos: .userInitiated))
        readCandidate(id)
    }

    private func rejectCandidate(_ id: UUID) {
        guard let candidate = candidates.removeValue(forKey: id) else { return }
        candidate.deadline?.cancel(); candidate.connection.cancel()
    }

    private func readCandidate(_ id: UUID) {
        guard let current = candidates[id]?.connection else { return }
        current.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, complete, error in
            Task { @MainActor [weak self] in
                guard let self, !stopped, candidates[id] != nil else { return }
                if let data { candidates[id]?.buffer.append(data) }
                guard let pending = candidates[id], pending.buffer.count <= 4096 else { rejectCandidate(id); return }
                if let newline = pending.buffer.firstIndex(of: 10) {
                    guard let greeting = try? JSONDecoder().decode(GodotCommand.self, from: pending.buffer.prefix(upTo: newline)),
                          greeting.type == "hello", greeting.version == 1, greeting.token == token,
                          connection == nil else { rejectCandidate(id); return }
                    candidates.removeValue(forKey: id)?.deadline?.cancel()
                    connection = current
                    for other in Array(candidates.keys) { rejectCandidate(other) }
                    receiveBuffer = Data(pending.buffer.dropFirst(newline + 1))
                    handle(greeting)
                    consumeInputBuffer()
                    read(current)
                } else if complete || error != nil { rejectCandidate(id) }
                else { readCandidate(id) }
            }
        }
    }

    private func consumeInputBuffer() {
        while let newline = receiveBuffer.firstIndex(of: 10) {
            let line = receiveBuffer.prefix(upTo: newline)
            let command = try? JSONDecoder().decode(GodotCommand.self, from: line)
            receiveBuffer.removeSubrange(...newline)
            if let command { handle(command) }
        }
    }

    private func sendHostStatus(_ stalled: Bool) {
        guard authenticated, !stopped, exitDeadline == nil, let connection else { return }
        let message = "{\"type\":\"hostStatus\",\"stalled\":\(stalled),\"inputGeneration\":\(driver.inputGeneration)}\n"
        connection.send(content: Data(message.utf8), completion: .idempotent)
    }

    private func checkHeartbeat() {
        guard authenticated, !stopped, exitDeadline == nil, let connection else { return }
        let now = CACurrentMediaTime()
        // A long suspension of both processes (sleep/debugger) starts a fresh grace period.
        if now - heartbeatSent > 5 { lastHeartbeat = now }
        guard now - lastHeartbeat < 12 else {
            driver.clearInput(); fail("The battlefield stopped responding. Return to the lobby and deploy again."); return
        }
        heartbeatSent = now
        connection.send(content: Data("{\"type\":\"ping\"}\n".utf8), completion: .idempotent)
    }

    private func read(_ current: NWConnection) {
        current.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, complete, error in
            Task { @MainActor [weak self] in
                guard let self, !stopped else { return }
                if let data {
                    receiveBuffer.append(data)
                    guard receiveBuffer.count < 65_536 else { fail("Invalid battlefield input."); return }
                    consumeInputBuffer()
                }
                if complete || error != nil { handleEnd(.connectionLost) }
                else if !stopped { read(current) }
            }
        }
    }

    enum BattlefieldEnd {
        case connectionLost, exited(Int32), deadline, leave, restartTraining
    }

    func handleEnd(_ event: BattlefieldEnd) {
        guard !stopped else { return }
        switch event {
        case .connectionLost:
            guard exitDeadline == nil else { return }
            // EOF and write errors can beat Process.terminationHandler. Idle local controls
            // immediately, but let a clean exit or explicit leave settle the outcome.
            driver.setRendererActivity(focused: false, paused: true)
            exitDeadline = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
                self?.handleEnd(.deadline)
            }
        case .deadline:
            guard exitDeadline != nil else { return }
            if let process, !process.isRunning {
                handleEnd(.exited(process.terminationStatus))
            } else {
                fail("Lost the battlefield connection. Return to the lobby and deploy again.")
            }
        case .exited(let code) where code != 0:
            fail("The battlefield closed unexpectedly. Details are in the Incursion2 renderer log.")
        case .exited, .leave:
            stop(); onLeave?()
        case .restartTraining:
            if driver.mapSelection.isTraining { stop(); onRestartTraining?() }
        }
    }

    private func handle(_ command: GodotCommand) {
        guard !stopped else { return }
        guard exitDeadline == nil || command.type == "leave" || command.type == "restartTraining" else { return }
        if !authenticated {
            guard command.type == "hello", command.token == token, command.version == 1 else {
                fail("The battlefield connection could not be verified."); return
            }
            authenticated = true; connected = true; status = "Battlefield active"
            lastHeartbeat = CACurrentMediaTime(); heartbeatSent = lastHeartbeat
            driver.ready = true
            if let snapshot = driver.latest { fog.ingest(snapshot, playerIndex: driver.localPlayerIndex) }
            sendHostStatus(driver.remoteHostStalled)
            sendSnapshot(force: true)
            return
        }
        switch command.type {
        case "pong": lastHeartbeat = CACurrentMediaTime()
        case "input":
            if let input = command.input, input.throttle.isFinite, input.hullTurn.isFinite,
               input.turretTurn.isFinite, input.aim.x.isFinite, input.aim.y.isFinite {
                driver.setRendererInput(input, generation: command.inputGeneration, tap: command.tap)
            }
        case "trainingLesson":
            if let action = command.lessonAction { driver.observeTrainingLesson(action, generation: command.inputGeneration) }
        case "activity":
            if driver.setRendererActivity(focused: command.focused ?? true, paused: command.paused ?? false),
               driver.focused { sendSnapshot(force: true) }
        case "crossing":
            // Only the explicitly selected local study can change its deployment.
            guard studyVariant != nil, driver.isSolo else { return }
            do { try setUpCrossing(command.lessonAction ?? "") }
            catch { fail(error.localizedDescription) }
        case "restartTraining": handleEnd(.restartTraining)
        case "leave": handleEnd(.leave)
        default: break
        }
    }

    private func sendSnapshot(force: Bool = false) {
        if force { forcePending = true }
        if sending { framePending = true; return }
        guard authenticated, !sending, !stopped, exitDeadline == nil, (driver.focused || forcePending),
              let connection, var snapshot = driver.latest else { return }
        framePending = false
        // onSnapshot, the handshake and deployment already update fog. Ingest
        // exactly once, including odd ticks which aren't sent to the renderer.
        let terrain = fog.rememberedTerrain
        let mask = fog.visibilityMask()
        snapshot.terrain = [] // Static/remembered terrain is sent only when it changes.
        if timing != nil {
            let start = CACurrentMediaTime()
            timing?.sendGapMS = previousSendStart.map { (start - $0) * 1000 }
            previousSendStart = start
        }
        let local = snapshot.tanks.first { $0.playerIndex == driver.localPlayerIndex }
        let frame = GodotFrame(studyVariant: studyVariant, studyRound: studyVariant == nil ? nil : studyRound,
            map: driver.mapSelection, training: driver.mapSelection.isTraining ? driver.training : nil, matchRules: driver.matchRules, localPlayer: driver.localPlayerIndex, solo: driver.isSolo, snapshot: snapshot,
            terrain: forcePending || terrain != sentTerrain ? terrain : nil, fog: forcePending || mask != sentMask ? mask : nil,
            pillboxMemory: fog.rememberedPillboxes.values.sorted { $0.id < $1.id },
            turnSteps: .init(tank: local), timing: timing,
            visibleCover: GodotFrame.firstVisibleCover(tank: local, terrain: terrain,
                arena: snapshot.arenaSize, visible: fog.visibleTileIndices))
        let encodeStart = timing == nil ? 0 : CACurrentMediaTime()
        guard var data = try? encoder.encode(frame) else { return }
        if timing != nil {
            timing = .init(previousEncodeMS: (CACurrentMediaTime() - encodeStart) * 1000)
        }
        data.append(10); sending = true; forcePending = false; sentTerrain = terrain; sentMask = mask
        connection.send(content: data, completion: .contentProcessed { [weak self] error in
            Task { @MainActor [weak self] in
                guard let self else { return }; sending = false
                if error != nil { handleEnd(.connectionLost) }
                else if forcePending || framePending { sendSnapshot() }
            }
        })
    }

    func showBattlefield() {
        guard let process else { return }
        if authenticated, !stopped, let connection {
            // Activating a macOS process does not necessarily deminiaturize its window.
            connection.send(content: Data("{\"type\":\"activate\"}\n".utf8), completion: .idempotent)
        }
        NSRunningApplication(processIdentifier: process.processIdentifier)?.activate()
    }

    private func fail(_ message: String) { failure = message; status = "Couldn’t open battlefield"; stop() }
    func stop() {
        guard !stopped else { return }; stopped = true
        if let terminationObserver { NotificationCenter.default.removeObserver(terminationObserver) }
        terminationObserver = nil
        heartbeat?.cancel(); heartbeat = nil
        exitDeadline?.cancel(); exitDeadline = nil
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        wakeObserver = nil
        for id in Array(candidates.keys) { rejectCandidate(id) }
        driver.stop()
        listener?.stateUpdateHandler = nil; listener?.newConnectionHandler = nil
        listener?.cancel(); listener = nil
        connection?.cancel(); connection = nil
        if process?.isRunning == true { process?.terminate() }
        try? log?.close()
    }
}

extension GodotMatchBridge {
    func setUpCrossing(_ variant: String) throws {
        guard driver.isSolo, studyVariant != nil || listener == nil,
              let deployment = Crossing.Deployment(variant) else { throw CocoaError(.fileReadCorruptFile) }
        let rematch = deployment.duel && variant == studyVariant && driver.latest?.winnerPlayerIndex != nil
        let swapped = rematch && !swappedStudyStarts
        try driver.stageCrossing(deployment, swapApproaches: swapped)
        swappedStudyStarts = swapped
        studyVariant = variant
        studyRound += 1
        fog.reset()
        if let snapshot = driver.latest {
            fog.ingest(snapshot, playerIndex: driver.localPlayerIndex)
        }
        sendSnapshot(force: true)
    }
}
