import AppKit
import Foundation
import Network
import Observation

struct GodotCommand: Decodable {
    var type: String
    var token: String?
    var version: Int?
    var input: TankArenaInputState?
    var focused: Bool?
    var paused: Bool?
}

struct GodotFrame: Encodable {
    let type = "frame"
    let version = 1
    var localPlayer: Int
    var solo: Bool
    var snapshot: TankArenaSnapshot
    var terrain: [TankArenaTileType]?
    var fog: Data?
    var pillboxMemory: [TankArenaPillboxState]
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
    private var process: Process?
    private var receiveBuffer = Data()
    private var authenticated = false
    private var stopped = false
    private var sending = false
    private var forcePending = false
    private var terminationObserver: NSObjectProtocol?
    private var fog = TankArenaFogOfWarModel()
    private var sentTerrain: [TankArenaTileType] = []
    private var sentMask = Data()
    private var log: FileHandle?
    var onLeave: (() -> Void)?

    init(mode: TankArenaSceneMode, localPlayerIndex: Int, classSelections: [Int: TankClass]?,
         humanPlayerIndices: Set<Int>?, randomSeed: UInt64,
         onMatchEnded: @escaping (TankArenaSnapshot) -> Void) throws {
        driver = try TankArenaMatchDriver(mode: mode, localPlayerIndex: localPlayerIndex,
            classSelections: classSelections, humanPlayerIndices: humanPlayerIndices, randomSeed: randomSeed)
        driver.onMatchEnded = onMatchEnded
        driver.onSnapshot = { [weak self] snapshot in
            guard let self else { return }
            fog.ingest(snapshot, playerIndex: driver.localPlayerIndex)
            if snapshot.tick.isMultiple(of: 2) || snapshot.winnerPlayerIndex != nil { sendSnapshot() }
        }
    }

    func start(headless: Bool = false, testOutput: String? = nil) throws {
        guard listener == nil, !stopped else { return }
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
        driver.start()
    }

    private func launch(port: UInt16, headless: Bool, testOutput: String?) throws {
        let resources = Bundle.main.resourceURL!
        let executable = resources.appendingPathComponent("GodotRuntime/Godot.app/Contents/MacOS/Godot")
        let project = resources.appendingPathComponent("GodotGame")
        guard FileManager.default.isExecutableFile(atPath: executable.path),
              FileManager.default.fileExists(atPath: project.appendingPathComponent("project.godot").path) else {
            throw NSError(domain: "Incursion2", code: 1, userInfo: [NSLocalizedDescriptionKey:
                "The Godot runtime is missing. Run Scripts/build-godot-app.sh to prepare this build."])
        }
        let p = Process(); p.executableURL = executable
        p.arguments = ["--path", project.path, "--rendering-method", "forward_plus", "--rendering-driver", "metal"]
        if headless { p.arguments?.append("--headless") }
        p.arguments? += ["--", "--port", String(port), "--token", token]
        if let testOutput { p.arguments? += ["--test-output", testOutput] }
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Incursion2/Logs")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let path = directory.appendingPathComponent("renderer.log")
        FileManager.default.createFile(atPath: path.path, contents: nil)
        log = try FileHandle(forWritingTo: path); p.standardOutput = log; p.standardError = log
        p.terminationHandler = { [weak self] process in
            Task { @MainActor [weak self] in
                guard let self, !stopped else { return }
                if process.terminationStatus != 0 { fail("The battlefield closed unexpectedly. Details are in the Incursion2 renderer log.") }
                else { stop(); onLeave?() }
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
        guard connection == nil, !stopped else { candidate.cancel(); return }
        connection = candidate
        candidate.start(queue: .global(qos: .userInitiated))
        read(candidate)
    }

    private func read(_ current: NWConnection) {
        current.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, complete, error in
            Task { @MainActor [weak self] in
                guard let self, !stopped else { return }
                if let data {
                    receiveBuffer.append(data)
                    guard receiveBuffer.count < 65_536 else { fail("Invalid battlefield input."); return }
                    while let newline = receiveBuffer.firstIndex(of: 10) {
                        let line = receiveBuffer.prefix(upTo: newline)
                        let command = try? JSONDecoder().decode(GodotCommand.self, from: line)
                        receiveBuffer.removeSubrange(...newline)
                        if let command { handle(command) }
                    }
                }
                if complete || error != nil {
                    driver.clearInput()
                    if !stopped { stop(); onLeave?() }
                } else { read(current) }
            }
        }
    }

    private func handle(_ command: GodotCommand) {
        if !authenticated {
            guard command.type == "hello", command.token == token, command.version == 1 else {
                fail("The battlefield connection could not be verified."); return
            }
            authenticated = true; connected = true; status = "Battlefield active"
            driver.ready = true
            if let snapshot = driver.latest { fog.ingest(snapshot, playerIndex: driver.localPlayerIndex) }
            sendSnapshot(force: true)
            return
        }
        switch command.type {
        case "input":
            if let input = command.input, input.throttle.isFinite, input.hullTurn.isFinite,
               input.turretTurn.isFinite, input.aim.x.isFinite, input.aim.y.isFinite {
                driver.setInput(input)
            }
        case "activity":
            driver.focused = command.focused ?? true; driver.paused = command.paused ?? false
            driver.clearInput()
            if driver.focused { sendSnapshot(force: true) }
        case "leave": stop(); onLeave?()
        default: break
        }
    }

    private func sendSnapshot(force: Bool = false) {
        if force { forcePending = true }
        guard authenticated, !sending, !stopped, (driver.focused || forcePending),
              let connection, var snapshot = driver.latest else { return }
        fog.ingest(snapshot, playerIndex: driver.localPlayerIndex)
        let terrain = fog.rememberedTerrain
        var mask = Data(count: terrain.count)
        for i in terrain.indices { mask[i] = fog.visibleTileIndices.contains(i) ? 0 : (fog.discoveredTileIndices.contains(i) ? 174 : 255) }
        snapshot.terrain = [] // Static/remembered terrain is sent only when it changes.
        let frame = GodotFrame(localPlayer: driver.localPlayerIndex, solo: driver.isSolo, snapshot: snapshot,
            terrain: forcePending || terrain != sentTerrain ? terrain : nil, fog: forcePending || mask != sentMask ? mask : nil,
            pillboxMemory: fog.rememberedPillboxes.values.sorted { $0.id < $1.id })
        guard var data = try? JSONEncoder().encode(frame) else { return }
        data.append(10); sending = true; forcePending = false; sentTerrain = terrain; sentMask = mask
        connection.send(content: data, completion: .contentProcessed { [weak self] error in
            Task { @MainActor [weak self] in
                guard let self else { return }; sending = false
                if let error, !stopped { fail(error.localizedDescription) }
                else if forcePending { sendSnapshot() }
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
        driver.stop()
        listener?.stateUpdateHandler = nil; listener?.newConnectionHandler = nil
        listener?.cancel(); listener = nil
        connection?.cancel(); connection = nil
        if process?.isRunning == true { process?.terminate() }
        try? log?.close()
    }
}
