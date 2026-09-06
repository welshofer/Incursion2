import AppKit
import SpriteKit

final class PlayScene: SKScene {
    static let tileSize: CGFloat = 32

    private enum WarriorDirection: String, CaseIterable {
        case front
        case back
        case left
        case right
    }

    private enum WarriorAnimationState: String, CaseIterable {
        case idle
        case walk
        case attack
    }

    private enum DragMode {
        case none
        case panning
    }

    private struct UnitVisual {
        var root: SKNode
        var body: SKShapeNode
        var sprite: SKSpriteNode
        var tankTrackLeft: SKSpriteNode
        var tankTrackRight: SKSpriteNode
        var tankHull: SKSpriteNode
        var tankTurret: SKSpriteNode
        var selectionRing: SKShapeNode
        var label: SKLabelNode
    }

    private struct ResourceVisual {
        var root: SKShapeNode
        var label: SKLabelNode
    }

    private struct BuildingVisual {
        var root: SKShapeNode
        var label: SKLabelNode
    }

    private let worldNode = SKNode()
    private let terrainNode = SKNode()
    private let resourceNode = SKNode()
    private let buildingNode = SKNode()
    private let rallyNode = SKNode()
    private let unitNode = SKNode()
    private let fogNode = SKNode()
    private let cameraNode = SKCameraNode()

    private let hudBackground = SKShapeNode(rectOf: CGSize(width: 760, height: 48), cornerRadius: 8)
    private let hudLabel = SKLabelNode(fontNamed: "Menlo-Bold")

    private let marqueeNode = SKShapeNode()

    private var dragMode: DragMode = .none

    private var loadedMap: RTSMap?
    private var simulation: GameSimulation?
    private var latestSnapshot: GameSimulationSnapshot?

    private var unitVisuals: [Int: UnitVisual] = [:]
    private var resourceVisuals: [Int: ResourceVisual] = [:]
    private var buildingVisuals: [Int: BuildingVisual] = [:]
    private var fogTiles: [SKSpriteNode] = []
    private var warriorTextures: [WarriorDirection: [WarriorAnimationState: [SKTexture]]] = [:]
    private var warriorTexturesDidLoad = false
    private var unitFacingByID: [Int: WarriorDirection] = [:]
    private var unitAnimationKeyByID: [Int: String] = [:]
    private var tankManifest: TankAssetManifest?
    private var tankArchetypes: TankArenaArchetypeCatalog?
    private var tankTextureCache: [String: SKTexture] = [:]
    private var tankAssetsDidLoad = false
    private var unitHullAngleByID: [Int: CGFloat] = [:]
    private var unitTurretAngleByID: [Int: CGFloat] = [:]

    private var selectedUnitIDs: Set<Int> = []
    private var selectedBuildingIDs: Set<Int> = []
    private var controlGroups: [Int: Set<Int>] = [:]

    private var pendingBuildType: GameBuildingType?
    private var pendingAttackMove = false
    private var statusMessage = "Ready"

    private var marqueeStartPoint: CGPoint?
    private var marqueeAdditiveSelection = false

    private var lastUpdateTime: TimeInterval?
    private var tickAccumulator: TimeInterval = 0

    private func dedupeByID<Element: Identifiable>(_ values: [Element]) -> [Element.ID: Element]
    where Element.ID: Hashable {
        var deduped: [Element.ID: Element] = [:]
        for value in values {
            deduped[value.id] = value
        }
        return deduped
    }

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = .zero
        backgroundColor = SKColor(calibratedWhite: 0.05, alpha: 1.0)

        addChild(worldNode)
        worldNode.addChild(terrainNode)
        worldNode.addChild(resourceNode)
        worldNode.addChild(buildingNode)
        worldNode.addChild(rallyNode)
        worldNode.addChild(unitNode)
        worldNode.addChild(fogNode)

        marqueeNode.zPosition = 900
        marqueeNode.strokeColor = SKColor(calibratedWhite: 1.0, alpha: 0.92)
        marqueeNode.fillColor = SKColor(calibratedRed: 0.35, green: 0.65, blue: 1.0, alpha: 0.2)
        marqueeNode.lineWidth = 1.25
        worldNode.addChild(marqueeNode)

        camera = cameraNode
        addChild(cameraNode)

        configureHUD()
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func sync(map: RTSMap) {
        if map != loadedMap {
            loadedMap = map
            resetSimulation(for: map)
        }

        if latestSnapshot == nil, let simulation {
            applySnapshot(simulation.snapshot())
        }
    }

    @discardableResult
    func handleKeyDown(_ event: NSEvent) -> Bool {
        guard let snapshot = latestSnapshot else { return false }

        if event.keyCode == 53 {
            selectedUnitIDs.removeAll()
            selectedBuildingIDs.removeAll()
            pendingBuildType = nil
            pendingAttackMove = false
            statusMessage = "Selection cleared"
            applySelectionState()
            updateHUD(snapshot: snapshot)
            return true
        }

        if let digit = digit(from: event), digit >= 1, digit <= 9 {
            if event.modifierFlags.contains(.command) {
                controlGroups[digit] = selectedUnitIDs
                statusMessage = "Group \(digit) set (\(selectedUnitIDs.count))"
                updateHUD(snapshot: snapshot)
                return true
            }

            let localUnitIDs = Set(snapshot.units.filter { $0.ownerPlayerIndex == snapshot.localPlayerIndex }.map(\.id))
            let recalled = (controlGroups[digit] ?? []).intersection(localUnitIDs)
            selectedUnitIDs = recalled
            selectedBuildingIDs.removeAll()
            pendingBuildType = nil
            pendingAttackMove = false
            statusMessage = recalled.isEmpty ? "Group \(digit) empty" : "Group \(digit) recalled"
            applySelectionState()
            centerCamera(on: recalled, snapshot: snapshot)
            updateHUD(snapshot: snapshot)
            return true
        }

        guard let command = commandCharacter(from: event) else { return false }

        switch command {
        case "A":
            guard !selectedUnitIDs.isEmpty else {
                statusMessage = "Select units before attack-move"
                updateHUD(snapshot: snapshot)
                return true
            }
            pendingBuildType = nil
            pendingAttackMove = true
            selectedBuildingIDs.removeAll()
            statusMessage = "Attack-move: click a tile"
            updateHUD(snapshot: snapshot)
            return true
        case "B":
            pendingBuildType = .barracks
            pendingAttackMove = false
            statusMessage = "Place Barracks: click a tile"
            selectedBuildingIDs.removeAll()
            updateHUD(snapshot: snapshot)
            return true
        case "X", "H":
            pendingBuildType = .xenoHatch
            pendingAttackMove = false
            statusMessage = "Place Xeno Hatch: click a tile"
            selectedBuildingIDs.removeAll()
            updateHUD(snapshot: snapshot)
            return true
        case "T":
            return queueProduction(role: .trooper)
        case "S":
            return queueProduction(role: .scout)
        default:
            return false
        }
    }

