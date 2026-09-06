import AppKit
import SpriteKit

@MainActor
final class TankArenaBattlefieldRenderer {
    private struct TankNodes {
        let root: SKNode
        let hull: SKSpriteNode
        let turret: SKSpriteNode
        let flash: SKSpriteNode
        let health: SKSpriteNode
        let reload: SKSpriteNode?
        let gunStatus: SKLabelNode?
        let label: SKLabelNode
        let tracks: TankArenaTrackAnimator
    }
    private unowned let scene: TankArenaScene
    private let localPlayerIndex: Int
    private let world = SKNode()
    private let terrainLayer = SKNode()
    private let propsLayer = SKNode()
    private let units = SKNode()
    private let effects = SKNode()
    private let camera = SKCameraNode()
    private let reticle = SKShapeNode(circleOfRadius: 12)
    private let minimap = TankArenaMinimap()
    private let audio = TankArenaAudio()
    private var tiles: [Int: SKSpriteNode] = [:]
    private var walls: [Int: SKNode] = [:]
    private var cachedTerrain: [TankArenaTileType] = []
    private var tanks: [Int: TankNodes] = [:]
    private var projectiles: [Int: SKSpriteNode] = [:]
    private var pickups: [Int: SKNode] = [:]
    private var mines: [Int: SKSpriteNode] = [:]
    private var pillboxes: [Int: SKNode] = [:]
    private var abilityNodes: [String: SKNode] = [:]
    private var oldSnapshot: TankArenaSnapshot?
    private var fog = TankArenaFogOfWarModel()
    private let fogSprite = SKSpriteNode()
    private var fogDirty = true
    private var discovered = Set<Int>()
    private var visible = Set<Int>()
    private var knownPillboxes = Set<Int>()
    private var foliage: [Int: SKNode] = [:]
    private var cameraReady = false
    private var shake: CGFloat = 0
    private var elapsed = 0.0
    private var lastConsumedTick = -1

    private let tile = TankArenaScene.tileSize
    init(scene: TankArenaScene, localPlayerIndex: Int) {
        self.scene = scene
        self.localPlayerIndex = localPlayerIndex
        scene.addChild(world)
        world.addChild(terrainLayer); world.addChild(propsLayer); world.addChild(units); world.addChild(effects)
        terrainLayer.zPosition = 0; propsLayer.zPosition = 5; units.zPosition = 20; effects.zPosition = 40
        scene.addChild(camera); scene.camera = camera
        camera.addChild(minimap.rootNode)
        reticle.strokeColor = .white; reticle.lineWidth = 1.4; reticle.fillColor = .clear; reticle.zPosition = 80
        for angle in [0.0, .pi / 2, .pi, .pi * 1.5] {
            let line = SKShapeNode(rectOf: CGSize(width: 7, height: 1.5))
            line.position = CGPoint(x: cos(angle) * 16, y: sin(angle) * 16)
            line.zRotation = angle; line.fillColor = .white; line.strokeColor = .clear
            reticle.addChild(line)
        }
        world.addChild(reticle)
        reticle.zPosition = 100
        fogSprite.anchorPoint = .zero
        fogSprite.zPosition = 90
        world.addChild(fogSprite)
    }
    func stopAudio() { audio.stop() }

