import AppKit
import RealityKit

@MainActor
final class Battlefield3DWorld {
    let root = Entity()
    let cameraEntity = Entity()
    var camera = Battlefield3DCamera()
    var viewport = CGSize(width: 1280, height: 800)
    let localPlayerIndex: Int
    private let assets = Battlefield3DAssets()
    private let terrainRoot = Entity()
    private let fogPlane = ModelEntity()
    private let effects = Entity()
    private var fogTexture: TextureResource?
    private var fogUpload: Task<Void, Never>?
    private var pendingFogMask: (TankArenaFogOfWarModel, Int, Int)?
    private var fog = TankArenaFogOfWarModel()
    private var tanks: [Int: Battlefield3DAssets.TankModel] = [:]
    private var props: [Int: Entity] = [:]
    private var propTypes: [Int: TankArenaTileType] = [:]
    private var fadedTrees: Set<Int> = []
    private var pillboxes: [Int: Entity] = [:]
    private var pickups: [Int: Entity] = [:]
    private var mines: [Int: Entity] = [:]
    private var projectiles: [Int: Entity] = [:]
    private var smokeClouds: [Int: Entity] = [:]
    private var radarPings: [Int: Entity] = [:]
    private var artilleryStrikes: [Int: Entity] = [:]
    private var pillboxOwners: [Int: Int] = [:]
    private var effectLife: [(Entity, Double)] = []
    private var previousSnapshot: TankArenaSnapshot?
    private let audio = TankArenaAudio()
    private let reticle = Entity()

    init(localPlayerIndex: Int) { self.localPlayerIndex = localPlayerIndex }

    func load(_ snapshot: TankArenaSnapshot) async throws {
        try await assets.load()
        root.addChild(terrainRoot); root.addChild(effects); root.addChild(cameraEntity)
        cameraEntity.components.set(ProjectiveTransformCameraComponent(projectionMatrix: camera.projectionMatrix(viewport: viewport)))
        let sun = DirectionalLight()
        sun.light.color = .init(calibratedRed: 1, green: 0.91, blue: 0.75, alpha: 1)
        sun.light.intensity = 8_000
        sun.shadow = .init(shadowProjection: .automatic(maximumDistance: 70), depthBias: 1)
        sun.look(at: [32, 0, -32], from: [9, 35, -10], relativeTo: nil)
        root.addChild(sun)
        let fill = DirectionalLight(); fill.light.color = .init(calibratedRed: 0.65, green: 0.78, blue: 1, alpha: 1)
        fill.light.intensity = 800; fill.look(at: .zero, from: [10, 12, -15], relativeTo: nil); root.addChild(fill)
        try await buildGround(snapshot)
        // Build static models during the loading screen so a first radar reveal does not
        // instantiate thousands of model entities during active combat.
        for index in snapshot.terrain.indices {
            if let prop = makeProp(snapshot.terrain[index], index: index, snapshot: snapshot) {
                prop.isEnabled = false
                root.addChild(prop); props[index] = prop; propTypes[index] = snapshot.terrain[index]
            }
            if index.isMultiple(of: 32) { try Task.checkCancellation(); await Task.yield() }
        }
        fog.ingest(snapshot, playerIndex: localPlayerIndex)
        let initialFog = fog, width = Int(snapshot.arenaSize.x), height = Int(snapshot.arenaSize.y)
        let initialImage = await Task.detached(priority: .userInitiated) { Self.fogImage(initialFog, width: width, height: height) }.value
        if let image = initialImage {
            fogTexture = try await TextureResource(image: image, options: .init(semantic: .color))
        }
        var fogMaterial = UnlitMaterial()
        fogMaterial.color = .init(tint: .white, texture: fogTexture.map { .init($0) })
        fogMaterial.blending = .transparent(opacity: .init(floatLiteral: 1))
        fogPlane.model = .init(mesh: .generatePlane(width: Float(snapshot.arenaSize.x), depth: Float(snapshot.arenaSize.y)), materials: [fogMaterial])
        fogPlane.position = [Float(snapshot.arenaSize.x) / 2, 0.10, -Float(snapshot.arenaSize.y) / 2]
        root.addChild(fogPlane)
        for x: Float in [-0.17, 0.17] { reticle.addChild(assets.box([0.08, 0.025, 0.025], assets.cream, at: [x, 0, 0])) }
        for z: Float in [-0.17, 0.17] { reticle.addChild(assets.box([0.025, 0.025, 0.08], assets.cream, at: [0, 0, z])) }
        root.addChild(reticle)
        if let tank = snapshot.tanks.first(where: { $0.playerIndex == localPlayerIndex }) { camera.target = point(tank.position) }
        consume(snapshot)
        render(snapshot, delta: 0, aimScreen: nil)
    }