    override func update(_ currentTime: TimeInterval) {
        guard let simulation else { return }

        let delta: TimeInterval
        if let lastUpdateTime {
            delta = max(0, min(0.25, currentTime - lastUpdateTime))
        } else {
            delta = 0
        }
        self.lastUpdateTime = currentTime

        let tickInterval = 1.0 / Double(GameSimulation.ticksPerSecond)
        tickAccumulator += delta

        var didAdvance = false
        while tickAccumulator >= tickInterval {
            simulation.advanceTick()
            tickAccumulator -= tickInterval
            didAdvance = true
        }

        if didAdvance || latestSnapshot == nil {
            applySnapshot(simulation.snapshot())
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard
            let map = loadedMap,
            let snapshot = latestSnapshot,
            let simulation
        else {
            return
        }

        if event.modifierFlags.contains(.option) {
            dragMode = .panning
            clearMarquee()
            return
        }

        dragMode = .none
        let point = event.location(in: self)

        if let pendingBuildType {
            guard let (col, row) = tileCoordinate(for: point, map: map) else {
                statusMessage = "Invalid build target"
                updateHUD(snapshot: snapshot)
                return
            }

            let workers = selectedWorkerIDs(snapshot: snapshot)
            guard !workers.isEmpty else {
                statusMessage = "Select at least one worker to build"
                updateHUD(snapshot: snapshot)
                return
            }

            let success = simulation.issueBuild(
                unitIDs: workers,
                buildingType: pendingBuildType,
                targetCol: col,
                targetRow: row,
                issuingPlayerIndex: snapshot.localPlayerIndex
            )

            if success {
                self.pendingBuildType = nil
                statusMessage = "\(pendingBuildType.shortLabel) construction started"
                applySnapshot(simulation.snapshot())
            } else {
                statusMessage = "Cannot build here or insufficient resources"
                updateHUD(snapshot: snapshot)
            }
            return
        }

        if pendingAttackMove {
            guard !selectedUnitIDs.isEmpty else {
                pendingAttackMove = false
                statusMessage = "Select units before attack-move"
                updateHUD(snapshot: snapshot)
                return
            }
            guard let (col, row) = tileCoordinate(for: point, map: map) else {
                statusMessage = "Invalid attack-move target"
                updateHUD(snapshot: snapshot)
                return
            }

            pendingAttackMove = false
            let success = simulation.issueAttackMove(
                unitIDs: Array(selectedUnitIDs),
                targetCol: col,
                targetRow: row,
                issuingPlayerIndex: snapshot.localPlayerIndex
            )

            statusMessage = success ? "Attack-move order issued" : "Attack-move failed"
            if success {
                applySnapshot(simulation.snapshot())
            } else {
                updateHUD(snapshot: snapshot)
            }
            return
        }

        if let unitID = friendlyUnitID(at: point, snapshot: snapshot) {
            if event.modifierFlags.contains(.shift) {
                if selectedUnitIDs.contains(unitID) {
                    selectedUnitIDs.remove(unitID)
                } else {
                    selectedUnitIDs.insert(unitID)
                }
            } else {
                selectedUnitIDs = [unitID]
                selectedBuildingIDs.removeAll()
            }
            pendingAttackMove = false
            clearMarquee()
            statusMessage = "\(selectedUnitIDs.count) unit(s) selected"
            applySelectionState()
            updateHUD(snapshot: snapshot)
            return
        }

        if let buildingID = friendlyBuildingID(at: point, snapshot: snapshot) {
            if event.modifierFlags.contains(.shift) {
                if selectedBuildingIDs.contains(buildingID) {
                    selectedBuildingIDs.remove(buildingID)
                } else {
                    selectedBuildingIDs.insert(buildingID)
                }
            } else {
                selectedBuildingIDs = [buildingID]
                selectedUnitIDs.removeAll()
            }
            pendingBuildType = nil
            pendingAttackMove = false
            clearMarquee()
            statusMessage = "\(selectedBuildingIDs.count) building(s) selected"
            applySelectionState()
            updateHUD(snapshot: snapshot)
            return
        }

        if !event.modifierFlags.contains(.shift) {
            selectedBuildingIDs.removeAll()
        }

        marqueeStartPoint = point
        marqueeAdditiveSelection = event.modifierFlags.contains(.shift)
        updateMarquee(from: point, to: point)
    }

    override func mouseDragged(with event: NSEvent) {
        if dragMode == .panning {
            panCamera(with: event)
            return
        }

        guard let start = marqueeStartPoint else { return }
        updateMarquee(from: start, to: event.location(in: self))
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            dragMode = .none
            clearMarquee()
        }

        guard let snapshot = latestSnapshot, let start = marqueeStartPoint else { return }

        let end = event.location(in: self)
        let rect = selectionRect(from: start, to: end)
        let isDragSelect = rect.width > 6 || rect.height > 6

        if isDragSelect {
            let selectedFromRect = friendlyUnitIDs(in: rect, snapshot: snapshot)
            if marqueeAdditiveSelection {
                selectedUnitIDs.formUnion(selectedFromRect)
            } else {
                selectedUnitIDs = selectedFromRect
                selectedBuildingIDs.removeAll()
            }
            pendingBuildType = nil
            pendingAttackMove = false
            statusMessage = "\(selectedUnitIDs.count) unit(s) selected"
            applySelectionState()
            updateHUD(snapshot: snapshot)
            return
        }

        if !marqueeAdditiveSelection {
            selectedUnitIDs.removeAll()
            selectedBuildingIDs.removeAll()
            pendingBuildType = nil
            pendingAttackMove = false
            statusMessage = "Ready"
            applySelectionState()
            updateHUD(snapshot: snapshot)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let simulation, let map = loadedMap, let snapshot = latestSnapshot else { return }

        pendingBuildType = nil
        pendingAttackMove = false
        let clickPoint = event.location(in: self)

        if !selectedUnitIDs.isEmpty {
            if let resourceID = resourceID(at: clickPoint, map: map, snapshot: snapshot), hasSelectedWorkers(snapshot: snapshot) {
                let success = simulation.issueHarvest(
                    unitIDs: Array(selectedUnitIDs),
                    resourceID: resourceID,
                    issuingPlayerIndex: snapshot.localPlayerIndex
                )
                if success {
                    statusMessage = "Harvest order issued"
                    applySnapshot(simulation.snapshot())
                } else {
                    statusMessage = "Harvest order failed"
                    updateHUD(snapshot: snapshot)
                }
                return
            }

            guard let (col, row) = tileCoordinate(for: clickPoint, map: map) else { return }
            let moved = simulation.issueMove(
                unitIDs: Array(selectedUnitIDs),
                targetCol: col,
                targetRow: row,
                issuingPlayerIndex: snapshot.localPlayerIndex
            )

            statusMessage = moved ? "Move order issued" : "Move order failed"
            if moved {
                applySnapshot(simulation.snapshot())
            } else {
                updateHUD(snapshot: snapshot)
            }
            return
        }

        guard !selectedBuildingIDs.isEmpty else { return }
        guard let (col, row) = tileCoordinate(for: clickPoint, map: map) else { return }
        let rallySet = simulation.issueSetRally(
            buildingIDs: Array(selectedBuildingIDs),
            targetCol: col,
            targetRow: row,
            issuingPlayerIndex: snapshot.localPlayerIndex
        )

        statusMessage = rallySet ? "Rally point set" : "Rally failed"
        if rallySet {
            applySnapshot(simulation.snapshot())
        } else {
            updateHUD(snapshot: snapshot)
        }
    }

    override func otherMouseDown(with _: NSEvent) {
        dragMode = .panning
        clearMarquee()
    }

    override func otherMouseDragged(with event: NSEvent) {
        panCamera(with: event)
    }

    override func otherMouseUp(with _: NSEvent) {
        dragMode = .none
    }

    override func scrollWheel(with event: NSEvent) {
        guard let view else { return }

        let pointInView = view.convert(event.locationInWindow, from: nil)
        let beforeZoomPoint = convertPoint(fromView: pointInView)

        let zoomFactor = 1 - (event.scrollingDeltaY * 0.05)
        let proposedScale = cameraNode.xScale * zoomFactor
        let clampedScale = max(0.35, min(3.5, proposedScale))
        cameraNode.setScale(clampedScale)

        let afterZoomPoint = convertPoint(fromView: pointInView)
        cameraNode.position.x += beforeZoomPoint.x - afterZoomPoint.x
        cameraNode.position.y += beforeZoomPoint.y - afterZoomPoint.y
    }

    private func configureHUD() {
        hudBackground.fillColor = SKColor(calibratedWhite: 0.02, alpha: 0.72)
        hudBackground.strokeColor = SKColor(calibratedWhite: 1.0, alpha: 0.22)
        hudBackground.lineWidth = 1
        hudBackground.position = CGPoint(x: size.width * 0.5, y: 44)
        hudBackground.zPosition = 1000

        hudLabel.fontSize = 11
        hudLabel.fontColor = .white
        hudLabel.verticalAlignmentMode = .center
        hudLabel.horizontalAlignmentMode = .center
        hudLabel.position = CGPoint(x: size.width * 0.5, y: 44)
        hudLabel.zPosition = 1001

        cameraNode.addChild(hudBackground)
        cameraNode.addChild(hudLabel)
        layoutHUD()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        layoutHUD()
    }

    private func layoutHUD() {
        let width = max(320, min(760, size.width - 40))
        let path = CGPath(
            roundedRect: CGRect(x: -width / 2, y: -24, width: width, height: 48),
            cornerWidth: 8,
            cornerHeight: 8,
            transform: nil
        )
        hudBackground.path = path
        hudBackground.position = CGPoint(x: size.width * 0.5, y: 44)
        hudLabel.position = CGPoint(x: size.width * 0.5, y: 44)
    }

    private func queueProduction(role: GameUnitRole) -> Bool {
        guard let simulation, let snapshot = latestSnapshot else { return false }
        guard !selectedBuildingIDs.isEmpty else {
            statusMessage = "Select a production building first"
            updateHUD(snapshot: snapshot)
            return true
        }

        let success = simulation.enqueueProduction(
            buildingIDs: Array(selectedBuildingIDs),
            unitRole: role,
            issuingPlayerIndex: snapshot.localPlayerIndex
        )

        if success {
            statusMessage = "Queued \(role.shortLabel)"
            applySnapshot(simulation.snapshot())
        } else {
            statusMessage = "Queue failed (cost/supply/building)"
            updateHUD(snapshot: snapshot)
        }

        return true
    }

    private func resetSimulation(for map: RTSMap) {
        simulation = GameSimulation(map: map, localPlayerIndex: 1)
        latestSnapshot = nil
        selectedUnitIDs.removeAll()
        selectedBuildingIDs.removeAll()
        controlGroups.removeAll()
        pendingBuildType = nil
        pendingAttackMove = false
        statusMessage = "Ready"

        unitVisuals.removeAll()
        resourceVisuals.removeAll()
        buildingVisuals.removeAll()
        unitFacingByID.removeAll()
        unitAnimationKeyByID.removeAll()
        unitHullAngleByID.removeAll()
        unitTurretAngleByID.removeAll()
        unitNode.removeAllChildren()
        resourceNode.removeAllChildren()
        buildingNode.removeAllChildren()
        rallyNode.removeAllChildren()

        lastUpdateTime = nil
        tickAccumulator = 0

        renderTerrain(map)
        renderFogLayerSkeleton(map)
        clearMarquee()

        let width = CGFloat(map.width) * Self.tileSize
        let height = CGFloat(map.height) * Self.tileSize
        cameraNode.position = CGPoint(x: width / 2, y: height / 2)
        cameraNode.setScale(1)

        if let simulation {
            applySnapshot(simulation.snapshot())
        }
    }

    private func applySnapshot(_ snapshot: GameSimulationSnapshot) {
        latestSnapshot = snapshot
        applyBuildingVisuals(snapshot: snapshot)
        renderRallyMarkers(snapshot: snapshot)
        applyResourceVisuals(snapshot: snapshot)
        applyUnitVisuals(snapshot: snapshot)
        applyFog(snapshot: snapshot)
        applySelectionState()
        updateHUD(snapshot: snapshot)
    }

    private func applyUnitVisuals(snapshot: GameSimulationSnapshot) {
        let unitsByID = dedupeByID(snapshot.units)

        for unit in snapshot.units {
            let visibleToLocal = unit.ownerPlayerIndex == snapshot.localPlayerIndex || isUnitVisibleToLocal(unit: unit, snapshot: snapshot)

            if unitVisuals[unit.id] == nil {
                unitVisuals[unit.id] = makeUnitVisual(for: unit)
                if let visual = unitVisuals[unit.id] {
                    unitNode.addChild(visual.root)
                }
            }

            guard let visual = unitVisuals[unit.id] else { continue }
            visual.root.position = scenePoint(for: unit.position)
            visual.root.isHidden = !visibleToLocal

            if usesTankVisual(for: unit), applyTankVisual(for: unit, visual: visual, snapshot: snapshot) {
                visual.body.isHidden = true
                visual.sprite.isHidden = true
                visual.tankTrackLeft.isHidden = false
                visual.tankTrackRight.isHidden = false
                visual.tankHull.isHidden = false
                visual.tankTurret.isHidden = false
                visual.label.isHidden = true
            } else if usesWarriorSprite(for: unit), applyWarriorAnimation(for: unit, visual: visual) {
                visual.body.isHidden = true
                visual.sprite.isHidden = false
                visual.tankTrackLeft.isHidden = true
                visual.tankTrackRight.isHidden = true
                visual.tankHull.isHidden = true
                visual.tankTurret.isHidden = true
                visual.label.isHidden = true
            } else {
                visual.body.isHidden = false
                visual.sprite.isHidden = true
                visual.tankTrackLeft.isHidden = true
                visual.tankTrackRight.isHidden = true
                visual.tankHull.isHidden = true
                visual.tankTurret.isHidden = true
                visual.label.isHidden = false
                visual.body.fillColor = factionColor(for: unit.faction)
                visual.label.text = unit.role == .worker && unit.cargoAmount > 0 ? "W*" : unit.role.shortLabel
            }
        }

        let staleUnitIDs = Set(unitVisuals.keys).subtracting(unitsByID.keys)
        for staleID in staleUnitIDs {
            unitVisuals[staleID]?.root.removeFromParent()
            unitVisuals.removeValue(forKey: staleID)
            unitFacingByID.removeValue(forKey: staleID)
            unitAnimationKeyByID.removeValue(forKey: staleID)
            unitHullAngleByID.removeValue(forKey: staleID)
            unitTurretAngleByID.removeValue(forKey: staleID)
            selectedUnitIDs.remove(staleID)

            for group in controlGroups.keys.sorted() {
                controlGroups[group]?.remove(staleID)
            }
        }
    }

    private func applyResourceVisuals(snapshot: GameSimulationSnapshot) {
        let resourcesByID = dedupeByID(snapshot.resources)

        for resource in snapshot.resources {
            if resourceVisuals[resource.id] == nil {
                let root = SKShapeNode(circleOfRadius: Self.tileSize * 0.28)
                root.lineWidth = 1.2
                root.strokeColor = SKColor(calibratedWhite: 0.12, alpha: 1.0)
                root.zPosition = 12

                let label = SKLabelNode(fontNamed: "Menlo-Bold")
                label.fontSize = 9
                label.fontColor = .black
                label.verticalAlignmentMode = .center
                label.zPosition = 13
                root.addChild(label)

                resourceVisuals[resource.id] = ResourceVisual(root: root, label: label)
                resourceNode.addChild(root)
            }

            guard let visual = resourceVisuals[resource.id] else { continue }
            visual.root.position = tileCenter(col: resource.col, row: resource.row, mapHeight: snapshot.height)
            visual.root.fillColor = resourceColor(for: resource.type)
            visual.label.text = resource.amount > 99 ? "\(resource.amount / 10)" : "\(resource.amount)"

            let fogState = fogStateAt(col: resource.col, row: resource.row, snapshot: snapshot)
            switch fogState {
            case .visible:
                visual.root.isHidden = false
                visual.root.alpha = 1
            case .explored:
                visual.root.isHidden = false
                visual.root.alpha = 0.45
            case .hidden:
                visual.root.isHidden = true
            }
        }

        let staleResourceIDs = Set(resourceVisuals.keys).subtracting(resourcesByID.keys)
        for staleID in staleResourceIDs {
            resourceVisuals[staleID]?.root.removeFromParent()
            resourceVisuals.removeValue(forKey: staleID)
        }
    }

    private func applyBuildingVisuals(snapshot: GameSimulationSnapshot) {
        let buildingsByID = dedupeByID(snapshot.buildings)

        for building in snapshot.buildings {
            if buildingVisuals[building.id] == nil {
                let root = SKShapeNode(rectOf: CGSize(width: Self.tileSize * 0.92, height: Self.tileSize * 0.92), cornerRadius: 4)
                root.lineWidth = 2
                root.zPosition = 16

                let label = SKLabelNode(fontNamed: "Menlo-Bold")
                label.fontSize = 9
                label.fontColor = .white
                label.verticalAlignmentMode = .center
                label.zPosition = 17
                root.addChild(label)

                buildingVisuals[building.id] = BuildingVisual(root: root, label: label)
                buildingNode.addChild(root)
            }

            guard let visual = buildingVisuals[building.id] else { continue }
            visual.root.position = tileCenter(col: building.col, row: building.row, mapHeight: snapshot.height)
            visual.root.fillColor = buildingColor(for: building.type, faction: building.faction)

            let healthLabel = max(0, building.health)
            if building.isCompleted {
                if let firstQueue = building.queue.first {
                    visual.label.text = "\(building.type.shortLabel) \(firstQueue.role.shortLabel)\(building.queue.count) \(healthLabel)"
                } else {
                    visual.label.text = "\(building.type.shortLabel) \(healthLabel)"
                }
                visual.root.alpha = 1
            } else {
                let total = max(1, building.constructionTotalTicks)
                let complete = max(0, total - building.constructionRemainingTicks)
                let pct = min(99, (complete * 100) / total)
                visual.label.text = "\(building.type.shortLabel) \(pct)% \(healthLabel)"
                visual.root.alpha = 0.72
            }

            let isFriendly = building.ownerPlayerIndex == snapshot.localPlayerIndex
            let fogState = fogStateAt(col: building.col, row: building.row, snapshot: snapshot)

            if isFriendly {
                visual.root.isHidden = false
            } else {
                switch fogState {
                case .visible:
                    visual.root.isHidden = false
                    visual.root.alpha *= 1
                case .explored:
                    visual.root.isHidden = false
                    visual.root.alpha *= 0.45
                case .hidden:
                    visual.root.isHidden = true
                }
            }
        }

        let staleBuildingIDs = Set(buildingVisuals.keys).subtracting(buildingsByID.keys)
        for staleID in staleBuildingIDs {
            buildingVisuals[staleID]?.root.removeFromParent()
            buildingVisuals.removeValue(forKey: staleID)
            selectedBuildingIDs.remove(staleID)
        }
    }

    private func renderRallyMarkers(snapshot: GameSimulationSnapshot) {
        rallyNode.removeAllChildren()

        let localPlayerIndex = snapshot.localPlayerIndex
        let rallyBuildings = snapshot.buildings.filter { building in
            building.ownerPlayerIndex == localPlayerIndex
                && building.isCompleted
                && (building.type == .barracks || building.type == .xenoHatch)
                && building.rallyCol != nil
                && building.rallyRow != nil
        }

        for building in rallyBuildings {
            guard let rallyCol = building.rallyCol, let rallyRow = building.rallyRow else { continue }
            guard let map = loadedMap, map.isInBounds(col: rallyCol, row: rallyRow) else { continue }

            let from = tileCenter(col: building.col, row: building.row, mapHeight: snapshot.height)
            let to = tileCenter(col: rallyCol, row: rallyRow, mapHeight: snapshot.height)

            let path = CGMutablePath()
            path.move(to: from)
            path.addLine(to: to)
            let line = SKShapeNode(path: path)
            line.strokeColor = factionColor(for: building.faction).withAlphaComponent(0.8)
            line.lineWidth = 1.2
            line.zPosition = 18
            rallyNode.addChild(line)

            let marker = SKShapeNode(circleOfRadius: Self.tileSize * 0.16)
            marker.fillColor = factionColor(for: building.faction)
            marker.strokeColor = SKColor(calibratedWhite: 0.08, alpha: 1.0)
            marker.lineWidth = 1
            marker.position = to
            marker.zPosition = 19
            rallyNode.addChild(marker)
        }
    }

    private func makeUnitVisual(for unit: GameUnit) -> UnitVisual {
        let root = SKNode()

        let selectionRing = SKShapeNode(circleOfRadius: Self.tileSize * 0.34)
        selectionRing.strokeColor = .white
        selectionRing.lineWidth = 2
        selectionRing.glowWidth = 0.6
        selectionRing.isHidden = true
        selectionRing.zPosition = 30
        root.addChild(selectionRing)

        let body = SKShapeNode(circleOfRadius: Self.tileSize * 0.24)
        body.fillColor = factionColor(for: unit.faction)
        body.strokeColor = SKColor(calibratedWhite: 0.08, alpha: 1.0)
        body.lineWidth = 1.5
        body.zPosition = 31
        root.addChild(body)

        let trackSize = CGSize(width: Self.tileSize * 0.22, height: Self.tileSize * 0.96)
        let tankTrackLeft = SKSpriteNode(color: .clear, size: trackSize)
        tankTrackLeft.position = CGPoint(x: -Self.tileSize * 0.24, y: 0)
        tankTrackLeft.zPosition = 30.5
        tankTrackLeft.isHidden = true
        root.addChild(tankTrackLeft)

        let tankTrackRight = SKSpriteNode(color: .clear, size: trackSize)
        tankTrackRight.position = CGPoint(x: Self.tileSize * 0.24, y: 0)
        tankTrackRight.zPosition = 30.5
        tankTrackRight.xScale = -1
        tankTrackRight.isHidden = true
        root.addChild(tankTrackRight)

        let tankHull = SKSpriteNode(color: .clear, size: CGSize(width: Self.tileSize * 1.12, height: Self.tileSize * 1.12))
        tankHull.zPosition = 31.25
        tankHull.isHidden = true
        root.addChild(tankHull)

        let tankTurret = SKSpriteNode(color: .clear, size: CGSize(width: Self.tileSize * 1.12, height: Self.tileSize * 1.12))
        tankTurret.zPosition = 31.5
        tankTurret.isHidden = true
        root.addChild(tankTurret)

        let sprite = SKSpriteNode(color: .clear, size: CGSize(width: Self.tileSize * 1.5, height: Self.tileSize * 1.5))
        sprite.zPosition = 31
        sprite.isHidden = true
        root.addChild(sprite)

        let label = SKLabelNode(text: unit.role.shortLabel)
        label.fontName = "Menlo-Bold"
        label.fontSize = 10
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        label.position = CGPoint(x: 0, y: -Self.tileSize * 0.36)
        label.zPosition = 32
        root.addChild(label)

        return UnitVisual(
            root: root,
            body: body,
            sprite: sprite,
            tankTrackLeft: tankTrackLeft,
            tankTrackRight: tankTrackRight,
            tankHull: tankHull,
            tankTurret: tankTurret,
            selectionRing: selectionRing,
            label: label
        )
    }

    private func usesTankVisual(for unit: GameUnit) -> Bool {
        unit.role != .worker
    }

    @discardableResult
    private func applyTankVisual(for unit: GameUnit, visual: UnitVisual, snapshot: GameSimulationSnapshot) -> Bool {
        ensureTankAssetsLoaded()

        guard let tankArchetypes else { return false }
        let tankClass = tankClass(for: unit)
        let color = tankColor(forPlayerIndex: unit.ownerPlayerIndex)
        guard let loadout = tankArchetypes.loadout(for: tankClass, color: color) else {
            return false
        }

        guard
            let hullTexture = loadTankTexture(for: loadout.hull),
            let turretTexture = loadTankTexture(for: loadout.weaponBase)
        else {
            return false
        }

        visual.tankHull.texture = hullTexture
        visual.tankTurret.texture = turretTexture

        let isMoving = unit.destination != nil || unit.attackMoveDestination != nil
        let activeTrackAsset: TankAssetManifest.AssetFile? = {
            if isMoving, let trackB = loadout.trackB, snapshot.tick.isMultiple(of: 2) {
                return trackB
            }
            return loadout.trackA ?? loadout.trackB
        }()

        if let activeTrackAsset, let trackTexture = loadTankTexture(for: activeTrackAsset) {
            visual.tankTrackLeft.texture = trackTexture
            visual.tankTrackRight.texture = trackTexture
            visual.tankTrackLeft.alpha = isMoving ? 1 : 0.85
            visual.tankTrackRight.alpha = isMoving ? 1 : 0.85
        } else {
            visual.tankTrackLeft.texture = nil
            visual.tankTrackRight.texture = nil
        }

        let previousHullAngle = unitHullAngleByID[unit.id] ?? 0
        let bodyAngle = tankAngle(for: unit, fallback: previousHullAngle)
        unitHullAngleByID[unit.id] = bodyAngle
        visual.tankHull.zRotation = bodyAngle
        visual.tankTrackLeft.zRotation = bodyAngle
        visual.tankTrackRight.zRotation = bodyAngle

        let previousTurretAngle = unitTurretAngleByID[unit.id] ?? bodyAngle
        let turretAngle = tankAngle(for: unit, fallback: previousTurretAngle)
        unitTurretAngleByID[unit.id] = turretAngle
        visual.tankTurret.zRotation = turretAngle

        return true
    }

    private func tankClass(for unit: GameUnit) -> TankClass {
        switch unit.role {
        case .worker:
            return .light
        case .scout:
            return .medium
        case .trooper:
            return .heavy
        }
    }

    private func tankColor(forPlayerIndex playerIndex: Int) -> TankPlayerColor {
        let colors = TankPlayerColor.allCases
        guard !colors.isEmpty else { return .A }
        let zeroBased = max(0, playerIndex - 1)
        return colors[zeroBased % colors.count]
    }

    private func ensureTankAssetsLoaded() {
        guard !tankAssetsDidLoad else { return }
        tankAssetsDidLoad = true

        do {
            let manifest = try TankAssetManifestLoader.loadFromBundle()
            let archetypes = try TankArenaArchetypeBuilder.buildV1Catalog(from: manifest)
            tankManifest = manifest
            tankArchetypes = archetypes
        } catch {
            NSLog("Tank asset load failed: \(String(describing: error))")
        }
    }

    private func loadTankTexture(for asset: TankAssetManifest.AssetFile) -> SKTexture? {
        if let cached = tankTextureCache[asset.path] {
            return cached
        }

        var image: NSImage?
        if let tankManifest {
            let baseURL = URL(fileURLWithPath: tankManifest.sourceRoot, isDirectory: true)
            let fileURL = baseURL.appendingPathComponent(asset.path)
            image = NSImage(contentsOf: fileURL)
        }

        if image == nil {
            let nestedTexture = SKTexture(imageNamed: asset.path)
            if nestedTexture.size() != .zero {
                nestedTexture.filteringMode = .nearest
                tankTextureCache[asset.path] = nestedTexture
                return nestedTexture
            }

            let flatName = (asset.name as NSString).deletingPathExtension
            let flatTexture = SKTexture(imageNamed: flatName)
            if flatTexture.size() != .zero {
                flatTexture.filteringMode = .nearest
                tankTextureCache[asset.path] = flatTexture
                return flatTexture
            }
        }

        guard let image else { return nil }
        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        tankTextureCache[asset.path] = texture
        return texture
    }

    private func tankAngle(for unit: GameUnit, fallback: CGFloat) -> CGFloat {
        if let destination = unit.destination {
            return tankAngle(from: unit.position, to: destination, fallback: fallback)
        }
        if let attackMoveDestination = unit.attackMoveDestination {
            return tankAngle(from: unit.position, to: attackMoveDestination, fallback: fallback)
        }
        return fallback
    }

    private func tankAngle(from source: GameWorldPoint, to destination: GameWorldPoint, fallback: CGFloat) -> CGFloat {
        let dx = CGFloat(destination.xMilli - source.xMilli)
        let dy = CGFloat(destination.yMilli - source.yMilli)
        guard abs(dx) >= 8 || abs(dy) >= 8 else { return fallback }
        return atan2(dy, dx) - (.pi * 0.5)
    }

    private func usesWarriorSprite(for unit: GameUnit) -> Bool {
        unit.faction == .human && (unit.role == .scout || unit.role == .trooper)
    }

    @discardableResult
    private func applyWarriorAnimation(for unit: GameUnit, visual: UnitVisual) -> Bool {
        ensureWarriorTexturesLoaded()

        let previousDirection = unitFacingByID[unit.id] ?? .front
        let direction = warriorDirection(for: unit, fallback: previousDirection)
        unitFacingByID[unit.id] = direction

        let state = warriorAnimationState(for: unit)
        guard
            let texturesByState = warriorTextures[direction],
            let textures = texturesByState[state],
            !textures.isEmpty
        else {
            return false
        }

        let animationKey = "\(direction.rawValue)-\(state.rawValue)"
        if unitAnimationKeyByID[unit.id] != animationKey {
            visual.sprite.removeAction(forKey: "warriorAnimation")
            let animate = SKAction.animate(with: textures, timePerFrame: timePerFrame(for: state), resize: false, restore: false)
            visual.sprite.run(.repeatForever(animate), withKey: "warriorAnimation")
            visual.sprite.texture = textures.first
            unitAnimationKeyByID[unit.id] = animationKey
        } else if visual.sprite.texture == nil {
            visual.sprite.texture = textures.first
        }

        return true
    }

    private func ensureWarriorTexturesLoaded() {
        guard !warriorTexturesDidLoad else { return }
        warriorTexturesDidLoad = true

        var loadedTextures: [WarriorDirection: [WarriorAnimationState: [SKTexture]]] = [:]
        let subdirectory = "Sprites/Warrior"

        for direction in WarriorDirection.allCases {
            var texturesByState: [WarriorAnimationState: [SKTexture]] = [:]
            for state in WarriorAnimationState.allCases {
                let frameCount = state == .idle ? 2 : 4
                let fileNames = (0 ..< frameCount).map { index in
                    "warrior_\(direction.rawValue)_\(state.rawValue)_\(index)"
                }

                let textures = fileNames.compactMap { fileName in
                    loadWarriorTexture(named: fileName, subdirectory: subdirectory)
                }

                if !textures.isEmpty {
                    texturesByState[state] = textures
                }
            }
            if !texturesByState.isEmpty {
                loadedTextures[direction] = texturesByState
            }
        }

        warriorTextures = loadedTextures
    }

    private func loadWarriorTexture(named name: String, subdirectory: String) -> SKTexture? {
        if let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: subdirectory),
           let image = NSImage(contentsOf: url)
        {
            let texture = SKTexture(image: image)
            texture.filteringMode = .nearest
            return texture
        }

        if let url = Bundle.main.url(forResource: name, withExtension: "png"),
           let image = NSImage(contentsOf: url)
        {
            let texture = SKTexture(image: image)
            texture.filteringMode = .nearest
            return texture
        }

        // Fallback in case the bundle flattens resource paths.
        let nestedTexture = SKTexture(imageNamed: "\(subdirectory)/\(name)")
        if nestedTexture.size() != .zero {
            nestedTexture.filteringMode = .nearest
            return nestedTexture
        }

        let flatTexture = SKTexture(imageNamed: name)
        if flatTexture.size() != .zero {
            flatTexture.filteringMode = .nearest
            return flatTexture
        }
        return nil
    }

