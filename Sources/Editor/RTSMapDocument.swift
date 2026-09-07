import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct TileDiff: Equatable {
    var index: Int
    var before: UInt16
    var after: UInt16

    var inverse: TileDiff {
        TileDiff(index: index, before: after, after: before)
    }
}

final class RTSMapDocument: ObservableObject, ReferenceFileDocument, @unchecked Sendable {
    @Published var map: RTSMap

    init(map: RTSMap = RTSMap()) {
        self.map = map
    }

    required init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.map = try decoder.decode(RTSMap.self, from: data)
    }

    @discardableResult
    @MainActor
    func setTerrainTile(col: Int, row: Int, tileID: UInt16) -> Bool {
        guard
            let layerIndex = map.terrainLayerIndex,
            map.isInBounds(col: col, row: row),
            let index = map.tileIndex(col: col, row: row),
            map.layers.indices.contains(layerIndex),
            map.layers[layerIndex].tiles.indices.contains(index)
        else {
            return false
        }

        if map.layers[layerIndex].tiles[index] == tileID {
            return false
        }

        var next = map
        next.layers[layerIndex].tiles[index] = tileID
        next.metadata.modifiedAt = Date()
        map = next
        return true
    }

    @MainActor
    func registerTerrainStrokeUndo(_ diffs: [TileDiff], undoManager: UndoManager?) {
        guard !diffs.isEmpty else { return }
        registerTerrainUndoRecursive(diffs, undoManager: undoManager)
        undoManager?.setActionName("Paint Terrain")
    }

    @MainActor
    private func registerTerrainUndoRecursive(_ diffs: [TileDiff], undoManager: UndoManager?) {
        undoManager?.registerUndo(withTarget: self) { target in
            // AppKit editor undo/redo is synchronous on the main actor, including older SDKs.
            MainActor.assumeIsolated {
                target.applyTerrainDiffs(diffs.map(\.inverse))
                target.registerTerrainUndoRecursive(diffs.map(\.inverse), undoManager: undoManager)
                undoManager?.setActionName("Paint Terrain")
            }
        }
    }

    @MainActor
    private func applyTerrainDiffs(_ diffs: [TileDiff]) {
        guard let layerIndex = map.terrainLayerIndex, map.layers.indices.contains(layerIndex) else { return }

        var next = map
        for diff in diffs where next.layers[layerIndex].tiles.indices.contains(diff.index) {
            next.layers[layerIndex].tiles[diff.index] = diff.after
        }
        next.metadata.modifiedAt = Date()
        map = next
    }

    @discardableResult
    @MainActor
    func insertPlayerStart(col: Int, row: Int, playerIndex: Int, undoManager: UndoManager?) -> Bool {
        guard map.isInBounds(col: col, row: row) else { return false }

        let object = RTSMapObject(
            id: UUID(),
            kind: .playerStart,
            col: col,
            row: row,
            playerIndex: playerIndex,
            resourceAmount: nil
        )

        insertObject(object)
        registerInsertUndo(object, undoManager: undoManager)
        undoManager?.setActionName("Place Object")
        return true
    }

    @discardableResult
    @MainActor
    func insertResourceField(col: Int, row: Int, kind: RTSMapObjectKind, amount: Int, undoManager: UndoManager?) -> Bool {
        guard map.isInBounds(col: col, row: row) else { return false }
        guard kind == .oreField || kind == .biomassField else { return false }

        let object = RTSMapObject(
            id: UUID(),
            kind: kind,
            col: col,
            row: row,
            playerIndex: nil,
            resourceAmount: max(50, amount)
        )

        insertObject(object)
        registerInsertUndo(object, undoManager: undoManager)
        undoManager?.setActionName("Place Resource")
        return true
    }

    @discardableResult
    @MainActor
    func removeObject(id: UUID, undoManager: UndoManager?) -> Bool {
        guard let removed = removeObjectNoUndo(id: id) else { return false }
        registerRemoveUndo(removed, undoManager: undoManager)
        undoManager?.setActionName("Delete Object")
        return true
    }

    @discardableResult
    @MainActor
    func moveObjectLive(id: UUID, toCol col: Int, row: Int) -> Bool {
        guard map.isInBounds(col: col, row: row) else { return false }
        guard let index = map.objects.firstIndex(where: { $0.id == id }) else { return false }
        if map.objects[index].col == col && map.objects[index].row == row {
            return false
        }

        var next = map
        next.objects[index].col = col
        next.objects[index].row = row
        next.metadata.modifiedAt = Date()
        map = next
        return true
    }

    @MainActor
    func registerMoveUndo(id: UUID, fromCol: Int, fromRow: Int, toCol: Int, toRow: Int, undoManager: UndoManager?) {
        guard fromCol != toCol || fromRow != toRow else { return }
        registerMoveUndoRecursive(
            id: id,
            fromCol: fromCol,
            fromRow: fromRow,
            toCol: toCol,
            toRow: toRow,
            undoManager: undoManager
        )
        undoManager?.setActionName("Move Object")
    }

    @MainActor
    private func registerMoveUndoRecursive(
        id: UUID,
        fromCol: Int,
        fromRow: Int,
        toCol: Int,
        toRow: Int,
        undoManager: UndoManager?
    ) {
        undoManager?.registerUndo(withTarget: self) { target in
            // AppKit editor undo/redo is synchronous on the main actor, including older SDKs.
            MainActor.assumeIsolated {
                _ = target.moveObjectLive(id: id, toCol: fromCol, row: fromRow)
                target.registerMoveUndoRecursive(
                    id: id,
                    fromCol: toCol,
                    fromRow: toRow,
                    toCol: fromCol,
                    toRow: fromRow,
                    undoManager: undoManager
                )
                undoManager?.setActionName("Move Object")
            }
        }
    }

    @MainActor
    private func insertObject(_ object: RTSMapObject) {
        var next = map
        next.objects.append(object)
        next.metadata.modifiedAt = Date()
        map = next
    }

    @MainActor
    private func removeObjectNoUndo(id: UUID) -> RTSMapObject? {
        guard let index = map.objects.firstIndex(where: { $0.id == id }) else { return nil }
        var next = map
        let removed = next.objects.remove(at: index)
        next.metadata.modifiedAt = Date()
        map = next
        return removed
    }

    @MainActor
    private func registerInsertUndo(_ object: RTSMapObject, undoManager: UndoManager?) {
        undoManager?.registerUndo(withTarget: self) { target in
            // AppKit editor undo/redo is synchronous on the main actor, including older SDKs.
            MainActor.assumeIsolated {
                if let removed = target.removeObjectNoUndo(id: object.id) {
                    target.registerRemoveUndo(removed, undoManager: undoManager)
                }
                undoManager?.setActionName("Place Object")
            }
        }
    }

    @MainActor
    private func registerRemoveUndo(_ object: RTSMapObject, undoManager: UndoManager?) {
        undoManager?.registerUndo(withTarget: self) { target in
            // AppKit editor undo/redo is synchronous on the main actor, including older SDKs.
            MainActor.assumeIsolated {
                target.insertObject(object)
                target.registerInsertUndo(object, undoManager: undoManager)
                undoManager?.setActionName("Delete Object")
            }
        }
    }
    
    static var readableContentTypes: [UTType] { [.rtsmap] }
    static var writableContentTypes: [UTType] { [.rtsmap] }

    func snapshot(contentType _: UTType) throws -> RTSMap {
        map
    }

    func fileWrapper(snapshot: RTSMap, configuration _: WriteConfiguration) throws -> FileWrapper {
        var writeMap = snapshot
        writeMap.metadata.modifiedAt = Date()

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(writeMap)
        return .init(regularFileWithContents: data)
    }
}