    func consume(_ snapshot: TankArenaSnapshot) {
        guard snapshot.tick != lastConsumedTick else { return }
        lastConsumedTick = snapshot.tick
        fog.ingest(snapshot, playerIndex: localPlayerIndex)
        fogDirty = fogDirty || visible != fog.visibleTileIndices || discovered != fog.discoveredTileIndices
        visible = fog.visibleTileIndices
        discovered = fog.discoveredTileIndices
        let listener = snapshot.tanks.first { $0.playerIndex == localPlayerIndex }?.position
        let oldTanks = Dictionary((oldSnapshot?.tanks ?? []).map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        for tank in snapshot.tanks {
            guard let old = oldTanks[tank.id] else { continue }
            if tank.isAlive && tank.reloadTicksRemaining > old.reloadTicksRemaining {
                if isVisible(tank.position, snapshot) || tank.playerIndex == localPlayerIndex {
                    tanks[tank.id]?.flash.run(.sequence([.fadeAlpha(to: 1, duration: 0), .fadeOut(withDuration: 0.10)]))
                    tanks[tank.id]?.turret.run(.sequence([.moveBy(x: 0, y: -3, duration: 0.04), .move(to: .zero, duration: 0.10)]), withKey: "recoil")
                }
                if isVisible(tank.position, snapshot) || tank.playerIndex == localPlayerIndex {
                    audio.play(.shot, position: tank.position, listener: listener)
                }
            }
            if old.isAlive && !tank.isAlive && (tank.playerIndex == localPlayerIndex || isVisible(tank.position, snapshot)) {
                explosion(at: tank.position, scale: 1.7)
                let wreck = sprite(TankArenaArt.item(11), width: tile * 1.6)
                wreck.position = point(tank.position); wreck.zRotation = CGFloat(tank.bodyAngle)
                propsLayer.addChild(wreck)
                wreck.run(.sequence([.wait(forDuration: 4), .fadeOut(withDuration: 2), .removeFromParent()]))
                audio.play(.explosion, position: tank.position, listener: listener)
                if tank.playerIndex == localPlayerIndex { shake = 9 }
            }
            if tank.playerIndex == localPlayerIndex {
                if tank.health < old.health { shake = max(shake, 4) }
                if old.reloadTicksRemaining > 0 && tank.reloadTicksRemaining == 0 { audio.play(.ready) }
                if tank.minesRemaining < old.minesRemaining { audio.play(.mine) }
            }
            if tank.isAlive, isVisible(tank.position, snapshot), abs(tank.currentSpeed) > 0.2, snapshot.tick.isMultiple(of: 4) {
                trackMark(tank)
            }
        }
        let oldImpactIDs = Set(oldSnapshot?.impacts.map(\.id) ?? [])
        for impact in snapshot.impacts where !oldImpactIDs.contains(impact.id) {
            guard isVisible(impact.position, snapshot) else { continue }
            let large = [.explosion, .mineDetonation, .nuke, .artillery].contains(impact.type)
            explosion(at: impact.position, scale: large ? 1.3 : 0.45)
            audio.play(large ? .explosion : .impact, position: impact.position, listener: listener)
        }
        let oldPickups = Dictionary((oldSnapshot?.pickups ?? []).map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        for pickup in snapshot.pickups where !pickup.isActive && oldPickups[pickup.id]?.isActive == true {
            if let listener, (listener - pickup.position).length < 1.5 { audio.play(.pickup) }
        }
        oldSnapshot = snapshot
    }

    func render(_ snapshot: TankArenaSnapshot, delta: TimeInterval, reticle target: CGPoint?) {
        elapsed += delta
        var remembered = snapshot
        remembered.terrain = fog.rememberedTerrain.isEmpty ? snapshot.terrain : fog.rememberedTerrain
        remembered.pillboxes = fog.rememberedPillboxes.values.sorted { $0.id < $1.id }
        updateTerrain(remembered)
        updateFog(snapshot)
        updateTanks(snapshot, delta: delta)
        updateProjectiles(snapshot)
        updatePickups(snapshot)
        updateMines(snapshot)
        updatePillboxes(remembered)
        updateAbilities(snapshot)
        updateCamera(snapshot, delta: delta)
        if let local = snapshot.tanks.first(where: { $0.playerIndex == localPlayerIndex }) {
            let localPoint = point(local.position)
            for canopy in foliage.values {
                let distance = hypot(canopy.position.x - localPoint.x, canopy.position.y - localPoint.y)
                canopy.alpha = distance < tile * 1.6 ? 0.40 : 1
            }
        }
        if let target {
            reticle.isHidden = false
            reticle.position = target
            let scale = camera.xScale
            reticle.setScale(scale)
            let ready = (snapshot.reloadProgressByPlayerIndex[localPlayerIndex] ?? 1) >= 1
            reticle.strokeColor = ready ? .white : NSColor(calibratedRed: 1, green: 0.72, blue: 0.24, alpha: 1)
        } else { reticle.isHidden = true }
        minimap.update(snapshot: remembered, localPlayerIndex: localPlayerIndex,
            discoveredTiles: discovered, visibleTiles: visible,
            discoveredPillboxIDs: knownPillboxes, cameraScale: camera.xScale, viewSize: scene.size)
        minimap.rootNode.isHidden = !TankArenaRuntimeSettings.shared.showMinimap
        if effects.children.count > 220 { effects.children.prefix(effects.children.count - 220).forEach { $0.removeFromParent() } }
    }

    private func updateFog(_ snapshot: TankArenaSnapshot) {
        guard fogDirty else { return }
        let width = Int(snapshot.arenaSize.x), height = Int(snapshot.arenaSize.y)
        var pixels = fog.maskRGBA(width: width, height: height)
        guard let context = CGContext(data: &pixels, width: width * 4, height: height * 4,
                                      bitsPerComponent: 8, bytesPerRow: width * 16,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let image = context.makeImage() else { return }
        let texture = SKTexture(cgImage: image)
        texture.filteringMode = .linear
        fogSprite.texture = texture
        fogSprite.size = CGSize(width: CGFloat(width) * tile, height: CGFloat(height) * tile)
        fogDirty = false
    }

    private func updateTerrain(_ snapshot: TankArenaSnapshot) {
        let width = Int(snapshot.arenaSize.x)
        for index in snapshot.terrain.indices where cachedTerrain.count != snapshot.terrain.count || cachedTerrain[index] != snapshot.terrain[index] {
            let type = snapshot.terrain[index]
            let position = CGPoint(x: (CGFloat(index % width) + 0.5) * tile, y: (CGFloat(index / width) + 0.5) * tile)
            let node = tiles[index] ?? SKSpriteNode()
            node.texture = TankArenaArt.surface(type, x: index % width, y: index / width)
            node.size = CGSize(width: tile + 0.3, height: tile + 0.3)
            node.position = position
            node.color = NSColor(calibratedRed: 0.30, green: 0.28, blue: 0.22, alpha: 1)
            node.colorBlendFactor = type == .road ? 0.14 : 0
            if node.parent == nil { terrainLayer.addChild(node); tiles[index] = node }
            walls[index]?.removeFromParent(); walls.removeValue(forKey: index)
            if type == .wall {
                let x = index % width, y = index / width
                func wallAt(_ x: Int, _ y: Int) -> Bool {
                    guard x >= 0, y >= 0, x < width, y < Int(snapshot.arenaSize.y) else { return false }
                    return snapshot.terrain[y * width + x] == .wall
                }
                let vertical = (wallAt(x, y - 1) || wallAt(x, y + 1)) && !(wallAt(x - 1, y) && wallAt(x + 1, y))
                let wall = SKSpriteNode(texture: TankArenaArt.wallSegment(vertical ? y : x),
                                        size: CGSize(width: tile + 0.4, height: tile * 1.16))
                wall.position = position
                wall.zRotation = vertical ? .pi / 2 : 0
                propsLayer.addChild(wall); walls[index] = wall
            }
            if type == .barricade {
                let barricade = sprite(TankArenaArt.prop(1), width: tile * 1.5)
                barricade.position = position
                propsLayer.addChild(barricade); walls[index] = barricade
            }
            if type == .rock {
                let rock = sprite(TankArenaArt.atlas("rocks", column: index % 2, row: (index / width) % 2, columns: 2, rows: 2), width: tile * 1.40)
                rock.position = position; rock.zRotation = CGFloat(index % 4) * .pi / 2
                propsLayer.addChild(rock); walls[index] = rock
            }
            if type == .forest && foliage[index] == nil {
                let canopy = sprite(TankArenaArt.prop(index.isMultiple(of: 3) ? 6 : 5), width: tile * 1.65)
                canopy.position = position; canopy.zRotation = CGFloat(index % 11)
                canopy.zPosition = 8
                units.addChild(canopy); foliage[index] = canopy
            }
            if cachedTerrain.isEmpty {
                if type == .water {
                    let x = index % width
                    for edge: CGFloat in [-0.5, 0.5] {
                        let adjacentX = x + (edge < 0 ? -1 : 1)
                        guard adjacentX >= 0, adjacentX < width,
                              snapshot.terrain[(index / width) * width + adjacentX] != .water else { continue }
                        let bank = SKSpriteNode(texture: TankArenaArt.wallSegment(index / width),
                                                size: CGSize(width: tile + 0.5, height: tile * 0.20))
                        bank.zRotation = .pi / 2
                        bank.position = CGPoint(x: position.x + tile * edge, y: position.y)
                        propsLayer.addChild(bank)
                    }
                }
                let hash = (index &* 17 &+ 23) % 37
                if type == .groundC && hash < 12 {
                    let bush = sprite(TankArenaArt.prop(hash.isMultiple(of: 3) ? 6 : 5), width: tile * 1.2)
                    bush.position = position; bush.zRotation = CGFloat(hash) * 0.7
                    propsLayer.addChild(bush)
                }
                if type == .groundA && hash == 1 {
                    let debris = sprite(TankArenaArt.prop(4), width: tile * 0.45)
                    debris.position = position; debris.alpha = 0.6
                    propsLayer.addChild(debris)
                }
            }
        }
        cachedTerrain = snapshot.terrain
    }

    private func updateTanks(_ snapshot: TankArenaSnapshot, delta: Double) {
        let ids = Set(snapshot.tanks.map(\.id))
        for (id, nodes) in tanks where !ids.contains(id) { nodes.root.isHidden = true }
        for tank in snapshot.tanks {
            if tanks[tank.id] == nil { tanks[tank.id] = makeTank(tank) }
            guard let nodes = tanks[tank.id] else { continue }
            nodes.root.isHidden = !tank.isAlive || (tank.playerIndex != localPlayerIndex && !isVisible(tank.position, snapshot))
            nodes.root.position = point(tank.position)
            nodes.tracks.update(tank: tank, delta: delta)
            nodes.hull.zRotation = CGFloat(tank.bodyAngle)
            nodes.turret.zRotation = CGFloat(tank.turretAngle)
            nodes.root.alpha = tank.invulnerabilityTicksRemaining > 0 ? 0.68 + sin(elapsed * 12) * 0.2 : 1
            nodes.health.xScale = max(0, CGFloat(tank.health) / CGFloat(max(1, tank.maxHealth)))
            let gunReady = tank.reloadTicksRemaining == 0
            let reloadProgress = snapshot.reloadProgressByPlayerIndex[tank.playerIndex] ?? (gunReady ? 1 : 0)
            nodes.reload?.xScale = CGFloat(min(1, max(0, reloadProgress)))
            nodes.gunStatus?.text = gunReady ? "READY" : String(format: "%.1fs", Double(tank.reloadTicksRemaining) / 30)
            nodes.label.text = tank.playerIndex == localPlayerIndex ? "YOU" : "P\(tank.playerIndex)"
        }
    }
    private func makeTank(_ tank: TankArenaTankState) -> TankNodes {
        let root = SKNode(); units.addChild(root)
        let color = TankArenaArt.color(tank.playerIndex)
        let ring = SKShapeNode(ellipseOf: CGSize(width: tile * 0.85, height: tile * 0.85))
        ring.strokeColor = color.withAlphaComponent(tank.playerIndex == localPlayerIndex ? 0.8 : 0.35)
        ring.lineWidth = tank.playerIndex == localPlayerIndex ? 2.2 : 1
        ring.fillColor = .black.withAlphaComponent(0.12); ring.zPosition = -2
        root.addChild(ring)
        let hull = sprite(TankArenaArt.hull(tank.tankClass), width: tile * 1.50)
        hull.anchorPoint = TankArenaArt.hullAnchor(tank.tankClass)
        hull.color = color; hull.colorBlendFactor = 0.38; hull.zPosition = 0
        let turret = sprite(TankArenaArt.turret(tank.tankClass), width: tile * 1.50)
        turret.anchorPoint = TankArenaArt.turretAnchor(tank.tankClass)
        turret.color = color; turret.colorBlendFactor = 0.32; turret.zPosition = 2
        root.addChild(hull); root.addChild(turret)
        let flash = sprite(TankArenaArt.item(8), width: tile * 0.52)
        flash.position = CGPoint(x: turret.size.width * turret.anchorPoint.x,
                                 y: turret.size.height * turret.anchorPoint.y + tile * 0.80)
        // Child coordinates are relative to the turret mount, independent of its texture anchor.
        flash.position = CGPoint(x: 0, y: tile * 0.78)
        flash.blendMode = .add; flash.alpha = 0; flash.zPosition = 4
        turret.addChild(flash)
        let isLocal = tank.playerIndex == localPlayerIndex
        let barWidth: CGFloat = isLocal ? 60 : 45
        let back = SKSpriteNode(color: .black.withAlphaComponent(0.7), size: CGSize(width: barWidth + 4, height: 5))
        back.position = CGPoint(x: 0, y: -tile * 0.82); back.zPosition = 5; root.addChild(back)
        let health = SKSpriteNode(color: color, size: CGSize(width: barWidth, height: 3))
        health.anchorPoint = CGPoint(x: 0, y: 0.5); health.position.x = -barWidth / 2
        back.addChild(health)
        var reload: SKSpriteNode?
        var gunStatus: SKLabelNode?
        if isLocal {
            let gold = NSColor(calibratedRed: 1, green: 0.74, blue: 0.29, alpha: 1)
            let plate = SKShapeNode(rectOf: CGSize(width: barWidth + 12, height: 40), cornerRadius: 4)
            plate.fillColor = .black.withAlphaComponent(0.78); plate.strokeColor = .clear
            plate.position = CGPoint(x: 0, y: back.position.y - 14); plate.zPosition = 4
            root.addChild(plate)
            let reloadBack = SKSpriteNode(color: gold.withAlphaComponent(0.20), size: CGSize(width: barWidth, height: 4))
            reloadBack.position = CGPoint(x: 0, y: back.position.y - 10); reloadBack.zPosition = 5
            root.addChild(reloadBack)
            let fill = SKSpriteNode(color: gold, size: reloadBack.size)
            fill.anchorPoint = CGPoint(x: 0, y: 0.5); fill.position.x = -barWidth / 2
            reloadBack.addChild(fill); reload = fill
            let status = SKLabelNode(fontNamed: "AvenirNext-Bold")
            status.fontSize = 12; status.fontColor = gold
            status.position = CGPoint(x: 0, y: back.position.y - 28); status.zPosition = 5
            root.addChild(status); gunStatus = status
        }
        let label = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
        label.fontSize = 11; label.fontColor = color
        label.position = CGPoint(x: 0, y: isLocal ? back.position.y + 8 : -tile * 1.03)
        label.zPosition = 5; root.addChild(label)
        return TankNodes(root: root, hull: hull, turret: turret, flash: flash, health: health,
                         reload: reload, gunStatus: gunStatus, label: label,
                         tracks: TankArenaTrackAnimator(hull: hull, tankClass: tank.tankClass))
    }

    private func updateProjectiles(_ snapshot: TankArenaSnapshot) {
        let ids = Set(snapshot.projectiles.map(\.id))
        for id in Set(projectiles.keys).subtracting(ids) { projectiles.removeValue(forKey: id)?.removeFromParent() }
        for projectile in snapshot.projectiles {
            let node: SKSpriteNode
            if let existing = projectiles[projectile.id] { node = existing }
            else { node = sprite(TankArenaArt.item(7), width: tile * 0.30); effects.addChild(node); projectiles[projectile.id] = node }
            node.position = point(projectile.position)
            node.zRotation = CGFloat(atan2(projectile.velocity.y, projectile.velocity.x) - .pi / 2)
            node.isHidden = !isVisible(projectile.position, snapshot)
        }
    }
    private func updatePickups(_ snapshot: TankArenaSnapshot) {
        let ids = Set(snapshot.pickups.map(\.id))
        for (id, node) in pickups where !ids.contains(id) { node.isHidden = true }
        for pickup in snapshot.pickups {
            let root: SKNode
            if let existing = pickups[pickup.id] { root = existing }
            else {
                root = SKNode(); root.position = point(pickup.position)
                let halo = SKShapeNode(circleOfRadius: tile * 0.23)
                halo.fillColor = .black.withAlphaComponent(0.3); halo.strokeColor = .white.withAlphaComponent(0.35); halo.lineWidth = 1
                root.addChild(halo)
                let icon = sprite(TankArenaArt.item(TankArenaArt.pickupIndex(pickup.type)), width: tile * 0.8)
                icon.zPosition = 1; root.addChild(icon)
                units.addChild(root); pickups[pickup.id] = root
            }
            root.isHidden = !pickup.isActive || !isVisible(pickup.position, snapshot)
            root.setScale(1 + sin(elapsed * 3 + Double(pickup.id)) * 0.04)
        }
    }
    private func updateMines(_ snapshot: TankArenaSnapshot) {
        let ids = Set(snapshot.mines.map(\.id))
        for id in Set(mines.keys).subtracting(ids) { mines.removeValue(forKey: id)?.removeFromParent() }
        for mine in snapshot.mines {
            let node = mines[mine.id] ?? sprite(TankArenaArt.item(6), width: tile * 0.6)
            if node.parent == nil { units.addChild(node); mines[mine.id] = node }
            node.position = point(mine.position)
            node.isHidden = !isVisible(mine.position, snapshot)
            node.alpha = mine.armTicksRemaining > 0 ? 0.45 : 0.85 + sin(elapsed * 6) * 0.15
        }
    }
    private func updatePillboxes(_ snapshot: TankArenaSnapshot) {
        for pillbox in snapshot.pillboxes {
            let root: SKNode
            if let existing = pillboxes[pillbox.id] { root = existing }
            else {
                root = SKNode(); root.position = point(pillbox.position)
                let base = sprite(TankArenaArt.prop(2), width: tile * 1.65); root.addChild(base)
                let turret = sprite(TankArenaArt.prop(3), width: tile * 1.05)
                turret.anchorPoint = CGPoint(x: 0.5, y: 0.4); turret.name = "turret"; turret.zPosition = 2
                root.addChild(turret)
                let flag = SKLabelNode(fontNamed: "AvenirNext-Bold"); flag.fontSize = 13
                flag.position = CGPoint(x: 0, y: -tile * 0.7); flag.name = "flag"; root.addChild(flag)
                units.addChild(root); pillboxes[pillbox.id] = root
            }
            root.isHidden = pillbox.health <= 0
            let inSight = isVisible(pillbox.position, snapshot)
            root.childNode(withName: "turret")?.isHidden = !inSight
            root.childNode(withName: "turret")?.zRotation = CGFloat(pillbox.turretAngle)
            if let flag = root.childNode(withName: "flag") as? SKLabelNode {
                flag.text = !inSight ? "LAST SEEN" : (pillbox.ownerPlayerIndex == 0 ? "CAPTURE" : "P\(pillbox.ownerPlayerIndex)")
                flag.fontColor = pillbox.ownerPlayerIndex == 0 ? .white : TankArenaArt.color(pillbox.ownerPlayerIndex)
            }
            knownPillboxes.insert(pillbox.id)
        }
    }

    private func updateAbilities(_ snapshot: TankArenaSnapshot) {
        var active = Set<String>()
        for smoke in snapshot.smokeClouds {
            let key = "smoke-\(smoke.id)"; active.insert(key)
            let node = abilityNodes[key] ?? sprite(TankArenaArt.item(10), width: tile * smoke.radiusTiles * 2.8)
            if node.parent == nil { effects.addChild(node); abilityNodes[key] = node }
            node.position = point(smoke.position); node.alpha = 0.72
            node.isHidden = !isVisible(smoke.position, snapshot)
        }
        for ping in snapshot.radarPings where ping.ownerPlayerIndex == localPlayerIndex {
            let key = "radar-\(ping.id)"; active.insert(key)
            let node = abilityNodes[key] ?? SKShapeNode(circleOfRadius: tile * ping.radiusTiles)
            if let ring = node as? SKShapeNode { ring.strokeColor = .cyan.withAlphaComponent(0.6); ring.lineWidth = 2; ring.fillColor = .clear }
            if node.parent == nil { effects.addChild(node); abilityNodes[key] = node }
            node.position = point(ping.position); node.setScale(0.25 + (1 - Double(ping.lifeTicksRemaining) / 60) * 0.75)
        }
        for strike in snapshot.artilleryStrikes {
            let key = "strike-\(strike.id)"; active.insert(key)
            let node = abilityNodes[key] ?? SKShapeNode(circleOfRadius: tile * strike.radiusTiles)
            if let ring = node as? SKShapeNode { ring.strokeColor = .orange; ring.lineWidth = 3; ring.fillColor = .red.withAlphaComponent(0.1) }
            if node.parent == nil { effects.addChild(node); abilityNodes[key] = node }
            node.isHidden = !isVisible(strike.targetPosition, snapshot)
            node.position = point(strike.targetPosition); node.alpha = 0.5 + sin(elapsed * 10) * 0.4
        }
        for key in Set(abilityNodes.keys).subtracting(active) { abilityNodes.removeValue(forKey: key)?.removeFromParent() }
    }
    private func updateCamera(_ snapshot: TankArenaSnapshot, delta: TimeInterval) {
        guard let tank = snapshot.tanks.first(where: { $0.playerIndex == localPlayerIndex }) else { return }
        let zoom = 20 * tile / max(1, scene.size.width)
        camera.setScale(zoom)
        let halfW = scene.size.width * zoom * 0.5, halfH = scene.size.height * zoom * 0.5
        let position = point(tank.position)
        let lead: CGFloat = 60
        var target = CGPoint(x: position.x - sin(tank.turretAngle) * lead, y: position.y + cos(tank.turretAngle) * lead)
        target.x = max(halfW, min(snapshot.arenaSize.x * tile - halfW, target.x))
        target.y = max(halfH, min(snapshot.arenaSize.y * tile - halfH, target.y))
        let fraction = cameraReady ? 1 - exp(-delta * 9) : 1
        camera.position.x += (target.x - camera.position.x) * fraction
        camera.position.y += (target.y - camera.position.y) * fraction
        cameraReady = true
        if !TankArenaRuntimeSettings.shared.reducedEffects && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && shake > 0.05 {
            camera.position.x += sin(elapsed * 93) * shake
            camera.position.y += cos(elapsed * 79) * shake
        }
        shake *= exp(-delta * 18)
    }
    private func explosion(at position: TankArenaVector2, scale: CGFloat) {
        let blast = sprite(TankArenaArt.item(9), width: tile * scale)
        blast.position = point(position); blast.setScale(0.45); effects.addChild(blast)
        blast.run(.sequence([.group([.scale(to: 1, duration: 0.18), .fadeAlpha(to: 0.9, duration: 0.1)]), .fadeOut(withDuration: 0.35), .removeFromParent()]))
        if !TankArenaRuntimeSettings.shared.reducedEffects {
            let smoke = sprite(TankArenaArt.item(10), width: tile * scale)
            smoke.position = point(position); smoke.alpha = 0.45; effects.addChild(smoke)
            smoke.run(.sequence([.group([.moveBy(x: 8, y: 18, duration: 1), .scale(to: 1.5, duration: 1), .fadeOut(withDuration: 1)]), .removeFromParent()]))
        }
    }
    private func trackMark(_ tank: TankArenaTankState) {
        guard !TankArenaRuntimeSettings.shared.reducedEffects else { return }
        let pair = SKNode(); pair.position = point(tank.position); pair.zRotation = CGFloat(tank.bodyAngle)
        for x: CGFloat in [-tile * 0.30, tile * 0.30] {
            let mark = SKSpriteNode(color: .black.withAlphaComponent(0.13), size: CGSize(width: tile * 0.15, height: tile * 0.24))
            mark.position.x = x; pair.addChild(mark)
        }
        terrainLayer.addChild(pair)
        pair.run(.sequence([.wait(forDuration: 2), .fadeOut(withDuration: 2), .removeFromParent()]))
    }
    private func sprite(_ texture: SKTexture, width: CGFloat) -> SKSpriteNode {
        let size = texture.size()
        return SKSpriteNode(texture: texture, size: CGSize(width: width, height: width * size.height / max(1, size.width)))
    }
    private func point(_ position: TankArenaVector2) -> CGPoint { CGPoint(x: position.x * tile, y: position.y * tile) }
    private func isVisible(_ position: TankArenaVector2, _ snapshot: TankArenaSnapshot) -> Bool {
        let index = Int(floor(position.y)) * Int(snapshot.arenaSize.x) + Int(floor(position.x))
        return visible.contains(index)
    }
}