    private func warriorDirection(for unit: GameUnit, fallback: WarriorDirection) -> WarriorDirection {
        if let destination = unit.destination {
            return warriorDirection(from: unit.position, to: destination, fallback: fallback)
        }
        if let attackMoveDestination = unit.attackMoveDestination {
            return warriorDirection(from: unit.position, to: attackMoveDestination, fallback: fallback)
        }
        return fallback
    }

    private func warriorDirection(from source: GameWorldPoint, to destination: GameWorldPoint, fallback: WarriorDirection) -> WarriorDirection {
        let dx = destination.xMilli - source.xMilli
        let dy = destination.yMilli - source.yMilli

        guard abs(dx) >= 8 || abs(dy) >= 8 else { return fallback }

        if abs(dx) > abs(dy) {
            return dx > 0 ? .right : .left
        }

        return dy > 0 ? .back : .front
    }

    private func warriorAnimationState(for unit: GameUnit) -> WarriorAnimationState {
        if unit.attackCooldownTicks > 0 {
            return .attack
        }
        if unit.destination != nil {
            return .walk
        }
        return .idle
    }

    private func timePerFrame(for state: WarriorAnimationState) -> TimeInterval {
        switch state {
        case .idle:
            return 0.2
        case .walk:
            return 0.1
        case .attack:
            return 0.08
        }
    }

