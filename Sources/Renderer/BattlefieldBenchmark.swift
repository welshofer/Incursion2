import AppKit
import AVFoundation
import QuartzCore
import RealityKit
import SwiftUI

/// Opt-in renderer workload. No network, combat AI, or changes to normal matches.
enum BattlefieldBenchmarkOptions {
    static let environment = ProcessInfo.processInfo.environment
    static let output = environment["INC2_BENCH_OUTPUT"] ?? "/tmp/incursion2-benchmark"
    static let fixture = environment["INC2_BENCH_FIXTURE"] ?? "/tmp/incursion2-fixture"
    static let seconds = Double(environment["INC2_BENCH_SECONDS"] ?? "320") ?? 320
    static let width = Double(environment["INC2_BENCH_WIDTH"] ?? "2560") ?? 2560
    static let height = Double(environment["INC2_BENCH_HEIGHT"] ?? "1440") ?? 1440
    static let particles = environment["INC2_BENCH_PARTICLES"] != "0"
    static let background = environment["INC2_BENCH_BACKGROUND"] == "1"
}

struct BattlefieldBenchmarkView: View {
    @State private var driver: BattlefieldBenchmark?
    var body: some View {
        GeometryReader { geometry in
            RealityView { content in
                do {
                    let benchmark = BattlefieldBenchmark()
                    driver = benchmark
                    try await benchmark.load()
                    content.camera = .virtual
                    content.renderingEffects.motionBlur = .disabled
                    content.renderingEffects.depthOfField = .disabled
                    content.renderingEffects.cameraGrain = .disabled
                    content.renderingEffects.antialiasing = .none
                    content.renderingEffects.dynamicRange = .standard
                    content.add(benchmark.world.root)
                    benchmark.viewport = geometry.size
                    benchmark.subscription = content.subscribe(to: SceneEvents.Update.self) { [weak benchmark] _ in
                        Task { @MainActor in benchmark?.step() }
                    }
                    print("BENCHMARK_READY")
                } catch { print("BENCHMARK_ERROR \(error)"); NSApp.terminate(nil) }
            }
            .background(BenchmarkWindowSize())
            .onChange(of: geometry.size) { _, size in driver?.viewport = size }
        }
        .onDisappear { driver?.world.stop() }
    }
}

private struct BenchmarkWindowSize: NSViewRepresentable {
    func makeNSView(context: Context) -> SizeView { SizeView() }
    func updateNSView(_ nsView: SizeView, context: Context) {}
    final class SizeView: NSView {
        override func viewDidMoveToWindow() {
            guard let window else { return }
            DispatchQueue.main.async {
                let scale = window.backingScaleFactor
                let titleInset = (window.contentView?.bounds.height ?? 0) - window.contentLayoutRect.height
                window.setContentSize(.init(width: BattlefieldBenchmarkOptions.width / scale,
                                             height: BattlefieldBenchmarkOptions.height / scale + titleInset))
                if let screen = NSScreen.screens.first {
                    window.setFrameOrigin(.init(x: screen.visibleFrame.midX - window.frame.width / 2,
                                                y: screen.visibleFrame.midY - window.frame.height / 2))
                }
                window.title = "Incursion Renderer Benchmark — RealityKit"
                window.styleMask.remove(.resizable)
                window.standardWindowButton(.zoomButton)?.isEnabled = false
                window.collectionBehavior.remove(.fullScreenPrimary)
                window.collectionBehavior.insert(.fullScreenNone)
                window.makeKeyAndOrderFront(nil)
                NSApp.activate()
            }
        }
    }
}

@MainActor
final class BattlefieldBenchmark {
    let world = Battlefield3DWorld(localPlayerIndex: 1)
    let assets = Battlefield3DAssets()
    var viewport = CGSize(width: 1280, height: 720)
    var subscription: EventSubscription?
    var start = 0.0
    private var last = 0.0
    private var frame = 0
    private var tanks: [Battlefield3DAssets.TankModel] = []
    private var shells: [Entity] = []
    private var emitters: [(Entity, Entity)] = []
    private var shotEmitters: [Entity] = []
    private var blastNumber = -1
    private var audio: [AVAudioPlayer] = []
    private var report: FileHandle?
    private var fogFrames: [TextureResource] = []
    private let fog = ModelEntity()
    private var fogFrame = -1
    private var hidden = false

