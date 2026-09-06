import AppKit
import SpriteKit

@MainActor
final class TankArenaMinimap {
    static let minimapSize: CGFloat = 128
    private static let dotSize: CGFloat = 4
    private static let enemyDotSize: CGFloat = 3

    let rootNode: SKNode
    private let backgroundNode: SKShapeNode
    private let terrainSprite: SKSpriteNode
    private let dotLayer: SKNode

    private var lastTerrainUpdateTick: Int = -1
    private var playerDot: SKShapeNode?
    private var enemyDots: [Int: SKShapeNode] = [:]
    private var pickupDots: [Int: SKShapeNode] = [:]
    private var mineDots: [Int: SKShapeNode] = [:]
    private var pillboxDots: [Int: SKShapeNode] = [:]

    init() {
        rootNode = SKNode()
        rootNode.zPosition = 900

        backgroundNode = SKShapeNode(rectOf: CGSize(width: Self.minimapSize + 4, height: Self.minimapSize + 4), cornerRadius: 4)
        backgroundNode.fillColor = SKColor(calibratedWhite: 0.02, alpha: 0.9)
        backgroundNode.strokeColor = SKColor(calibratedWhite: 0.82, alpha: 0.95)
        backgroundNode.lineWidth = 1
        rootNode.addChild(backgroundNode)

        terrainSprite = SKSpriteNode(color: .clear, size: CGSize(width: Self.minimapSize, height: Self.minimapSize))
        terrainSprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        rootNode.addChild(terrainSprite)

        dotLayer = SKNode()
        dotLayer.zPosition = 1
        rootNode.addChild(dotLayer)
    }

    func update(
        snapshot: TankArenaSnapshot,
        localPlayerIndex: Int,
        discoveredTiles: Set<Int>,
        visibleTiles: Set<Int>,
        discoveredPillboxIDs: Set<Int>,
        cameraScale: CGFloat,
        viewSize: CGSize
    ) {
        rootNode.isHidden = false
        rootNode.alpha = 1.0

        let arenaWidth = Int(snapshot.arenaSize.x)
        let arenaHeight = Int(snapshot.arenaSize.y)

        // Minimap is attached to the camera node, so camera zoom should not affect HUD anchoring.
        _ = cameraScale
        let halfViewW = viewSize.width * 0.5
        let halfViewH = viewSize.height * 0.5
        rootNode.position = CGPoint(
            x: -halfViewW + Self.minimapSize * 0.5 + 16,
            y: -halfViewH + Self.minimapSize * 0.5 + 16
        )

        if TankArenaTimelineGuard.shouldRefreshMinimapTexture(
            lastTerrainUpdateTick: lastTerrainUpdateTick,
            snapshotTick: snapshot.tick
        ) {
            updateTerrainTexture(
                terrain: snapshot.terrain,
                arenaWidth: arenaWidth, arenaHeight: arenaHeight,
                discoveredTiles: discoveredTiles, visibleTiles: visibleTiles
            )
            lastTerrainUpdateTick = snapshot.tick
        }

        updateDots(
            snapshot: snapshot,
            localPlayerIndex: localPlayerIndex,
            arenaWidth: arenaWidth,
            arenaHeight: arenaHeight,
            visibleTiles: visibleTiles,
            discoveredTiles: discoveredTiles,
            discoveredPillboxIDs: discoveredPillboxIDs
        )
    }