    private func applySelectionState() {
        for (unitID, visual) in unitVisuals {
            visual.selectionRing.isHidden = !selectedUnitIDs.contains(unitID)
        }

        for (buildingID, visual) in buildingVisuals {
            let selected = selectedBuildingIDs.contains(buildingID)
            visual.root.lineWidth = selected ? 3 : 2
            visual.root.strokeColor = selected
                ? SKColor.white
                : SKColor(calibratedWhite: 0.10, alpha: 1.0)
        }
    }

    private func clearMarquee() {
        marqueeStartPoint = nil
        marqueeAdditiveSelection = false
        marqueeNode.path = nil
    }

    private func updateMarquee(from start: CGPoint, to end: CGPoint) {
        let rect = selectionRect(from: start, to: end)
        marqueeNode.path = CGPath(rect: rect, transform: nil)
    }

    private func selectionRect(from start: CGPoint, to end: CGPoint) -> CGRect {
        CGRect(
            x: min(start.x, end.x),
            y: min(start.y, end.y),
            width: abs(end.x - start.x),
            height: abs(end.y - start.y)
        )
    }

    private func applyFog(snapshot: GameSimulationSnapshot) {
        guard fogTiles.count == snapshot.fog.count else { return }

        for index in snapshot.fog.indices {
            let tileNode = fogTiles[index]
            switch snapshot.fog[index] {
            case .visible:
                tileNode.alpha = 0.0
            case .explored:
                tileNode.alpha = 0.42
            case .hidden:
                tileNode.alpha = 0.88
            }
        }
    }