    func load() async throws {
        let fm = FileManager.default
        try fm.createDirectory(atPath: BattlefieldBenchmarkOptions.output, withIntermediateDirectories: true)
        try fm.createDirectory(atPath: BattlefieldBenchmarkOptions.fixture, withIntermediateDirectories: true)
        let simulation = try TankArenaSimulation(config: Incursion2Battlefield.config,
            arenaWidthTiles: 64, arenaHeightTiles: 64, battlefield: Incursion2Battlefield.generate())
        var snapshot = simulation.playerSnapshot(forPlayerIndex: 1)
        let template = snapshot.tanks[0]
        snapshot.tanks = []; snapshot.pickups = []
        snapshot.visibleTileIndicesByPlayer = [1: Array(0..<4096)]
        try await world.load(snapshot)
        try await assets.load()
        for i in 0..<32 {
            var state = template
            state.id = i; state.playerIndex = i % 4 + 1
            state.tankClass = i % 3 == 0 ? .heavy : (i % 3 == 1 ? .light : .medium)
            let tank = assets.tank(state)
            tank.root.name = "tank_\(i)"
            tank.hull.name = "hull"; tank.turret.name = "turret"
            for (j, shoe) in tank.shoes.enumerated() { shoe.entity.name = "shoe_\(j)" }
            tank.health.isEnabled = false; tank.reload.isEnabled = false
            world.root.addChild(tank.root); tanks.append(tank)
        }
        for i in 0..<100 {
            let shell = assets.sphere(0.07, assets.cream, at: .zero)
            shell.name = "shell_\(i)"; shells.append(shell); world.root.addChild(shell)
        }
        animate(time: 0)
        try exportFixture()
        for i in 0..<32 {
            let path = "\(BattlefieldBenchmarkOptions.fixture)/fog_\(i).png"
            if fm.fileExists(atPath: path) {
                fogFrames.append(try await TextureResource(contentsOf: URL(fileURLWithPath: path)))
            }
        }
        if !fogFrames.isEmpty {
            var material = UnlitMaterial()
            material.color = .init(tint: .white, texture: .init(fogFrames[0]))
            material.blending = .transparent(opacity: .init(floatLiteral: 1))
            fog.model = .init(mesh: .generatePlane(width: 64, depth: 64), materials: [material])
            fog.position = [32, 1.4, -32]
            world.root.addChild(fog)
        }
        if BattlefieldBenchmarkOptions.particles { try await makeEffects() }
        let url = URL(fileURLWithPath: "\(BattlefieldBenchmarkOptions.output)/frames.csv")
        fm.createFile(atPath: url.path, contents: Data("elapsed_s,interval_ms,update_ms,width_px,height_px,thermal,active\n".utf8))
        report = try FileHandle(forWritingTo: url)
        try report?.seekToEnd()
    }

    private func animate(time: Double) {
        let t = Float(time)
        for (i, tank) in tanks.enumerated() {
            let f = Float(i)
            tank.root.position = [18 + Float(i % 8) * 4 + sin(t * 0.18 + f) * 1.5,
                                  0, -22 - Float(i / 8) * 6 + cos(t * 0.18 + f) * 1.5]
            tank.hull.orientation = simd_quatf(angle: -t * 0.18 - f, axis: [0, 1, 0])
            tank.turret.orientation = simd_quatf(angle: sin(t * 0.2 + f) * 1.5, axis: [0, 1, 0])
            for shoe in tank.shoes {
                let angle = (shoe.phase + t * 0.27 / 2.8) * .pi * 2
                shoe.entity.position = [shoe.side * 0.5, 0.22 + cos(angle) * 0.17, sin(angle) * 0.68]
                shoe.entity.orientation = simd_quatf(angle: -angle, axis: [1, 0, 0])
            }
        }
        for (i, shell) in shells.enumerated() {
            let phase = (t * 0.3 + Float(i) / 100).truncatingRemainder(dividingBy: 1)
            shell.position = [17 + phase * 31, 0.72, -20 - Float(i % 10) * 2.5]
        }
        world.camera.width = 48
        world.camera.target = [32 + sin(t * 0.04) * 2, 0, -32 + cos(t * 0.04) * 2]
        world.cameraEntity.components.set(ProjectiveTransformCameraComponent(projectionMatrix: world.camera.projectionMatrix(viewport: viewport)))
        world.cameraEntity.look(at: world.camera.target, from: world.camera.eye, relativeTo: nil)
    }

