import SpriteKit

struct TankArenaTrackMotion {
    private(set) var leftDistance = 0.0
    private(set) var rightDistance = 0.0
    mutating func advance(speed: Double, angularVelocity: Double, delta: Double) {
        leftDistance += (speed - angularVelocity * 0.35) * delta
        rightDistance += (speed + angularVelocity * 0.35) * delta
    }
}

/// Rolls the exposed front and rear tread shoes; armored side skirts stay fixed.
@MainActor
final class TankArenaTrackAnimator {
    private struct Belt {
        let shoes: [SKSpriteNode]
        let baselines: [CGFloat]
        let pitch: CGFloat
        let isLeft: Bool
    }
    private var belts: [Belt] = []
    private var motion = TankArenaTrackMotion()
    private var previousAngle: Double?

    init(hull: SKSpriteNode, tankClass: TankClass) {
        let scale = hull.size.width / 512
        let column = TankArenaArt.classColumn(tankClass)
        let mountX = [277.0, 241.0, 211.0][column]
        let mountY = [318.0, 311.0, 304.0][column]
        let leftX = [177.0, 106.0, 48.0][column]
        let rightX = [345.0, 332.0, 322.0][column]
        let width = [35.0, 46.0, 48.0][column]
        let front = [(160.0, 238.0), (110.0, 221.0), (94.0, 199.0)][column]
        let rear = [(410.0, 482.0), (414.0, 502.0), (442.0, 514.0)][column]
        let texture = TankArenaArt.treadShoe(tankClass)
        for (x, left) in [(leftX, true), (rightX, false)] {
            for (top, bottom) in [front, rear] {
                let crop = SKCropNode()
                let size = CGSize(width: width * scale, height: (bottom - top) * scale)
                crop.maskNode = SKSpriteNode(color: .white, size: size)
                crop.position = CGPoint(x: (x + width / 2 - mountX) * scale, y: (mountY - (top + bottom) / 2) * scale)
                crop.zPosition = 0.5
                hull.addChild(crop)
                let pitch = texture.size().height / texture.size().width * size.width
                var shoes: [SKSpriteNode] = []
                var baselines: [CGFloat] = []
                for index in -1...Int(ceil(size.height / pitch) + 1) {
                    let shoe = SKSpriteNode(texture: texture, size: CGSize(width: size.width, height: pitch + 0.2))
                    let baseline = CGFloat(index) * pitch - size.height / 2
                    shoe.position.y = baseline
                    crop.addChild(shoe); shoes.append(shoe); baselines.append(baseline)
                }
                belts.append(Belt(shoes: shoes, baselines: baselines, pitch: pitch, isLeft: left))
            }
        }
    }
    func update(tank: TankArenaTankState, delta: Double) {
        let angularVelocity = previousAngle.map { atan2(sin(tank.bodyAngle - $0), cos(tank.bodyAngle - $0)) / max(0.001, delta) } ?? 0
        previousAngle = tank.bodyAngle
        guard tank.isAlive else { return }
        motion.advance(speed: tank.currentSpeed, angularVelocity: angularVelocity, delta: delta)
        for belt in belts {
            let distance = belt.isLeft ? motion.leftDistance : motion.rightDistance
            let offset = CGFloat(distance * Double(TankArenaScene.tileSize)).truncatingRemainder(dividingBy: belt.pitch)
            for (shoe, baseline) in zip(belt.shoes, belt.baselines) { shoe.position.y = baseline - offset }
        }
    }
}