    private func buildGround(_ snapshot: TankArenaSnapshot) async throws {
        let width = Int(snapshot.arenaSize.x)
        let groups = Dictionary(grouping: snapshot.terrain.indices) { index in
            let type = snapshot.terrain[index]
            return type == .wall || type == .rock || type == .barricade ? TankArenaTileType.groundA : type
        }
        for (type, indices) in groups {
            var positions: [SIMD3<Float>] = [], uvs: [SIMD2<Float>] = [], triangles: [UInt32] = []
            for index in indices {
                let x = Float(index % width), y = Float(index / width), h: Float = type == .water ? -0.30 : 0
                let base = UInt32(positions.count)
                positions += [[x, h, -y], [x + 1, h, -y], [x + 1, h, -y - 1], [x, h, -y - 1]]
                uvs += [[x / 6, y / 6], [(x + 1) / 6, y / 6], [(x + 1) / 6, (y + 1) / 6], [x / 6, (y + 1) / 6]]
                triangles += [base, base + 1, base + 2, base, base + 2, base + 3]
            }
            var descriptor = MeshDescriptor(name: "terrain-\(type.rawValue)")
            descriptor.positions = .init(positions); descriptor.normals = .init(Array(repeating: [0, 1, 0], count: positions.count))
            descriptor.textureCoordinates = .init(uvs); descriptor.primitives = .triangles(triangles)
            let mesh = try await MeshResource(from: [descriptor])
            terrainRoot.addChild(ModelEntity(mesh: mesh, materials: [assets.terrain(type)]))
        }
        // Recessed water and masonry banks establish real depth without changing collision rules.
        for index in snapshot.terrain.indices where snapshot.terrain[index] == .water {
            let x = index % width, y = index / width
            for dx in [-1, 1] where x + dx >= 0 && x + dx < width {
                let adjacent = snapshot.terrain[index + dx]
                guard adjacent != .water && adjacent != .bridge else { continue }
                let bank = assets.box([0.20, 0.65, 1.02], assets.stone, at: [Float(x) + 0.5 + Float(dx) * 0.45, -0.23, -Float(y) - 0.5])
                terrainRoot.addChild(bank)
            }
        }
    }

