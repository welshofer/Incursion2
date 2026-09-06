import Foundation

enum TerrainTile: UInt16, CaseIterable, Codable, Identifiable {
    case grass = 0
    case water = 1
    case forest = 2
    case mountain = 3

    var id: UInt16 { rawValue }

    var displayName: String {
        switch self {
        case .grass:
            return "Grass"
        case .water:
            return "Water"
        case .forest:
            return "Forest"
        case .mountain:
            return "Mountain"
        }
    }

    var isWalkable: Bool {
        switch self {
        case .water, .mountain:
            return false
        case .grass, .forest:
            return true
        }
    }
}

enum RTSLayerKind: String, Codable {
    case terrainBase
}

struct RTSMapLayer: Codable, Equatable {
    var kind: RTSLayerKind
    var width: Int
    var height: Int
    var tiles: [UInt16]
}

enum RTSMapObjectKind: String, Codable {
    case playerStart
    case oreField
    case biomassField
}

struct RTSMapObject: Identifiable, Codable, Equatable {
    var id: UUID
    var kind: RTSMapObjectKind
    var col: Int
    var row: Int
    var playerIndex: Int?
    var resourceAmount: Int?
}

struct RTSMapMetadata: Codable, Equatable {
    var name: String
    var author: String?
    var description: String?
    var recommendedPlayers: Int
    var createdAt: Date
    var modifiedAt: Date
}

enum ValidationSeverity: String {
    case warning
    case error
}

struct ValidationIssue: Identifiable, Hashable {
    var id: String
    var severity: ValidationSeverity
    var message: String
}

struct RTSMap: Codable, Equatable {
    var schemaVersion: Int
    var metadata: RTSMapMetadata
    var width: Int
    var height: Int
    var tilesetID: String
    var layers: [RTSMapLayer]
    var objects: [RTSMapObject]

    init(width: Int = 64, height: Int = 64, name: String = "New Map") {
        let now = Date()
        self.schemaVersion = 1
        self.metadata = RTSMapMetadata(
            name: name,
            author: nil,
            description: nil,
            recommendedPlayers: 2,
            createdAt: now,
            modifiedAt: now
        )
        self.width = width
        self.height = height
        self.tilesetID = "classic_v1"
        self.layers = [
            RTSMapLayer(
                kind: .terrainBase,
                width: width,
                height: height,
                tiles: Array(repeating: TerrainTile.grass.rawValue, count: width * height)
            )
        ]
        self.objects = []
    }

    var terrainLayerIndex: Int? {
        layers.firstIndex(where: { $0.kind == .terrainBase })
    }

    func tileIndex(col: Int, row: Int) -> Int? {
        guard isInBounds(col: col, row: row) else { return nil }
        return row * width + col
    }

    func isInBounds(col: Int, row: Int) -> Bool {
        col >= 0 && row >= 0 && col < width && row < height
    }

    func terrainTileID(col: Int, row: Int) -> UInt16? {
        guard
            let layerIndex = terrainLayerIndex,
            let index = tileIndex(col: col, row: row),
            layers.indices.contains(layerIndex),
            layers[layerIndex].tiles.indices.contains(index)
        else {
            return nil
        }
        return layers[layerIndex].tiles[index]
    }

    func tileIsWalkable(col: Int, row: Int) -> Bool {
        guard let tileID = terrainTileID(col: col, row: row), let tile = TerrainTile(rawValue: tileID) else {
            return true
        }
        return tile.isWalkable
    }

    func object(atCol col: Int, row: Int) -> RTSMapObject? {
        objects.last(where: { $0.col == col && $0.row == row })
    }

    func validationIssues() -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        let starts = objects.filter { $0.kind == .playerStart }
        let recommended = max(1, min(4, metadata.recommendedPlayers))

        if starts.count < recommended {
            issues.append(
                ValidationIssue(
                    id: "missing-starts",
                    severity: .warning,
                    message: "Missing player starts: expected \(recommended), found \(starts.count)."
                )
            )
        }

        if starts.count > recommended {
            issues.append(
                ValidationIssue(
                    id: "extra-starts",
                    severity: .warning,
                    message: "Too many player starts for recommended players (\(recommended))."
                )
            )
        }

        var byIndex: [Int: Int] = [:]
        for start in starts {
            guard let index = start.playerIndex else {
                issues.append(
                    ValidationIssue(
                        id: "missing-player-index-\(start.id)",
                        severity: .error,
                        message: "Player start \(start.id.uuidString.prefix(6)) is missing playerIndex."
                    )
                )
                continue
            }

            if index < 1 || index > 4 {
                issues.append(
                    ValidationIssue(
                        id: "out-of-range-\(start.id)",
                        severity: .error,
                        message: "Player start index \(index) is out of range (1-4)."
                    )
                )
            }

            byIndex[index, default: 0] += 1

            if !isInBounds(col: start.col, row: start.row) {
                issues.append(
                    ValidationIssue(
                        id: "out-of-bounds-\(start.id)",
                        severity: .error,
                        message: "Player start \(index) is out of map bounds."
                    )
                )
            } else if !tileIsWalkable(col: start.col, row: start.row) {
                issues.append(
                    ValidationIssue(
                        id: "blocked-start-\(start.id)",
                        severity: .warning,
                        message: "Player start \(index) is on a non-walkable tile."
                    )
                )
            }
        }

        for (index, count) in byIndex where count > 1 {
            issues.append(
                ValidationIssue(
                    id: "duplicate-index-\(index)",
                    severity: .error,
                    message: "Duplicate playerIndex \(index) found \(count)x."
                )
            )
        }

        return issues.sorted {
            if $0.severity == $1.severity {
                return $0.message < $1.message
            }
            return $0.severity == .error
        }
    }
}