    private func updateHUD(snapshot: GameSimulationSnapshot) {
        let player = snapshot.localPlayer
        let groupInfo = controlGroups.keys.sorted().map(String.init).joined(separator: "")
        let groups = groupInfo.isEmpty ? "-" : groupInfo
        let mode: String
        if pendingAttackMove {
            mode = "ATK"
        } else if let pendingBuildType {
            mode = pendingBuildType.shortLabel
        } else {
            mode = "Normal"
        }
        hudLabel.text = "Tick \(snapshot.tick) | U:\(selectedUnitIDs.count) B:\(selectedBuildingIDs.count) | Ore \(player.ore) Bio \(player.biomass) | Tech T\(player.techLevel) \(player.techProgress)% | Sup \(player.supplyUsed)/\(player.supplyCap) | Mode \(mode) | G[\(groups)] | \(statusMessage)"
    }

    private func friendlyUnitID(at scenePoint: CGPoint, snapshot: GameSimulationSnapshot) -> Int? {
        let worldX = Int((scenePoint.x / Self.tileSize) * CGFloat(GameSimulation.milliTile))
        let worldY = Int((scenePoint.y / Self.tileSize) * CGFloat(GameSimulation.milliTile))
        let radius = 450
        let radiusSquared = radius * radius

        var bestMatch: (unitID: Int, distanceSquared: Int)?

        for unit in snapshot.units where unit.ownerPlayerIndex == snapshot.localPlayerIndex {
            let dx = unit.position.xMilli - worldX
            let dy = unit.position.yMilli - worldY
            let distanceSquared = (dx * dx) + (dy * dy)
            guard distanceSquared <= radiusSquared else { continue }

            if let currentBest = bestMatch {
                if distanceSquared < currentBest.distanceSquared || (distanceSquared == currentBest.distanceSquared && unit.id < currentBest.unitID) {
                    bestMatch = (unitID: unit.id, distanceSquared: distanceSquared)
                }
            } else {
                bestMatch = (unitID: unit.id, distanceSquared: distanceSquared)
            }
        }

        return bestMatch?.unitID
    }

