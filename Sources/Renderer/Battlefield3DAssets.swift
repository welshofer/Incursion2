import AppKit
import RealityKit

/// Original, editable miniature models. Gameplay continues to use its own 2D collision geometry.
@MainActor
final class Battlefield3DAssets {
    // Dense primitives are retained only for the reproducible reference benchmark.
    private let boundedMeshes = ProcessInfo.processInfo.environment["INC2_BENCH_MESH_MODE"] != "original"
    private var meshCache: [String: MeshResource] = [:]
    private var terrainMaterials: [TankArenaTileType: PhysicallyBasedMaterial] = [:]
    let steel = Battlefield3DAssets.material(.init(calibratedWhite: 0.19, alpha: 1), metal: 0.8)
    let rubber = Battlefield3DAssets.material(.init(calibratedWhite: 0.055, alpha: 1), roughness: 0.95)
    let stone = Battlefield3DAssets.material(.init(calibratedRed: 0.48, green: 0.46, blue: 0.36, alpha: 1))
    let cream = Battlefield3DAssets.material(.init(calibratedRed: 0.87, green: 0.83, blue: 0.65, alpha: 1))

    static func material(_ color: NSColor, metal: Float = 0, roughness: Float = 0.78) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.metallic = .init(floatLiteral: metal)
        material.roughness = .init(floatLiteral: roughness)
        return material
    }

    func load() async throws {
        guard let groundURL = Bundle.main.url(forResource: "ground", withExtension: "png", subdirectory: "TankArena/Revival") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let ground = try await TextureResource(contentsOf: groundURL)
        for type in [TankArenaTileType.groundA, .groundB, .groundC, .mud, .road, .water, .bridge, .wall, .rock, .forest, .barricade] {
            let color: NSColor
            switch type {
            case .groundC, .forest: color = .init(calibratedRed: 0.36, green: 0.43, blue: 0.23, alpha: 1)
            case .mud: color = .init(calibratedRed: 0.39, green: 0.29, blue: 0.19, alpha: 1)
            case .water: color = .init(calibratedRed: 0.06, green: 0.32, blue: 0.31, alpha: 1)
            case .road: color = .init(calibratedWhite: 0.58, alpha: 1)
            case .bridge: color = .init(calibratedRed: 0.32, green: 0.35, blue: 0.31, alpha: 1)
            default: color = .init(calibratedRed: 0.74, green: 0.71, blue: 0.61, alpha: 1)
            }
            var mat = Self.material(color, metal: type == .water ? 0.35 : 0, roughness: type == .water ? 0.18 : 0.94)
            if type != .water { mat.baseColor.texture = .init(ground) }
            terrainMaterials[type] = mat
        }
    }

    func terrain(_ type: TankArenaTileType) -> PhysicallyBasedMaterial { terrainMaterials[type] ?? stone }

    func box(_ size: SIMD3<Float>, _ material: PhysicallyBasedMaterial, at position: SIMD3<Float> = .zero, bevel: Float = 0.025) -> ModelEntity {
        let key = "box-\(size)-\(bevel)"
        let mesh = meshCache[key] ?? (boundedMeshes ? BattlefieldMeshFactory.box(size: size, bevel: bevel) :
            MeshResource.generateBox(size: size, cornerRadius: min(bevel, min(size.x, min(size.y, size.z)) * 0.3)))
        meshCache[key] = mesh
        let entity = ModelEntity(mesh: mesh, materials: [material]); entity.position = position
        return entity
    }

    func cylinder(_ radius: Float, _ length: Float, _ material: PhysicallyBasedMaterial, at position: SIMD3<Float> = .zero) -> ModelEntity {
        let key = "cylinder-\(radius)-\(length)"
        let mesh = meshCache[key] ?? MeshResource.generateCylinder(height: length, radius: radius)
        meshCache[key] = mesh
        let entity = ModelEntity(mesh: mesh, materials: [material]); entity.position = position
        return entity
    }

    func sphere(_ radius: Float, _ material: PhysicallyBasedMaterial, at position: SIMD3<Float>) -> ModelEntity {
        let key = "sphere-\(radius)"
        let mesh = meshCache[key] ?? (boundedMeshes ? BattlefieldMeshFactory.sphere(radius: radius) : MeshResource.generateSphere(radius: radius))
        meshCache[key] = mesh
        let entity = ModelEntity(mesh: mesh, materials: [material]); entity.position = position
        return entity
    }

    func ring(radius: Float, color: NSColor) -> Entity {
        let root = Entity()
        let material = Self.material(color)
        for segment in 0..<64 {
            let angle = Float(segment) / 64 * .pi * 2
            let node = box([radius * 0.082, 0.018, 0.035], material,
                at: [sin(angle) * radius, 0.13, cos(angle) * radius], bevel: 0)
            node.orientation = simd_quatf(angle: angle, axis: [0, 1, 0]); root.addChild(node)
        }
        return root
    }

    func smoke() -> Entity {
        let root = Entity()
        let material = Self.material(.init(calibratedWhite: 0.42, alpha: 1))
        for index in 0..<9 {
            let angle = Float(index) * 2.4
            let radius: Float = index == 0 ? 0 : 1.7
            let cloud = sphere(1, material, at: [sin(angle) * radius, 0.55, cos(angle) * radius])
            cloud.scale = [1.05, 0.60 + Float(index % 3) * 0.1, 1.05]; root.addChild(cloud)
        }
        return root
    }

    func pickup(_ type: TankPickupType) -> Entity {
        let root = Entity()
        let color: NSColor = switch type {
        case .health: .systemGreen
        case .shield: .systemCyan
        case .speed: .systemBlue
        case .ammo: .systemYellow
        case .attackBoost: .systemOrange
        case .nuke: .systemPurple
        }
        root.addChild(box([0.48, 0.23, 0.42], Self.material(color), at: [0, 0.18, 0]))
        switch type {
        case .health:
            root.addChild(box([0.10, 0.025, 0.29], cream, at: [0, 0.31, 0]))
            root.addChild(box([0.29, 0.025, 0.10], cream, at: [0, 0.31, 0]))
        case .ammo:
            for x: Float in [-0.13, 0, 0.13] { root.addChild(box([0.06, 0.03, 0.28], cream, at: [x, 0.31, 0])) }
        case .shield:
            root.addChild(cylinder(0.14, 0.025, cream, at: [0, 0.31, 0]))
        case .speed, .attackBoost:
            for x: Float in [-0.09, 0.09] {
                let stripe = box([0.065, 0.03, 0.27], cream, at: [x, 0.31, 0])
                stripe.orientation = simd_quatf(angle: -0.5, axis: [0, 1, 0]); root.addChild(stripe)
            }
        case .nuke:
            for index in 0..<3 {
                let angle = Float(index) * .pi * 2 / 3
                root.addChild(cylinder(0.055, 0.025, cream, at: [sin(angle) * 0.10, 0.31, cos(angle) * 0.10]))
            }
        }
        return root
    }

    struct TankModel {
        let root: Entity
        let hull: Entity
        let turret: Entity
        let shoes: [(entity: Entity, side: Float, phase: Float)]
        let health: ModelEntity
        let reload: ModelEntity
        var leftTravel: Float = 0
        var rightTravel: Float = 0
    }

    func tank(_ state: TankArenaTankState) -> TankModel {
        let root = Entity(), hull = Entity(), turret = Entity()
        root.addChild(hull); root.addChild(turret)
        let color = TankArenaArt.color(state.playerIndex)
        let paint = Self.material(color, metal: 0.4, roughness: 0.47)
        let darkPaint = Self.material(color.blended(withFraction: 0.35, of: .black) ?? color, metal: 0.5)
        let classScale: Float = state.tankClass == .light ? 0.9 : (state.tankClass == .heavy ? 1.15 : 1)
        hull.scale = [classScale, 1, classScale]; turret.scale = [classScale, 1, classScale]
        hull.addChild(box([0.86, 0.22, 1.26], steel, at: [0, 0.27, 0]))
        let upper = box([0.84, 0.20, 0.96], paint, at: [0, 0.44, 0.03], bevel: 0.07)
        hull.addChild(upper)
        let glacis = box([0.85, 0.16, 0.38], paint, at: [0, 0.36, -0.59])
        glacis.orientation = simd_quatf(angle: -0.35, axis: [1, 0, 0]); hull.addChild(glacis)
        var shoes: [(Entity, Float, Float)] = []
        for side: Float in [-1, 1] {
            hull.addChild(box([0.24, 0.30, 1.41], rubber, at: [side * 0.5, 0.22, 0], bevel: 0.07))
            for wheel in 0..<6 {
                let wheelNode = cylinder(0.115, 0.26, steel, at: [side * 0.51, 0.23, Float(wheel) * 0.215 - 0.54])
                wheelNode.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1]); hull.addChild(wheelNode)
            }
            for tread in 0..<26 {
                let shoe = box([0.26, 0.045, 0.075], steel, bevel: 0.006)
                hull.addChild(shoe); shoes.append((shoe, side, Float(tread) / 26))
            }
            hull.addChild(box([0.20, 0.11, 1.32], darkPaint, at: [side * 0.5, 0.47, 0]))
            for plate in 0..<4 {
                hull.addChild(box([0.055, 0.18, 0.27], paint, at: [side * 0.62, 0.39, Float(plate) * 0.30 - 0.44]))
            }
            hull.addChild(box([0.07, 0.018, 0.32], cream, at: [side * 0.29, 0.48, -0.48]))
            hull.addChild(box([0.085, 0.055, 0.055], cream, at: [side * 0.34, 0.38, -0.79]))
        }
        for index in 0..<6 { hull.addChild(box([0.55, 0.02, 0.027], rubber, at: [0, 0.55, 0.32 + Float(index) * 0.042])) }
        turret.addChild(cylinder(0.32, 0.095, steel, at: [0, 0.56, 0]))
        turret.addChild(box([0.68, 0.23, 0.65], paint, at: [0, 0.70, -0.015], bevel: 0.10))
        turret.addChild(box([0.52, 0.12, 0.21], darkPaint, at: [0, 0.70, 0.35]))
        turret.addChild(cylinder(0.13, 0.055, darkPaint, at: [-0.13, 0.835, 0.12]))
        turret.addChild(box([0.08, 0.06, 0.11], steel, at: [0.18, 0.85, -0.15]))
        for (radius, length, z): (Float, Float, Float) in [(0.105, 0.25, -0.38), (0.056, 0.87, -0.85), (0.08, 0.16, -1.27)] {
            let barrel = cylinder(radius, length, steel, at: [0, 0.72, z])
            barrel.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0]); turret.addChild(barrel)
        }
        turret.addChild(box([0.018, 0.5, 0.018], steel, at: [0.22, 1.03, 0.20], bevel: 0))
        let health = box([0.9, 0.035, 0.04], Self.material(.systemGreen), at: [0, 0.13, 1.02], bevel: 0)
        let reload = box([0.9, 0.035, 0.04], Self.material(.systemYellow), at: [0, 0.13, 1.12], bevel: 0)
        root.addChild(health); root.addChild(reload)
        return TankModel(root: root, hull: hull, turret: turret, shoes: shoes, health: health, reload: reload)
    }

    func prop(_ type: TankArenaTileType, seed: Int) -> Entity? {
        let root = Entity()
        switch type {
        case .wall:
            for layer in 0..<3 { for brick in 0..<3 {
                let tint: CGFloat = 0.40 + CGFloat((seed + brick * 7 + layer * 3) % 9) * 0.025
                let material = Self.material(.init(calibratedRed: tint + 0.06, green: tint + 0.035, blue: tint - 0.025, alpha: 1))
                root.addChild(box([0.31, 0.21, 0.94], material,
                    at: [Float(brick) * 0.325 - 0.325, Float(layer) * 0.225 + 0.12, 0], bevel: 0.045))
            } }
            root.addChild(box([1.03, 0.1, 1.01], stone, at: [0, 0.73, 0], bevel: 0.04))
        case .barricade:
            let wood = Self.material(.init(calibratedRed: 0.42, green: 0.28, blue: 0.14, alpha: 1))
            root.addChild(box([0.92, 0.58, 0.84], wood, at: [0, 0.29, 0]))
            for z: Float in [-0.3, 0.3] { root.addChild(box([0.95, 0.025, 0.055], steel, at: [0, 0.59, z])) }
            for x: Float in [-0.36, 0.36] { root.addChild(box([0.055, 0.63, 0.89], steel, at: [x, 0.31, 0])) }
        case .rock:
            for piece in 0..<4 {
                let node = sphere(0.43, stone, at: [Float((seed + piece * 7) % 9) * 0.065 - 0.25, 0.2, Float((seed * 3 + piece * 5) % 9) * 0.06 - 0.24])
                node.scale = [1.0, 0.65 + Float(piece) * 0.13, 0.85]
                node.orientation = simd_quatf(angle: Float(piece + seed), axis: simd_normalize([0.3, 1, 0.2]))
                root.addChild(node)
            }
        case .forest:
            let bark = Self.material(.init(calibratedRed: 0.21, green: 0.16, blue: 0.10, alpha: 1))
            root.addChild(cylinder(0.09, 0.85, bark, at: [0, 0.43, 0]))
            for piece in 0..<7 {
                let green = Self.material(.init(calibratedRed: 0.09 + CGFloat(piece % 2) * 0.025, green: 0.18 + CGFloat(piece % 3) * 0.022, blue: 0.045, alpha: 1))
                let angle = Float(piece) * 2.4 + Float(seed)
                let node = sphere(0.38, green, at: [sin(angle) * 0.31, 0.70 + Float(piece) * 0.075, cos(angle) * 0.31])
                node.scale = [1.15, 0.65, 0.90]; root.addChild(node)
            }
        case .bridge:
            root.addChild(box([1.01, 0.16, 1.01], steel, at: [0, -0.015, 0]))
            for z: Float in [-0.28, 0, 0.28] { root.addChild(box([0.98, 0.025, 0.035], cream, at: [0, 0.08, z])) }
        default: return nil
        }
        return root
    }

    func pillbox() -> Entity {
        let root = Entity()
        root.addChild(cylinder(0.75, 0.40, stone, at: [0, 0.2, 0]))
        root.addChild(cylinder(0.63, 0.18, steel, at: [0, 0.45, 0]))
        let owner = cylinder(0.65, 0.025, cream, at: [0, 0.55, 0]); owner.name = "owner"; root.addChild(owner)
        let turret = Entity(); turret.name = "turret"; root.addChild(turret)
        turret.addChild(box([0.65, 0.26, 0.65], stone, at: [0, 0.61, 0], bevel: 0.10))
        let gun = cylinder(0.075, 0.85, steel, at: [0, 0.61, -0.55])
        gun.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0]); turret.addChild(gun)
        return root
    }
}
