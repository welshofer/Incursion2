import Foundation

enum EditorTool: String, CaseIterable, Identifiable {
    case terrainBrush
    case placePlayerStart
    case placeOreField
    case placeBiomassField
    case select

    var id: String { rawValue }

    var label: String {
        switch self {
        case .terrainBrush:
            return "Terrain"
        case .placePlayerStart:
            return "Player Start"
        case .placeOreField:
            return "Ore Field"
        case .placeBiomassField:
            return "Biomass Field"
        case .select:
            return "Select"
        }
    }
}

@MainActor
final class EditorState: ObservableObject {
    @Published var selectedTool: EditorTool = .terrainBrush
    @Published var selectedTerrainTileID: UInt16 = TerrainTile.grass.rawValue
    @Published var selectedPlayerIndex: Int = 1
    @Published var selectedResourceAmount: Int = 700
    @Published var selectedObjectID: UUID?
}
