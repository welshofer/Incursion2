import AppKit
import SpriteKit

@MainActor
final class EditorScene: SKScene {
    static let tileSize: CGFloat = 32

    private enum DragMode {
        case none
        case panning
        case movingObject(id: UUID, startCol: Int, startRow: Int)
    }

    private let worldNode = SKNode()
    private let terrainNode = SKNode()
    private let objectNode = SKNode()
    private let gridNode = SKShapeNode()
    private let cameraNode = SKCameraNode()

    private weak var document: RTSMapDocument?
    private weak var editorState: EditorState?
    private weak var undoManagerRef: UndoManager?

    private var dragMode: DragMode = .none
    private var strokeDiffs: [Int: TileDiff] = [:]

    private var lastRenderedMap: RTSMap?
    private var lastSelectedObjectID: UUID?
    private var hasCenteredInitialCamera = false

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = .zero
        backgroundColor = SKColor(calibratedWhite: 0.08, alpha: 1.0)

        addChild(worldNode)
        worldNode.addChild(terrainNode)
        worldNode.addChild(gridNode)
        worldNode.addChild(objectNode)

        camera = cameraNode
        addChild(cameraNode)
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func sync(document: RTSMapDocument, editorState: EditorState, undoManager: UndoManager?) {
        self.document = document
        self.editorState = editorState
        undoManagerRef = undoManager

        let map = document.map
        if map != lastRenderedMap {
            renderMap(map)
            lastRenderedMap = map
        }

        if editorState.selectedObjectID != lastSelectedObjectID {
            renderObjects(map)
            lastSelectedObjectID = editorState.selectedObjectID
        }

        if !hasCenteredInitialCamera {
            centerCamera(on: map)
            hasCenteredInitialCamera = true
        }
    }

    private func renderMap(_ map: RTSMap) {
        renderTerrain(map)
        renderGrid(map)
        renderObjects(map)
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
        let tileSize = Self.tileSize

        for row in 0 ..< map.height {
            for col in 0 ..< map.width {
                guard let index = map.tileIndex(col: col, row: row), layer.tiles.indices.contains(index) else { continue }
                let tileID = layer.tiles[index]
                let tileNode = SKSpriteNode(color: terrainColor(tileID: tileID), size: CGSize(width: tileSize, height: tileSize))
                tileNode.anchorPoint = CGPoint(x: 0, y: 0)
                tileNode.position = worldOrigin(col: col, row: row, mapHeight: map.height)
                tileNode.zPosition = 1
                terrainNode.addChild(tileNode)
            }
        }
    }