    func consume(_ snapshot: TankArenaSnapshot) {
        let oldVisible = fog.visibleTileIndices, oldDiscovered = fog.discoveredTileIndices
        fog.ingest(snapshot, playerIndex: localPlayerIndex)
        if oldVisible != fog.visibleTileIndices || oldDiscovered != fog.discoveredTileIndices { uploadFog(snapshot) }
        for index in fog.discoveredTileIndices {
            let type = fog.rememberedTerrain[index]
            if propTypes[index] != type {
                props[index]?.removeFromParent(); props[index] = nil
                if let prop = makeProp(type, index: index, snapshot: snapshot) {
                    root.addChild(prop); props[index] = prop
                }
                propTypes[index] = type
            }
            if props[index]?.isEnabled == false { props[index]?.isEnabled = true }
            if oldVisible.contains(index) != fog.visibleTileIndices.contains(index) || !oldDiscovered.contains(index) {
                let opacity: Float = fadedTrees.contains(index) ? 0.25 : (fog.visibleTileIndices.contains(index) ? 1 : 0.30)
                props[index]?.components.set(OpacityComponent(opacity: opacity))
            }
        }
        let old = Dictionary((previousSnapshot?.tanks ?? []).map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let listener = snapshot.tanks.first { $0.playerIndex == localPlayerIndex }?.position
        for tank in snapshot.tanks {
            if let before = old[tank.id], tank.reloadTicksRemaining > before.reloadTicksRemaining {
                audio.play(.shot, position: tank.position, listener: listener)
                let direction = SIMD3<Float>(-sin(Float(tank.turretAngle)), 0, -cos(Float(tank.turretAngle)))
                burst(point(tank.position) + direction * 1.3 + [0, 0.72, 0], large: false)
            }
            if tank.playerIndex == localPlayerIndex, let before = old[tank.id] {
                if before.reloadTicksRemaining > 0 && tank.reloadTicksRemaining == 0 { audio.play(.ready) }
                if tank.minesRemaining < before.minesRemaining { audio.play(.mine) }
            }
        }
        let previousImpacts = Set(previousSnapshot?.impacts.map(\.id) ?? [])
        for impact in snapshot.impacts where !previousImpacts.contains(impact.id) {
            burst(point(impact.position) + [0, 0.3, 0], large: true)
            audio.play(.impact, position: impact.position, listener: listener)
        }
        previousSnapshot = snapshot
    }

    private func makeProp(_ type: TankArenaTileType, index: Int, snapshot: TankArenaSnapshot) -> Entity? {
        guard let prop = assets.prop(type, seed: index) else { return nil }
        let width = Int(snapshot.arenaSize.x)
        prop.name = "terrain-\(index)"
        prop.position = [Float(index % width) + 0.5, 0, -Float(index / width) - 0.5]
        if type == .bridge {
            for dy in [-1, 1] {
                let neighbor = index + dy * width
                guard snapshot.terrain.indices.contains(neighbor), snapshot.terrain[neighbor] == .water else { continue }
                prop.addChild(assets.box([1.02, 0.19, 0.10], assets.stone, at: [0, 0.09, Float(-dy) * 0.48]))
                prop.addChild(assets.box([0.18, 0.45, 0.16], assets.stone, at: [0, -0.23, Float(-dy) * 0.4]))
            }
        }
        return prop
    }

    func render(_ snapshot: TankArenaSnapshot, delta: Double, aimScreen: CGPoint?) {
        let ids = Set(snapshot.tanks.map(\.id))
        for (id, model) in tanks where !ids.contains(id) { model.root.isEnabled = false }
        for tank in snapshot.tanks {
            if tanks[tank.id] == nil { let model = assets.tank(tank); tanks[tank.id] = model; root.addChild(model.root) }
            guard var model = tanks[tank.id] else { continue }
            model.root.isEnabled = tank.isAlive
            model.root.position = point(tank.position)
            let previousAngle = model.hull.orientation.angle * model.hull.orientation.axis.y
            let arc = atan2(sin(Float(tank.bodyAngle) - previousAngle), cos(Float(tank.bodyAngle) - previousAngle))
            model.hull.orientation = simd_quatf(angle: Float(tank.bodyAngle), axis: [0, 1, 0])
            model.turret.orientation = simd_quatf(angle: Float(tank.turretAngle), axis: [0, 1, 0])
            model.leftTravel += Float(tank.currentSpeed * delta) - arc * 0.5
            model.rightTravel += Float(tank.currentSpeed * delta) + arc * 0.5
            for shoe in model.shoes {
                let travel = shoe.side < 0 ? model.leftTravel : model.rightTravel
                let angle = (shoe.phase + travel / 2.8) * .pi * 2
                shoe.entity.position = [shoe.side * 0.5, 0.22 + cos(angle) * 0.17, sin(angle) * 0.68]
                shoe.entity.orientation = simd_quatf(angle: -angle, axis: [1, 0, 0])
            }
            model.health.scale.x = max(0.001, Float(tank.health) / Float(max(1, tank.maxHealth)))
            model.health.position = camera.groundBack * 1.05 + [0, 0.13, 0]
            model.health.orientation = simd_quatf(angle: camera.azimuth, axis: [0, 1, 0])
            model.reload.isEnabled = tank.playerIndex == localPlayerIndex
            model.reload.scale.x = max(0.001, Float(snapshot.reloadProgressByPlayerIndex[tank.playerIndex] ?? 1))
            model.reload.position = camera.groundBack * 1.19 + [0, 0.13, 0]
            model.reload.orientation = model.health.orientation
            tanks[tank.id] = model
            if tank.playerIndex == localPlayerIndex {
                let target = point(tank.position)
                camera.target += (target - camera.target) * Float(1 - exp(-delta * 7))
            }
        }
        let nearbyTrees = Set(props.compactMap { index, prop in
            propTypes[index] == .forest && simd_length(prop.position - camera.target) < 1.7 ? index : nil
        })
        for index in fadedTrees.symmetricDifference(nearbyTrees) {
            let opacity: Float = nearbyTrees.contains(index) ? 0.25 : (fog.visibleTileIndices.contains(index) ? 1 : 0.30)
            props[index]?.components.set(OpacityComponent(opacity: opacity))
        }
        fadedTrees = nearbyTrees
        renderObjects(snapshot)
        renderAbilities(snapshot)
        for index in effectLife.indices.reversed() {
            effectLife[index].1 -= delta
            let (entity, life) = effectLife[index]
            let tile = Int(-entity.position.z) * Int(snapshot.arenaSize.x) + Int(entity.position.x)
            entity.isEnabled = fog.visibleTileIndices.contains(tile)
            entity.scale *= 1 + Float(delta) * 2
            entity.components.set(OpacityComponent(opacity: Float(max(0, life / 0.45))))
            if life <= 0 { entity.removeFromParent(); effectLife.remove(at: index) }
        }
        cameraEntity.components.set(ProjectiveTransformCameraComponent(projectionMatrix: camera.projectionMatrix(viewport: viewport)))
        cameraEntity.look(at: camera.target, from: camera.eye, relativeTo: nil)
        // Resolve the marker after camera following so it stays under the cursor while moving.
        let aim = aimScreen.map { camera.groundPoint(screen: $0, viewport: viewport, planeHeight: Battlefield3DAiming.firingHeight) }
        reticle.isEnabled = aim != nil
        if let aim { reticle.position = point(aim) + [0, Battlefield3DAiming.firingHeight, 0] }
    }

    private func renderObjects(_ snapshot: TankArenaSnapshot) {
        let visiblePillboxes = Set(snapshot.pillboxes.map(\.id))
        for state in fog.rememberedPillboxes.values {
            let model = pillboxes[state.id] ?? assets.pillbox()
            if model.parent == nil { root.addChild(model); pillboxes[state.id] = model }
            model.position = point(state.position); model.isEnabled = state.health > 0
            model.components.set(OpacityComponent(opacity: visiblePillboxes.contains(state.id) ? 1 : 0.3))
            model.findEntity(named: "turret")?.orientation = simd_quatf(angle: Float(state.turretAngle), axis: [0, 1, 0])
            if pillboxOwners[state.id] != state.ownerPlayerIndex {
                let color = state.ownerPlayerIndex == 0 ? NSColor.lightGray : TankArenaArt.color(state.ownerPlayerIndex)
                if let owner = model.findEntity(named: "owner") as? ModelEntity { owner.model?.materials = [Battlefield3DAssets.material(color)] }
                pillboxOwners[state.id] = state.ownerPlayerIndex
            }
        }
        let pickupIDs = Set(snapshot.pickups.filter(\.isActive).map(\.id))
        for (id, node) in pickups where !pickupIDs.contains(id) { node.isEnabled = false }
        for item in snapshot.pickups where item.isActive {
            let node = pickups[item.id] ?? assets.pickup(item.type)
            if node.parent == nil { root.addChild(node); pickups[item.id] = node }
            node.position = point(item.position); node.isEnabled = true
        }
        let mineIDs = Set(snapshot.mines.map(\.id))
        for id in Set(mines.keys).subtracting(mineIDs) { mines.removeValue(forKey: id)?.removeFromParent() }
        for mine in snapshot.mines {
            let node = mines[mine.id] ?? assets.cylinder(0.18, 0.08, assets.steel)
            if node.parent == nil { root.addChild(node); mines[mine.id] = node }
            node.position = point(mine.position) + [0, 0.15, 0]
            let tile = Int(mine.position.y) * Int(snapshot.arenaSize.x) + Int(mine.position.x)
            node.isEnabled = fog.visibleTileIndices.contains(tile)
        }
        let projectileIDs = Set(snapshot.projectiles.map(\.id))
        for id in Set(projectiles.keys).subtracting(projectileIDs) { projectiles.removeValue(forKey: id)?.removeFromParent() }
        for shell in snapshot.projectiles {
            let node = projectiles[shell.id] ?? assets.sphere(0.055, assets.cream, at: .zero)
            if node.parent == nil { effects.addChild(node); projectiles[shell.id] = node }
            node.position = point(shell.position) + [0, Battlefield3DAiming.firingHeight, 0]
        }
    }

    private func renderAbilities(_ snapshot: TankArenaSnapshot) {
        let smokeIDs = Set(snapshot.smokeClouds.map(\.id))
        for id in Set(smokeClouds.keys).subtracting(smokeIDs) { smokeClouds.removeValue(forKey: id)?.removeFromParent() }
        for state in snapshot.smokeClouds {
            let node = smokeClouds[state.id] ?? assets.smoke()
            if node.parent == nil { root.addChild(node); smokeClouds[state.id] = node }
            node.position = point(state.position)
            node.scale = .init(repeating: Float(state.radiusTiles / 3))
            node.components.set(OpacityComponent(opacity: min(0.55, Float(state.lifeTicksRemaining) / 60)))
        }
        let radarIDs = Set(snapshot.radarPings.map(\.id))
        for id in Set(radarPings.keys).subtracting(radarIDs) { radarPings.removeValue(forKey: id)?.removeFromParent() }
        for state in snapshot.radarPings where state.ownerPlayerIndex == localPlayerIndex {
            let node = radarPings[state.id] ?? assets.ring(radius: Float(state.radiusTiles), color: .systemCyan)
            if node.parent == nil { root.addChild(node); radarPings[state.id] = node }
            node.position = point(state.position)
            let pulse: Float = TankArenaRuntimeSettings.shared.reducedEffects ? 1 : 0.2 + Float(snapshot.tick % 60) / 75
            node.scale = [pulse, 1, pulse]
            node.components.set(OpacityComponent(opacity: 0.5))
        }
        let strikeIDs = Set(snapshot.artilleryStrikes.map(\.id))
        for id in Set(artilleryStrikes.keys).subtracting(strikeIDs) { artilleryStrikes.removeValue(forKey: id)?.removeFromParent() }
        for state in snapshot.artilleryStrikes {
            let node = artilleryStrikes[state.id] ?? assets.ring(radius: Float(state.radiusTiles), color: .systemOrange)
            if node.parent == nil { root.addChild(node); artilleryStrikes[state.id] = node }
            node.position = point(state.targetPosition)
        }
    }

    private func burst(_ position: SIMD3<Float>, large: Bool) {
        var material = UnlitMaterial(); material.color = .init(tint: .init(calibratedRed: 1, green: 0.55, blue: 0.09, alpha: 1))
        let entity = ModelEntity(mesh: .generateSphere(radius: large ? 0.18 : 0.10), materials: [material])
        entity.position = position; effects.addChild(entity); effectLife.append((entity, 0.45))
        if !TankArenaRuntimeSettings.shared.reducedEffects {
            let light = PointLight(); light.light.color = .orange; light.light.intensity = 600; light.light.attenuationRadius = 3
            entity.addChild(light)
        }
    }

    nonisolated private static func fogImage(_ fog: TankArenaFogOfWarModel, width: Int, height: Int) -> CGImage? {
        var pixels = fog.maskRGBA(width: width, height: height)
        return CGContext(data: &pixels, width: width * 4, height: height * 4, bitsPerComponent: 8,
                         bytesPerRow: width * 16, space: CGColorSpaceCreateDeviceRGB(),
                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
    }
    private func uploadFog(_ snapshot: TankArenaSnapshot) {
        pendingFogMask = (fog, Int(snapshot.arenaSize.x), Int(snapshot.arenaSize.y))
        guard fogUpload == nil else { return }
        fogUpload = Task { [weak self] in
            guard let self else { return }
            defer { fogUpload = nil }
            while let (model, width, height) = pendingFogMask, !Task.isCancelled {
                pendingFogMask = nil
                let image = await Task.detached(priority: .userInitiated) { Self.fogImage(model, width: width, height: height) }.value
                guard !Task.isCancelled, let image else { return }
                do { try await fogTexture?.replace(using: image, options: .init(semantic: .color)) }
                catch { assertionFailure("Fog texture update failed: \(error)") }
            }
        }
    }
    func stop() { fogUpload?.cancel(); fogUpload = nil; pendingFogMask = nil; audio.stop() }
    private func point(_ position: TankArenaVector2) -> SIMD3<Float> { [Float(position.x), 0, -Float(position.y)] }
}
