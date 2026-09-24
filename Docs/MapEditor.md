# Map Editor

> Historical Incursion 1 reference. This is not the current Incursion 2
> implementation or build guide. See the [current overview](../README.md) and
> [Godot runtime guide](../GodotGame/README.md).

Incursion includes a built-in document-based map editor for creating and editing RTS maps. The editor uses macOS document architecture with full undo/redo support and a custom `.rtsmap` file format.

## Editor Architecture

```mermaid
graph TB
    subgraph SwiftUI["SwiftUI Layer"]
        DocView["EditorDocumentView<br/>(toolbar, tool palette)"]
        ValPanel["ValidationPanelView"]
    end

    subgraph State["State Management"]
        EditorState["EditorState<br/>(@Observable)"]
        MapDoc["RTSMapDocument<br/>(ReferenceFileDocument)"]
        UndoMgr["UndoManager"]
    end

    subgraph SpriteKit["SpriteKit Layer"]
        Canvas["EditorCanvasView<br/>(NSViewRepresentable)"]
        Scene["EditorScene<br/>(SKScene)"]
    end

    subgraph Model["Data Model"]
        RTSMap["RTSMap"]
        Objects["RTSMapObject[]"]
        Layers["RTSMapLayer[]"]
    end

    DocView --> EditorState
    DocView --> MapDoc
    DocView --> ValPanel
    DocView --> Canvas
    Canvas --> Scene
    Scene --> MapDoc
    Scene --> EditorState
    MapDoc --> RTSMap
    RTSMap --> Objects
    RTSMap --> Layers
    MapDoc --> UndoMgr
```

## Tools

The editor provides two primary tools:

| Tool | Function |
|---|---|
| Terrain Brush | Paint terrain tiles on the map grid |
| Place Objects | Add player starts, ore fields, biomass fields |

### Terrain Types

| Terrain | Color | Description |
|---|---|---|
| Grass | Green | Default passable terrain |
| Water | Blue | Impassable water body |
| Forest | Dark green | Dense terrain |
| Mountain | Brown | Impassable high ground |

### Placeable Objects

| Object | Description | Constraints |
|---|---|---|
| Player Start | Spawn location for a player | Position, player index |
| Ore Field | Mineral resource node | Position, resource amount |
| Biomass Field | Organic resource node | Position, resource amount |

## Document Model

### RTSMap

```mermaid
classDiagram
    class RTSMap {
        +Int width
        +Int height
        +String name
        +RTSMapMetadata metadata
        +[RTSMapLayer] layers
        +[RTSMapObject] objects
        +validate() [String]
        +tileAt(x, y) TerrainTile
    }

    class RTSMapLayer {
        +String id
        +String name
        +[[TerrainTile]] tiles
    }

    class RTSMapObject {
        +UUID id
        +String type
        +CGPoint position
        +[String: AnyCodable] properties
    }

    class RTSMapMetadata {
        +String author
        +Date createdAt
        +Date modifiedAt
    }

    class TerrainTile {
        <<enum>>
        grass
        water
        forest
        mountain
    }

    RTSMap --> RTSMapLayer
    RTSMap --> RTSMapObject
    RTSMap --> RTSMapMetadata
    RTSMapLayer --> TerrainTile
```

### File Format

Maps are stored as `.rtsmap` files, which are JSON documents with a custom UTType:

```
UTType: com.welshofer.incursion.rtsmap
Conforms to: public.json
Extension: .rtsmap
MIME type: application/json
```

The document model uses `ReferenceFileDocument` for automatic file saving and restoration.

## Undo/Redo System

Every editing operation is registered with the document's `UndoManager`:

```mermaid
sequenceDiagram
    participant User
    participant Scene as EditorScene
    participant Doc as RTSMapDocument
    participant Undo as UndoManager

    User->>Scene: Paint terrain tile
    Scene->>Doc: setTile(x, y, newTile)
    Doc->>Doc: Store old tile value
    Doc->>Undo: Register undo action<br/>(restore old tile)
    Doc->>Doc: Apply new tile

    Note over User: User presses ⌘Z
    User->>Undo: Undo
    Undo->>Doc: setTile(x, y, oldTile)
    Doc->>Undo: Register redo action<br/>(restore new tile)
    Doc->>Doc: Apply old tile
```

Supported undo operations:
- Terrain tile changes
- Object placement
- Object movement (drag)
- Object deletion

## Interaction Modes

### Terrain Painting

```mermaid
flowchart TD
    Click["Mouse click/drag on grid"] --> Tool{"Active tool?"}
    Tool -->|"Terrain Brush"| Paint["Set tile at (x,y)<br/>to selected terrain type"]
    Tool -->|"Place Objects"| Place["Create new object<br/>at click position"]
    Paint --> Undo["Register undo"]
    Place --> Undo
```

### Object Selection and Movement

```mermaid
flowchart TD
    Click["Mouse click"] --> HitTest{"Hit existing<br/>object?"}
    HitTest -->|"Yes"| Select["Select object<br/>(highlight border)"]
    HitTest -->|"No"| Deselect["Clear selection"]

    Select --> Drag["Mouse drag"]
    Drag --> Move["Move object to<br/>new position"]
    Move --> Undo["Register undo<br/>(original position)"]

    Select --> Delete["Press Delete key"]
    Delete --> Remove["Remove object"]
    Remove --> UndoDelete["Register undo<br/>(restore object)"]
```

## Camera Controls

| Action | Input |
|---|---|
| Pan | Click and drag on empty space |
| Zoom | Scroll wheel |

## Map Validation

The `ValidationPanelView` displays validation results from `RTSMap.validate()`:

| Check | Requirement |
|---|---|
| Player starts | At least 2 player start positions |
| Resources | At least 1 resource field per player |
| Bounds | All objects within map boundaries |
| Connectivity | Players can reach resources (basic check) |

## Editor State

`EditorState` is an `@Observable` class tracking current UI state:

```swift
@MainActor
class EditorState {
    var selectedTool: EditorTool     // terrainBrush or placeObjects
    var selectedTile: TerrainTile    // current paint tile
    var playerIndex: Int             // for player start placement
    var resourceAmount: Int          // for resource field placement
    var selectedObjectID: UUID?      // currently selected object
}
```

## SpriteKit Scene

`EditorScene` renders:
- Terrain grid with colored tiles
- Grid line overlay
- Object markers (circles with type labels)
- Selection highlight (border on selected object)
- Camera with pan/zoom support

The scene listens for mouse events and delegates modifications to the `RTSMapDocument`.