    func step() {
        guard start > 0 else {
            if NSApp.isActive { start = CACurrentMediaTime(); print("BENCHMARK_FOREGROUND_START") }
            return
        }
        let now = CACurrentMediaTime(), time = now - start
        let delta = last == 0 ? 1.0 / 60 : now - last
        last = now
        animate(time: time)
        let nextFog = Int(time * 10) % 32
        if nextFog != fogFrame, fogFrames.count == 32 {
            fogFrame = nextFog
            var material = UnlitMaterial()
            material.color = .init(tint: .white, texture: .init(fogFrames[nextFog]))
            material.blending = .transparent(opacity: .init(floatLiteral: 1))
            fog.model?.materials = [material]
        }
        let blast = Int(time * 4)
        if blast != blastNumber {
            blastNumber = blast
            if !emitters.isEmpty {
                let pair = emitters[blast % emitters.count]
                pair.0.position = [20 + Float(blast * 7 % 25), 0.8, -23 - Float(blast * 11 % 20)]
                pair.1.position = pair.0.position
                for entity in [pair.0, pair.1] {
                    if var emitter = entity.components[ParticleEmitterComponent.self] {
                        emitter.burst(); entity.components.set(emitter)
                    }
                }
                let shot = shotEmitters[blast % shotEmitters.count]
                shot.position = tanks[blast % tanks.count].root.position + [0, 0.72, -1.3]
                if var emitter = shot.components[ParticleEmitterComponent.self] {
                    emitter.burst(); shot.components.set(emitter)
                }
                playSound(index: blast, position: pair.0.position)
            }
        }
        if BattlefieldBenchmarkOptions.background, time > BattlefieldBenchmarkOptions.seconds - 30, !hidden {
            hidden = true; NSApp.hide(nil)
        }
        let scale = NSApp.windows.first?.backingScaleFactor ?? 2
        let line = "\(time),\(delta * 1000),\((CACurrentMediaTime() - now) * 1000),\(viewport.width * scale),\(viewport.height * scale),\(ProcessInfo.processInfo.thermalState.rawValue),\(NSApp.isActive ? 1 : 0)\n"
        try? report?.write(contentsOf: Data(line.utf8))
        frame += 1
        if time >= BattlefieldBenchmarkOptions.seconds {
            try? report?.close(); subscription?.cancel(); world.stop()
            print("BENCHMARK_DONE frames=\(frame) seconds=\(time)")
            NSApp.terminate(nil)
        }
    }

    private func makeEffects() async throws {
        let spark = try await TextureResource(contentsOf: URL(fileURLWithPath: "\(BattlefieldBenchmarkOptions.fixture)/spark.png"))
        let smoke = try await TextureResource(contentsOf: URL(fileURLWithPath: "\(BattlefieldBenchmarkOptions.fixture)/smoke.png"))
        func emitter(image: TextureResource, count: Int, life: Double, speed: Float, size: Float, gravity: Float) -> Entity {
            let entity = Entity()
            var p = ParticleEmitterComponent()
            p.isEmitting = false; p.burstCount = count; p.burstCountVariation = 0
            p.emitterShape = .point; p.birthDirection = .world
            p.emissionDirection = [0, 1, 0]; p.speed = speed; p.speedVariation = speed * 0.4
            p.mainEmitter.birthRate = 0; p.mainEmitter.lifeSpan = life; p.mainEmitter.lifeSpanVariation = 0
            p.mainEmitter.size = size; p.mainEmitter.sizeVariation = 0
            p.mainEmitter.spreadingAngle = .pi / 2
            p.mainEmitter.acceleration = [0, gravity, 0]
            p.mainEmitter.image = image; p.mainEmitter.isLightingEnabled = false
            p.mainEmitter.opacityCurve = .linearFadeOut
            p.mainEmitter.blendMode = .alpha
            p.mainEmitter.sizeMultiplierAtEndOfLifespan = gravity < 0 ? 0.2 : 2
            let color = gravity > 0 ? NSColor(calibratedRed: 0.33, green: 0.31, blue: 0.28, alpha: 1) :
                NSColor(calibratedRed: 1, green: 0.67, blue: 0.18, alpha: 1)
            p.mainEmitter.color = .constant(.single(color))
            entity.components.set(p); world.root.addChild(entity)
            return entity
        }
        for _ in 0..<16 {
            emitters.append((emitter(image: spark, count: 256, life: 1.2, speed: 3, size: 0.15, gravity: -3),
                             emitter(image: smoke, count: 96, life: 3, speed: 0.7, size: 0.7, gravity: 0.1)))
        }
        for _ in 0..<16 { shotEmitters.append(emitter(image: spark, count: 32, life: 0.25, speed: 2, size: 0.12, gravity: 0)) }
    }