    private func updateTerrainTexture(
        terrain: [TankArenaTileType],
        arenaWidth: Int, arenaHeight: Int,
        discoveredTiles: Set<Int>, visibleTiles: Set<Int>
    ) {
        let settings = TankArenaRuntimeSettings.shared
        let w = arenaWidth
        let h = arenaHeight
        var pixelData = Array(repeating: UInt8(0), count: w * h * 4)

        for row in 0 ..< h {
            for col in 0 ..< w {
                let tileIdx = row * w + col
                let pixelRow = h - 1 - row
                let pixelIdx = (pixelRow * w + col) * 4

                guard pixelIdx + 3 < pixelData.count else { continue }
                guard terrain.indices.contains(tileIdx) else {
                    pixelData[pixelIdx + 0] = 10
                    pixelData[pixelIdx + 1] = 10
                    pixelData[pixelIdx + 2] = 10
                    pixelData[pixelIdx + 3] = 200
                    continue
                }

                let fogState: TankArenaFogTileState = {
                    if visibleTiles.contains(tileIdx) { return .visible }
                    if discoveredTiles.contains(tileIdx) { return .discovered }
                    return .hidden
                }()

                if TankArenaFogRenderer.shouldRevealOnMinimap(state: fogState, settings: settings) {
                    let tile = terrain[tileIdx]
                    let (r, g, b) = tileColor(tile)
                    let dim: Double = fogState == .visible ? 1 : 0.40
                    pixelData[pixelIdx + 0] = UInt8(Double(r) * dim)
                    pixelData[pixelIdx + 1] = UInt8(Double(g) * dim)
                    pixelData[pixelIdx + 2] = UInt8(Double(b) * dim)
                    pixelData[pixelIdx + 3] = 220
                } else {
                    // Unexposed tiles remain hidden.
                    pixelData[pixelIdx + 0] = 10
                    pixelData[pixelIdx + 1] = 10
                    pixelData[pixelIdx + 2] = 10
                    pixelData[pixelIdx + 3] = 200
                }
            }
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: &pixelData,
            width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let cgImage = context.makeImage() else { return }

        let texture = SKTexture(cgImage: cgImage)
        texture.filteringMode = .nearest
        terrainSprite.texture = texture
        terrainSprite.size = CGSize(width: Self.minimapSize, height: Self.minimapSize)
    }

    private func tileColor(_ tile: TankArenaTileType) -> (UInt8, UInt8, UInt8) {
        switch tile {
        case .wall, .rock, .barricade:
            return (80, 80, 80)
        case .forest:
            return (34, 76, 35)
        case .groundA, .groundB, .groundC:
            return (50, 55, 48)
        case .mud:
            return (70, 55, 35)
        case .road:
            return (75, 72, 65)
        case .water:
            return (38, 78, 118)
        case .bridge:
            return (112, 92, 64)
        }
    }

    private func updateDots(
        snapshot: TankArenaSnapshot,
        localPlayerIndex: Int,
        arenaWidth: Int,
        arenaHeight: Int,
        visibleTiles: Set<Int>,
        discoveredTiles: Set<Int>,
        discoveredPillboxIDs: Set<Int>
    ) {
        let settings = TankArenaRuntimeSettings.shared
        let scaleX = Self.minimapSize / CGFloat(arenaWidth)
        let scaleY = Self.minimapSize / CGFloat(arenaHeight)
        let localVisibleTiles = visibleTiles

        if playerDot == nil {
            let dot = SKShapeNode(circleOfRadius: Self.dotSize)
            dot.fillColor = .systemGreen
            dot.strokeColor = .clear
            dot.zPosition = 3
            dotLayer.addChild(dot)
            playerDot = dot
        }

        if let localTank = snapshot.tanks.first(where: { $0.playerIndex == localPlayerIndex && $0.isAlive }) {
            let mx = CGFloat(localTank.position.x) * scaleX - Self.minimapSize * 0.5
            let my = CGFloat(localTank.position.y) * scaleY - Self.minimapSize * 0.5
            playerDot?.position = CGPoint(x: mx, y: my)
            playerDot?.isHidden = false
        } else {
            playerDot?.isHidden = true
        }

        var activeEnemies: Set<Int> = []
        for tank in snapshot.tanks where tank.playerIndex != localPlayerIndex && tank.isAlive {
            let tileIdx = Int(floor(tank.position.y)) * arenaWidth + Int(floor(tank.position.x))
            guard localVisibleTiles.contains(tileIdx) else { continue }

            activeEnemies.insert(tank.playerIndex)
            if enemyDots[tank.playerIndex] == nil {
                let dot = SKShapeNode(circleOfRadius: Self.enemyDotSize)
                dot.fillColor = .systemRed
                dot.strokeColor = .clear
                dot.zPosition = 2
                dotLayer.addChild(dot)
                enemyDots[tank.playerIndex] = dot
            }

            let mx = CGFloat(tank.position.x) * scaleX - Self.minimapSize * 0.5
            let my = CGFloat(tank.position.y) * scaleY - Self.minimapSize * 0.5
            enemyDots[tank.playerIndex]?.position = CGPoint(x: mx, y: my)
            enemyDots[tank.playerIndex]?.isHidden = false
            enemyDots[tank.playerIndex]?.alpha = 1
            enemyDots[tank.playerIndex]?.fillColor = .systemRed
            enemyDots[tank.playerIndex]?.strokeColor = .clear
        }

        for ghost in snapshot.lastKnownEnemyPositions {
            guard !activeEnemies.contains(ghost.playerIndex) else { continue }
            let tileIdx = Int(floor(ghost.position.y)) * arenaWidth + Int(floor(ghost.position.x))
            let isRevealed = localVisibleTiles.contains(tileIdx) || discoveredTiles.contains(tileIdx)
            if settings.minimapRespectsFog, !isRevealed {
                continue
            }
            activeEnemies.insert(ghost.playerIndex)
            if enemyDots[ghost.playerIndex] == nil {
                let dot = SKShapeNode(circleOfRadius: Self.enemyDotSize)
                dot.fillColor = .systemRed
                dot.strokeColor = .clear
                dot.zPosition = 2
                dotLayer.addChild(dot)
                enemyDots[ghost.playerIndex] = dot
            }
            let mx = CGFloat(ghost.position.x) * scaleX - Self.minimapSize * 0.5
            let my = CGFloat(ghost.position.y) * scaleY - Self.minimapSize * 0.5
            enemyDots[ghost.playerIndex]?.fillColor = .clear
            enemyDots[ghost.playerIndex]?.strokeColor = .systemOrange
            enemyDots[ghost.playerIndex]?.position = CGPoint(x: mx, y: my)
            enemyDots[ghost.playerIndex]?.alpha = CGFloat(max(0.2, 1.0 - Double(ghost.ageTicks) / 150.0))
            enemyDots[ghost.playerIndex]?.isHidden = false
        }

        for (idx, dot) in enemyDots where !activeEnemies.contains(idx) {
            dot.isHidden = true
        }

        var activePickups: Set<Int> = []
        for pickup in snapshot.pickups where pickup.isActive {
            if settings.strictMinimapPickupVisibility {
                let tileIdx = Int(floor(pickup.position.y)) * arenaWidth + Int(floor(pickup.position.x))
                guard localVisibleTiles.contains(tileIdx) else { continue }
            }

            activePickups.insert(pickup.id)
            if pickupDots[pickup.id] == nil {
                let dot = SKShapeNode(circleOfRadius: 2)
                dot.strokeColor = .clear
                dot.zPosition = 1
                dotLayer.addChild(dot)
                pickupDots[pickup.id] = dot
            }
            let mx = CGFloat(pickup.position.x) * scaleX - Self.minimapSize * 0.5
            let my = CGFloat(pickup.position.y) * scaleY - Self.minimapSize * 0.5
            pickupDots[pickup.id]?.position = CGPoint(x: mx, y: my)
            pickupDots[pickup.id]?.fillColor = minimapPickupColor(pickup.type)
            pickupDots[pickup.id]?.isHidden = false
        }

        for (id, dot) in pickupDots where !activePickups.contains(id) {
            dot.isHidden = true
        }

        var activeMines: Set<Int> = []
        for mine in snapshot.mines {
            let tileIdx = Int(floor(mine.position.y)) * arenaWidth + Int(floor(mine.position.x))
            let isRevealed = localVisibleTiles.contains(tileIdx) || discoveredTiles.contains(tileIdx)
            if settings.minimapRespectsFog, !isRevealed {
                continue
            }
            activeMines.insert(mine.id)
            if mineDots[mine.id] == nil {
                let dot = SKShapeNode(circleOfRadius: 1.7)
                dot.strokeColor = .clear
                dot.zPosition = 1
                dotLayer.addChild(dot)
                mineDots[mine.id] = dot
            }

            let mx = CGFloat(mine.position.x) * scaleX - Self.minimapSize * 0.5
            let my = CGFloat(mine.position.y) * scaleY - Self.minimapSize * 0.5
            mineDots[mine.id]?.position = CGPoint(x: mx, y: my)
            mineDots[mine.id]?.fillColor = mine.armTicksRemaining > 0
                ? SKColor(calibratedWhite: 0.68, alpha: 0.85)
                : SKColor(calibratedRed: 1.0, green: 0.58, blue: 0.18, alpha: 0.95)
            mineDots[mine.id]?.isHidden = false
        }

        for (id, dot) in mineDots where !activeMines.contains(id) {
            dot.isHidden = true
        }

        // Show pillboxes on minimap only after player has discovered them
        var activePillboxes: Set<Int> = []
        for pillbox in snapshot.pillboxes where pillbox.health > 0 {
            guard discoveredPillboxIDs.contains(pillbox.id) else { continue }
            activePillboxes.insert(pillbox.id)
            if pillboxDots[pillbox.id] == nil {
                let dot = SKShapeNode(rectOf: CGSize(width: 5, height: 5))
                dot.lineWidth = 1
                dot.zPosition = 2
                dotLayer.addChild(dot)
                pillboxDots[pillbox.id] = dot
            }
            let mx = CGFloat(pillbox.position.x) * scaleX - Self.minimapSize * 0.5
            let my = CGFloat(pillbox.position.y) * scaleY - Self.minimapSize * 0.5
            pillboxDots[pillbox.id]?.position = CGPoint(x: mx, y: my)
            pillboxDots[pillbox.id]?.isHidden = false

            let tileIdx = Int(floor(pillbox.position.y)) * arenaWidth + Int(floor(pillbox.position.x))
            // Unobserved positions show a neutral memory marker, never current ownership.
            if !localVisibleTiles.contains(tileIdx) {
                pillboxDots[pillbox.id]?.fillColor = .clear
                pillboxDots[pillbox.id]?.strokeColor = .gray
            } else if pillbox.ownerPlayerIndex == localPlayerIndex {
                pillboxDots[pillbox.id]?.fillColor = .systemGreen
                pillboxDots[pillbox.id]?.strokeColor = SKColor(calibratedWhite: 0.9, alpha: 0.8)
            } else if pillbox.ownerPlayerIndex == 0 {
                pillboxDots[pillbox.id]?.fillColor = SKColor(calibratedWhite: 0.7, alpha: 1)
                pillboxDots[pillbox.id]?.strokeColor = SKColor(calibratedRed: 1.0, green: 0.3, blue: 0.3, alpha: 0.8)
            } else {
                pillboxDots[pillbox.id]?.fillColor = .systemRed
                pillboxDots[pillbox.id]?.strokeColor = SKColor(calibratedWhite: 0.9, alpha: 0.8)
            }
        }

        for (id, dot) in pillboxDots where !activePillboxes.contains(id) {
            dot.isHidden = true
        }
    }

    private func minimapPickupColor(_ type: TankPickupType) -> SKColor {
        switch type {
        case .health: return .systemGreen
        case .shield: return .systemBlue
        case .speed: return .systemYellow
        case .ammo: return .systemOrange
        case .attackBoost: return .systemRed
        case .nuke: return .systemPurple
        }
    }
}