    private func friendlyBuildingID(at scenePoint: CGPoint, snapshot: GameSimulationSnapshot) -> Int? {
        let worldX = Int((scenePoint.x / Self.tileSize) * CGFloat(GameSimulation.milliTile))
        let worldY = Int((scenePoint.y / Self.tileSize) * CGFloat(GameSimulation.milliTile))
        let radius = 520
        let radiusSquared = radius * radius

        var best: (id: Int, distanceSquared: Int)?
        for building in snapshot.buildings where building.ownerPlayerIndex == snapshot.localPlayerIndex {
            let center = tileCenter(col: building.col, row: building.row, mapHeight: snapshot.height)
            let bx = Int((center.x / Self.tileSize) * CGFloat(GameSimulation.milliTile))
            let by = Int((center.y / Self.tileSize) * CGFloat(GameSimulation.milliTile))

            let dx = bx - worldX
            let dy = by - worldY
            let distanceSquared = (dx * dx) + (dy * dy)
            guard distanceSquared <= radiusSquared else { continue }

            if let currentBest = best {
                if distanceSquared < currentBest.distanceSquared || (distanceSquared == currentBest.distanceSquared && building.id < currentBest.id) {
                    best = (id: building.id, distanceSquared: distanceSquared)
                }
            } else {
                best = (id: building.id, distanceSquared: distanceSquared)
            }
        }

        return best?.id
    }

