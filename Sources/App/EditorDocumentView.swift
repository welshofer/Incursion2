import SwiftUI

struct EditorDocumentView: View {
    @ObservedObject var document: RTSMapDocument
    @StateObject private var editorState = EditorState()
    @Environment(\.undoManager) private var undoManager

    @State private var playModeEnabled = false
    @State private var playCanvasMode: PlayCanvasMode = .rtsMap

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 280)
                .padding(12)

            Divider()

            centerPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            ValidationPanelView(issues: document.map.validationIssues())
                .frame(width: 300)
                .padding(12)
        }
        .toolbar {
            ToolbarItemGroup {
                Button(playModeEnabled ? "Back to Editor" : "Test Map") {
                    playModeEnabled.toggle()
                }

                if playModeEnabled {
                    Picker("Play Mode", selection: $playCanvasMode) {
                        Text("RTS").tag(PlayCanvasMode.rtsMap)
                        Text("Tank Arena").tag(PlayCanvasMode.tankArenaPrototype)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 220)
                }

                Button("Undo") {
                    undoManager?.undo()
                }

                Button("Redo") {
                    undoManager?.redo()
                }
            }
        }
    }

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                GroupBox("Map") {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Map name", text: mapNameBinding)
                        Stepper(
                            "Recommended players: \(document.map.metadata.recommendedPlayers)",
                            value: recommendedPlayersBinding,
                            in: 1 ... 4
                        )
                        Text("Size: \(document.map.width) x \(document.map.height)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                GroupBox("Tools") {
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("Tool", selection: $editorState.selectedTool) {
                            ForEach(EditorTool.allCases) { tool in
                                Text(tool.label).tag(tool)
                            }
                        }
                        .pickerStyle(.menu)

                        if editorState.selectedTool == .terrainBrush {
                            terrainPalette
                        }

                        if editorState.selectedTool == .placePlayerStart {
                            Stepper(
                                "Player index: \(editorState.selectedPlayerIndex)",
                                value: $editorState.selectedPlayerIndex,
                                in: 1 ... 4
                            )
                        }

                        if editorState.selectedTool == .placeOreField || editorState.selectedTool == .placeBiomassField {
                            Stepper(
                                "Resource amount: \(editorState.selectedResourceAmount)",
                                value: $editorState.selectedResourceAmount,
                                in: 50 ... 5000,
                                step: 50
                            )
                        }

                        if editorState.selectedTool == .select {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(selectedObjectLabel)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                Button("Delete Selected") {
                                    guard let selectedID = editorState.selectedObjectID else { return }
                                    let removed = document.removeObject(id: selectedID, undoManager: undoManager)
                                    if removed {
                                        editorState.selectedObjectID = nil
                                    }
                                }
                                .disabled(editorState.selectedObjectID == nil)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                GroupBox("Controls") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Pan: hold Option and drag (or middle mouse drag)")
                        Text("Zoom: scroll wheel")
                        Text("Paint: click/drag in Terrain tool")
                        Text("Place resources: Ore/Biomass tool + click")
                        Text("Move object: Select tool, click and drag")
                    }
                    .font(.caption)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var centerPane: some View {
        ZStack {
            if playModeEnabled {
                PlayCanvasView(map: document.map, mode: playCanvasMode)
                    .overlay(alignment: .topLeading) {
                        Text(playOverlayText)
                            .font(.caption)
                            .padding(8)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 6))
                            .padding(12)
                    }
            } else {
                EditorCanvasView(document: document, editorState: editorState, undoManager: undoManager)
            }
        }
        .background(Color.black)
    }

    private var terrainPalette: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(TerrainTile.allCases) { tile in
                Button {
                    editorState.selectedTerrainTileID = tile.rawValue
                } label: {
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(terrainColorForUI(tileID: tile.rawValue))
                            .frame(width: 16, height: 16)

                        Text(tile.displayName)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 2)
                }
                .buttonStyle(.bordered)
                .tint(editorState.selectedTerrainTileID == tile.rawValue ? .accentColor : nil)
            }
        }
    }

    private var playOverlayText: String {
        switch playCanvasMode {
        case .rtsMap:
            return "RTS Playtest: drag-select, right-click move/harvest/rally, A+click attack-move, B/X build, T/S queue, cmd+1-9 groups (AI enabled)"
        case .tankArenaPrototype:
            return "Tank Arena Prototype: W/S throttle, A/D hull turn, left/right arrow turret turn, space fire, E ability, M mine. Bots auto-fill to 4 players."
        }
    }

    private var selectedObjectLabel: String {
        guard let selectedID = editorState.selectedObjectID else {
            return "No object selected"
        }
        return "Selected: \(selectedID.uuidString.prefix(8))"
    }

    private var mapNameBinding: Binding<String> {
        Binding(
            get: { document.map.metadata.name },
            set: { newValue in
                var next = document.map
                next.metadata.name = newValue
                next.metadata.modifiedAt = Date()
                document.map = next
            }
        )
    }

    private var recommendedPlayersBinding: Binding<Int> {
        Binding(
            get: { document.map.metadata.recommendedPlayers },
            set: { newValue in
                var next = document.map
                next.metadata.recommendedPlayers = max(1, min(4, newValue))
                next.metadata.modifiedAt = Date()
                document.map = next
            }
        )
    }

    private func terrainColorForUI(tileID: UInt16) -> Color {
        switch TerrainTile(rawValue: tileID) {
        case .grass:
            return Color(red: 0.16, green: 0.47, blue: 0.20)
        case .water:
            return Color(red: 0.10, green: 0.27, blue: 0.60)
        case .forest:
            return Color(red: 0.06, green: 0.32, blue: 0.12)
        case .mountain:
            return Color(red: 0.45, green: 0.42, blue: 0.40)
        case .none:
            return .gray
        }
    }
}