    private func renderGrid(_ map: RTSMap) {
        let path = CGMutablePath()
        let tileSize = Self.tileSize
        let totalWidth = CGFloat(map.width) * tileSize
        let totalHeight = CGFloat(map.height) * tileSize

        for row in 0 ... map.height {
            let y = CGFloat(row) * tileSize
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: totalWidth, y: y))
        }

        for col in 0 ... map.width {
            let x = CGFloat(col) * tileSize
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x, y: totalHeight))
        }

        gridNode.path = path
        gridNode.lineWidth = 1.0
        gridNode.strokeColor = SKColor(calibratedWhite: 1.0, alpha: 0.12)
        gridNode.zPosition = 5
    }

    private func renderObjects(_ map: RTSMap) {
        objectNode.removeAllChildren()
        let selectedObjectID = editorState?.selectedObjectID

        for object in map.objects {
            switch object.kind {
            case .playerStart:
                let marker = SKShapeNode(circleOfRadius: Self.tileSize * 0.35)
                marker.fillColor = playerColor(index: object.playerIndex ?? 0)
                marker.lineWidth = object.id == selectedObjectID ? 3 : 1.5
                marker.strokeColor = object.id == selectedObjectID ? .white : SKColor(calibratedWhite: 0.2, alpha: 1.0)
                marker.position = tileCenter(col: object.col, row: object.row, mapHeight: map.height)
                marker.zPosition = 20
                objectNode.addChild(marker)

                let label = SKLabelNode(text: "P\(object.playerIndex ?? 0)")
                label.fontName = "Menlo-Bold"
                label.fontSize = 11
                label.fontColor = .white
                label.verticalAlignmentMode = .center
                label.position = marker.position
                label.zPosition = 21
                objectNode.addChild(label)
            case .oreField, .biomassField:
                let marker = SKShapeNode(rectOf: CGSize(width: Self.tileSize * 0.55, height: Self.tileSize * 0.55), cornerRadius: 4)
                marker.fillColor = object.kind == .oreField
                    ? resourceColor(for: .ore)
                    : resourceColor(for: .biomass)
                marker.lineWidth = object.id == selectedObjectID ? 3 : 1.5
                marker.strokeColor = object.id == selectedObjectID ? .white : SKColor(calibratedWhite: 0.2, alpha: 1.0)
                marker.position = tileCenter(col: object.col, row: object.row, mapHeight: map.height)
                marker.zPosition = 20
                objectNode.addChild(marker)

                let label = SKLabelNode(text: object.kind == .oreField ? "Ore" : "Bio")
                label.fontName = "Menlo-Bold"
                label.fontSize = 9
                label.fontColor = .black
                label.verticalAlignmentMode = .center
                label.position = marker.position
                label.zPosition = 21
                objectNode.addChild(label)
            }
        }
    }

    private func centerCamera(on map: RTSMap) {
        let width = CGFloat(map.width) * Self.tileSize
        let height = CGFloat(map.height) * Self.tileSize
        cameraNode.position = CGPoint(x: width / 2, y: height / 2)
        cameraNode.setScale(1)
    }

    override func mouseDown(with event: NSEvent) {
        guard let document, let editorState else { return }

        if event.modifierFlags.contains(.option) {
            dragMode = .panning
            return
        }

        switch editorState.selectedTool {
        case .terrainBrush:
            strokeDiffs.removeAll()
            paintTerrain(at: event.location(in: self))
        case .placePlayerStart:
            guard let (col, row) = tileCoordinate(for: event.location(in: self), map: document.map) else { return }
            _ = document.insertPlayerStart(
                col: col,
                row: row,
                playerIndex: editorState.selectedPlayerIndex,
                undoManager: undoManagerRef
            )
            editorState.selectedObjectID = nil
        case .placeOreField:
            guard let (col, row) = tileCoordinate(for: event.location(in: self), map: document.map) else { return }
            _ = document.insertResourceField(
                col: col,
                row: row,
                kind: .oreField,
                amount: editorState.selectedResourceAmount,
                undoManager: undoManagerRef
            )
            editorState.selectedObjectID = nil
        case .placeBiomassField:
            guard let (col, row) = tileCoordinate(for: event.location(in: self), map: document.map) else { return }
            _ = document.insertResourceField(
                col: col,
                row: row,
                kind: .biomassField,
                amount: editorState.selectedResourceAmount,
                undoManager: undoManagerRef
            )
            editorState.selectedObjectID = nil
        case .select:
            guard let (col, row) = tileCoordinate(for: event.location(in: self), map: document.map) else { return }
            if let object = document.map.object(atCol: col, row: row) {
                editorState.selectedObjectID = object.id
                dragMode = .movingObject(id: object.id, startCol: object.col, startRow: object.row)
            } else {
                editorState.selectedObjectID = nil
                dragMode = .none
            }
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let document, let editorState else { return }

        switch dragMode {
        case .panning:
            panCamera(with: event)
        case let .movingObject(id, _, _):
            guard editorState.selectedTool == .select else { return }
            guard let (col, row) = tileCoordinate(for: event.location(in: self), map: document.map) else { return }
            _ = document.moveObjectLive(id: id, toCol: col, row: row)
        case .none:
            if editorState.selectedTool == .terrainBrush {
                paintTerrain(at: event.location(in: self))
            }
        }
    }

    override func mouseUp(with _: NSEvent) {
        guard let document else {
            dragMode = .none
            return
        }

        if !strokeDiffs.isEmpty {
            let ordered = strokeDiffs.values.sorted { $0.index < $1.index }
            document.registerTerrainStrokeUndo(ordered, undoManager: undoManagerRef)
            strokeDiffs.removeAll()
        }

        if case let .movingObject(id, startCol, startRow) = dragMode,
           let object = document.map.objects.first(where: { $0.id == id })
        {
            document.registerMoveUndo(
                id: id,
                fromCol: startCol,
                fromRow: startRow,
                toCol: object.col,
                toRow: object.row,
                undoManager: undoManagerRef
            )
        }

        dragMode = .none
    }

    override func otherMouseDown(with _: NSEvent) {
        dragMode = .panning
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

    @discardableResult
    func handleDeleteKey() -> Bool {
        guard let editorState, let document, let objectID = editorState.selectedObjectID else { return false }
        let removed = document.removeObject(id: objectID, undoManager: undoManagerRef)
        if removed {
            editorState.selectedObjectID = nil
        }
        return removed
    }

    private func panCamera(with event: NSEvent) {
        cameraNode.position.x -= event.deltaX * cameraNode.xScale
        cameraNode.position.y += event.deltaY * cameraNode.yScale
    }

    private func paintTerrain(at scenePoint: CGPoint) {
        guard let document, let editorState else { return }
        let map = document.map

        guard
            let (col, row) = tileCoordinate(for: scenePoint, map: map),
            let index = map.tileIndex(col: col, row: row),
            let before = map.terrainTileID(col: col, row: row)
        else {
            return
        }

        let after = editorState.selectedTerrainTileID
        guard before != after else { return }

        if document.setTerrainTile(col: col, row: row, tileID: after) {
            if var existing = strokeDiffs[index] {
                existing.after = after
                strokeDiffs[index] = existing
            } else {
                strokeDiffs[index] = TileDiff(index: index, before: before, after: after)
            }
        }
    }

    private func tileCoordinate(for scenePoint: CGPoint, map: RTSMap) -> (Int, Int)? {
        let col = Int(floor(scenePoint.x / Self.tileSize))
        let rowFromBottom = Int(floor(scenePoint.y / Self.tileSize))
        let row = map.height - 1 - rowFromBottom

        guard map.isInBounds(col: col, row: row) else {
            return nil
        }

        return (col, row)
    }

    private func worldOrigin(col: Int, row: Int, mapHeight: Int) -> CGPoint {
        let yFromBottom = mapHeight - 1 - row
        return CGPoint(x: CGFloat(col) * Self.tileSize, y: CGFloat(yFromBottom) * Self.tileSize)
    }

    private func tileCenter(col: Int, row: Int, mapHeight: Int) -> CGPoint {
        let origin = worldOrigin(col: col, row: row, mapHeight: mapHeight)
        return CGPoint(x: origin.x + (Self.tileSize / 2), y: origin.y + (Self.tileSize / 2))
    }
}