    private func friendlyUnitIDs(in rect: CGRect, snapshot: GameSimulationSnapshot) -> Set<Int> {
        var ids: Set<Int> = []

        for unit in snapshot.units where unit.ownerPlayerIndex == snapshot.localPlayerIndex {
            let unitPoint = scenePoint(for: unit.position)
            if rect.contains(unitPoint) {
                ids.insert(unit.id)
            }
        }

        return ids
    }

    private func selectedWorkerIDs(snapshot: GameSimulationSnapshot) -> [Int] {
        let unitsByID = dedupeByID(snapshot.units)
        return selectedUnitIDs
            .sorted()
            .filter { unitID in
                guard let unit = unitsByID[unitID] else { return false }
                return unit.ownerPlayerIndex == snapshot.localPlayerIndex && unit.role == .worker
            }
    }

    private func hasSelectedWorkers(snapshot: GameSimulationSnapshot) -> Bool {
        !selectedWorkerIDs(snapshot: snapshot).isEmpty
    }

    private func resourceID(at scenePoint: CGPoint, map: RTSMap, snapshot: GameSimulationSnapshot) -> Int? {
        guard let clickTile = tileCoordinate(for: scenePoint, map: map) else { return nil }

        if let exact = snapshot.resources.first(where: { resource in
            resource.col == clickTile.col && resource.row == clickTile.row && fogStateAt(col: resource.col, row: resource.row, snapshot: snapshot) != .hidden
        }) {
            return exact.id
        }

        var nearby: (id: Int, score: Int)?
        for resource in snapshot.resources {
            guard fogStateAt(col: resource.col, row: resource.row, snapshot: snapshot) != .hidden else { continue }
            let dx = resource.col - clickTile.col
            let dy = resource.row - clickTile.row
            let score = (dx * dx) + (dy * dy)
            guard score <= 2 else { continue }

            if let currentNearby = nearby {
                if score < currentNearby.score {
                    nearby = (id: resource.id, score: score)
                }
            } else {
                nearby = (id: resource.id, score: score)
            }
        }

        return nearby?.id
    }