    private func playSound(index: Int, position: SIMD3<Float>) {
        audio.removeAll { !$0.isPlaying }
        let url = URL(fileURLWithPath: "\(BattlefieldBenchmarkOptions.fixture)/\(index % 2 == 0 ? "explosion" : "shot").wav")
        guard let voice = try? AVAudioPlayer(contentsOf: url) else { return }
        let distance = simd_length(position - world.camera.target)
        voice.volume = 0.12 * max(0, 1 - distance / 40)
        voice.pan = max(-1, min(1, (position.x - 32) / 18))
        voice.play(); audio.append(voice)
    }

    private func exportFixture() throws {
        var meshes: [[String: Any]] = [], nodes: [[String: Any]] = []
        var meshIDs: [ObjectIdentifier: Int] = [:]
        // Keep resources alive while using ObjectIdentifier; recycled wrapper addresses
        // must never alias unrelated terrain meshes in the exported fixture.
        var retainedMeshes: [MeshResource] = []
        func floats(_ matrix: simd_float4x4) -> [Float] { (0..<4).flatMap { c in (0..<4).map { matrix[c][$0] } } }
        func visit(_ entity: Entity, parent: Int) {
            guard entity.isEnabled, entity !== world.cameraEntity,
                  entity.components[DirectionalLightComponent.self] == nil else { return }
            let index = nodes.count
            var node: [String: Any] = ["name": entity.name, "parent": parent, "transform": floats(entity.transform.matrix)]
            if let model = entity.components[ModelComponent.self] {
                let key = ObjectIdentifier(model.mesh)
                let meshID: Int
                if let cached = meshIDs[key] { meshID = cached } else {
                    meshID = meshes.count; meshIDs[key] = meshID
                    retainedMeshes.append(model.mesh)
                    var parts: [[String: Any]] = []
                    for meshModel in model.mesh.contents.models {
                        for part in meshModel.parts {
                            guard let indices = part.triangleIndices else { continue }
                            parts.append(["positions": part.positions.elements.flatMap { [$0.x, $0.y, $0.z] },
                                          "normals": part.normals?.elements.flatMap { [$0.x, $0.y, $0.z] } ?? [],
                                          "uv": part.textureCoordinates?.elements.flatMap { [$0.x, $0.y] } ?? [],
                                          "indices": Array(indices.elements), "material": part.materialIndex])
                        }
                    }
                    meshes.append(["parts": parts])
                }
                node["mesh"] = meshID
                node["materials"] = model.materials.map { material -> [String: Any] in
                    if let pbr = material as? PhysicallyBasedMaterial {
                        let c = pbr.baseColor.tint.usingColorSpace(.sRGB) ?? .gray
                        return ["color": [c.redComponent, c.greenComponent, c.blueComponent, c.alphaComponent],
                                "metallic": pbr.metallic.scale, "roughness": pbr.roughness.scale,
                                "ground_texture": pbr.baseColor.texture != nil]
                    }
                    return ["color": [0, 0, 0, 0], "unlit": true]
                }
            }
            nodes.append(node)
            for child in entity.children { visit(child, parent: index) }
        }
        visit(world.root, parent: -1)
        let fixture: [String: Any] = ["version": 1, "map_width": 64, "map_height": 64, "camera_width": 48,
            "mesh_mode": BattlefieldBenchmarkOptions.environment["INC2_BENCH_MESH_MODE"] ?? "original",
            "tanks": 32, "shells": 100, "meshes": meshes, "nodes": nodes,
            "terrain": Incursion2Battlefield.generate().terrain.map(\.rawValue)]
        let data = try JSONSerialization.data(withJSONObject: fixture, options: [.sortedKeys])
        try data.write(to: URL(fileURLWithPath: "\(BattlefieldBenchmarkOptions.fixture)/scene.json"))
        print("FIXTURE nodes=\(nodes.count) meshes=\(meshes.count) bytes=\(data.count)")
    }
}