    private func centerCamera(on selectedIDs: Set<Int>, snapshot: GameSimulationSnapshot) {
        guard !selectedIDs.isEmpty else { return }

        let points = snapshot.units
            .filter { selectedIDs.contains($0.id) }
            .map { scenePoint(for: $0.position) }

        guard !points.isEmpty else { return }

        let sum = points.reduce(CGPoint.zero) { partial, point in
            CGPoint(x: partial.x + point.x, y: partial.y + point.y)
        }

        let center = CGPoint(x: sum.x / CGFloat(points.count), y: sum.y / CGFloat(points.count))
        cameraNode.run(SKAction.move(to: center, duration: 0.12))
    }

    private func isUnitVisibleToLocal(unit: GameUnit, snapshot: GameSimulationSnapshot) -> Bool {
        guard
            let map = loadedMap,
            let tile = tileCoordinate(for: unit.position, map: map)
        else {
            return false
        }

        return fogStateAt(col: tile.col, row: tile.row, snapshot: snapshot) == .visible
    }

    private func fogStateAt(col: Int, row: Int, snapshot: GameSimulationSnapshot) -> FogTileState {
        guard
            let map = loadedMap,
            let index = map.tileIndex(col: col, row: row),
            snapshot.fog.indices.contains(index)
        else {
            return .hidden
        }

        return snapshot.fog[index]
    }

    private func renderTerrain(_ map: RTSMap) {
        terrainNode.removeAllChildren()

        guard
            let terrainLayerIndex = map.terrainLayerIndex,
            map.layers.indices.contains(terrainLayerIndex)
        else {
            return
        }

        let layer = map.layers[terrainLayerIndex]

        for row in 0 ..< map.height {
            for col in 0 ..< map.width {
                guard let index = map.tileIndex(col: col, row: row), layer.tiles.indices.contains(index) else { continue }

                let tileNode = SKSpriteNode(
                    color: terrainColor(tileID: layer.tiles[index]),
                    size: CGSize(width: Self.tileSize, height: Self.tileSize)
                )
                tileNode.anchorPoint = CGPoint(x: 0, y: 0)
                tileNode.position = worldOrigin(col: col, row: row, mapHeight: map.height)
                tileNode.zPosition = 1
                terrainNode.addChild(tileNode)
            }
        }
    }

    private func renderFogLayerSkeleton(_ map: RTSMap) {
        fogNode.removeAllChildren()
        fogTiles.removeAll(keepingCapacity: true)

        for row in 0 ..< map.height {
            for col in 0 ..< map.width {
                let fogTile = SKSpriteNode(color: SKColor(calibratedWhite: 0.02, alpha: 1.0), size: CGSize(width: Self.tileSize, height: Self.tileSize))
                fogTile.anchorPoint = CGPoint(x: 0, y: 0)
                fogTile.position = worldOrigin(col: col, row: row, mapHeight: map.height)
                fogTile.zPosition = 200
                fogNode.addChild(fogTile)
                fogTiles.append(fogTile)
            }
        }
    }

    private func panCamera(with event: NSEvent) {
        cameraNode.position.x -= event.deltaX * cameraNode.xScale
        cameraNode.position.y += event.deltaY * cameraNode.yScale
    }

    private func scenePoint(for worldPoint: GameWorldPoint) -> CGPoint {
        let factor = CGFloat(Self.tileSize) / CGFloat(GameSimulation.milliTile)
        return CGPoint(x: CGFloat(worldPoint.xMilli) * factor, y: CGFloat(worldPoint.yMilli) * factor)
    }

    private func tileCoordinate(for scenePoint: CGPoint, map: RTSMap) -> (col: Int, row: Int)? {
        let col = Int(floor(scenePoint.x / Self.tileSize))
        let rowFromBottom = Int(floor(scenePoint.y / Self.tileSize))
        let row = map.height - 1 - rowFromBottom

        guard map.isInBounds(col: col, row: row) else {
            return nil
        }

        return (col, row)
    }

    private func tileCoordinate(for worldPoint: GameWorldPoint, map: RTSMap) -> (col: Int, row: Int)? {
        let col = worldPoint.xMilli / GameSimulation.milliTile
        let rowFromBottom = worldPoint.yMilli / GameSimulation.milliTile
        let row = map.height - 1 - rowFromBottom
        guard map.isInBounds(col: col, row: row) else { return nil }
        return (col, row)
    }

    private func tileCenter(col: Int, row: Int, mapHeight: Int) -> CGPoint {
        let origin = worldOrigin(col: col, row: row, mapHeight: mapHeight)
        return CGPoint(x: origin.x + (Self.tileSize / 2), y: origin.y + (Self.tileSize / 2))
    }

    private func worldOrigin(col: Int, row: Int, mapHeight: Int) -> CGPoint {
        let yFromBottom = mapHeight - 1 - row
        return CGPoint(x: CGFloat(col) * Self.tileSize, y: CGFloat(yFromBottom) * Self.tileSize)
    }

    private func digit(from event: NSEvent) -> Int? {
        guard let characters = event.charactersIgnoringModifiers, characters.count == 1 else {
            return nil
        }

        guard let scalar = characters.unicodeScalars.first, CharacterSet.decimalDigits.contains(scalar) else {
            return nil
        }

        return Int(String(scalar))
    }

    private func commandCharacter(from event: NSEvent) -> String? {
        guard let characters = event.charactersIgnoringModifiers, characters.count == 1 else {
            return nil
        }

        return String(characters.uppercased())
    }
}
