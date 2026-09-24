# Networking

> Historical Incursion 1 reference. This is not the current Incursion 2
> implementation or build guide. See the [current overview](../README.md) and
> [Godot runtime guide](../GodotGame/README.md).

Incursion uses GameKit (Game Center) for peer-to-peer multiplayer with a host-authoritative simulation model. The network layer handles lobby management, state synchronization, client-side prediction, and rollback.

## Network Architecture

```mermaid
graph TB
    subgraph Host["Host (Player 1)"]
        HostSim["Authoritative<br/>Simulation"]
        HostScene["TankArenaScene<br/>(solo mode)"]
        HostNet["NetworkSession<br/>(host role)"]
    end

    subgraph Client1["Client (Player 2)"]
        C1Sim["Predicted<br/>Simulation"]
        C1Scene["TankArenaScene<br/>(client mode)"]
        C1Net["NetworkSession<br/>(client role)"]
    end

    subgraph Client2["Client (Player 3)"]
        C2Sim["Predicted<br/>Simulation"]
        C2Scene["TankArenaScene<br/>(client mode)"]
        C2Net["NetworkSession<br/>(client role)"]
    end

    subgraph GameCenter["Game Center"]
        GKMatch["GKMatch<br/>P2P Relay"]
    end

    HostNet <-->|"GKMatch"| GKMatch
    C1Net <-->|"GKMatch"| GKMatch
    C2Net <-->|"GKMatch"| GKMatch

    HostSim --> HostScene
    HostSim -->|"Snapshots"| HostNet
    HostNet -->|"Inputs"| HostSim

    C1Sim --> C1Scene
    C1Net -->|"Snapshots"| C1Sim
    C1Sim -->|"Inputs"| C1Net

    C2Sim --> C2Scene
    C2Net -->|"Snapshots"| C2Sim
    C2Sim -->|"Inputs"| C2Net
```

## Connection Lifecycle

```mermaid
sequenceDiagram
    participant Host
    participant GameCenter as Game Center
    participant Client

    Host->>GameCenter: Create GKMatch
    Client->>GameCenter: Join via invite / matchmaking
    GameCenter->>Host: playerConnected(Client)
    GameCenter->>Client: playerConnected(Host)

    Host->>Client: LobbyUpdate (player list, assignments)
    Client->>Host: LobbyReady (class selection, ready state)

    Note over Host,Client: All players ready

    Host->>Client: StartMatch (seed, class map, player indices)

    loop Game Loop
        Client->>Host: InputMessage (tick N, input state)
        Host->>Client: DynamicSnapshot (authoritative state)
        Host->>Client: FullSnapshot (periodic full sync)
    end

    Note over Host,Client: Match ends

    Host->>Client: PlayerEvent (game over)
```

## Message Types

```mermaid
graph LR
    subgraph Messages["Message Types"]
        Input["InputMessage<br/>tick + input state"]
        Dynamic["DynamicSnapshot<br/>lightweight delta"]
        Full["FullSnapshot<br/>complete state"]
        Lobby["LobbyUpdate<br/>player list"]
        Ready["LobbyReady<br/>ready + class"]
        Start["StartMatch<br/>seed + config"]
        Event["PlayerEvent<br/>game events"]
    end
```

| Message Type | Direction | Frequency | Reliability |
|---|---|---|---|
| `InputMessage` | Client → Host | Every tick (60/s) | Unreliable |
| `DynamicSnapshot` | Host → Clients | 30/s | Unreliable |
| `FullSnapshot` | Host → Clients | 12/s | Reliable |
| `LobbyUpdate` | Host → Clients | On change | Reliable |
| `LobbyReady` | Client → Host | On change | Reliable |
| `StartMatch` | Host → Clients | Once | Reliable |
| `PlayerEvent` | Any → All | On event | Reliable |

## Serialization

All messages use Apple's `PropertyListSerialization` in binary format, then compressed with LZ4:

```mermaid
flowchart LR
    Struct["Swift Struct"] -->|"PropertyListEncoder<br/>(binary)"| Plist["Binary Plist"]
    Plist -->|"LZ4 Compression"| Compressed["Compressed Data"]
    Compressed -->|"GKMatch.send()"| Network["Network"]
    Network -->|"LZ4 Decompress"| Plist2["Binary Plist"]
    Plist2 -->|"PropertyListDecoder"| Struct2["Swift Struct"]
```

The first byte of each message is the `TankArenaMessageType` raw value, followed by the compressed payload.

## Rate Limiting

The network session enforces per-type rate limits to prevent flooding:

| Message Type | Max Rate |
|---|---|
| Input | 120/sec |
| Dynamic Snapshot | 30/sec |
| Lobby Update | 12/sec |

Messages exceeding the rate limit are silently dropped. Rate tracking uses a sliding window.

## Client-Side Prediction

```mermaid
sequenceDiagram
    participant Client
    participant PredictedSim as Predicted Simulation
    participant Host
    participant AuthSim as Authoritative Simulation

    Note over Client: Tick 100 - Player presses W
    Client->>PredictedSim: Apply local input (tick 100)
    PredictedSim->>Client: Predicted state (tick 100)
    Client->>Host: InputMessage (tick 100)
    Client->>Client: Store input in buffer

    Note over Client: Tick 101 - Continue predicting
    Client->>PredictedSim: Apply local input (tick 101)

    Note over Host: Receives input, simulates
    Host->>AuthSim: Apply all inputs (tick 100)
    AuthSim->>Host: Authoritative state (tick 100)
    Host->>Client: DynamicSnapshot (tick 100)

    Note over Client: Receive authoritative tick 100
    Client->>Client: Compare predicted vs authoritative
    alt Mismatch detected
        Client->>PredictedSim: Rollback to authoritative state
        Client->>PredictedSim: Replay buffered inputs (101+)
        PredictedSim->>Client: Corrected predicted state
    else Match
        Client->>Client: Discard old input buffer entries
    end
```

### Jitter Buffer

The client maintains a dynamic jitter buffer for interpolation:

- Incoming snapshots are queued with timestamps
- Rendering interpolates between two buffered snapshots
- Buffer size adapts to observed network jitter
- Smooths out packet timing variance for fluid visuals

## Player Assignment

The host assigns player indices (0-3) to connected players:

```mermaid
flowchart TD
    PlayerJoins["Player connects"] --> HostAssign["Host assigns next<br/>available index (0-3)"]
    HostAssign --> BroadcastLobby["Broadcast LobbyUpdate<br/>to all players"]
    BroadcastLobby --> MatchStart{"Match starts?"}
    MatchStart -->|"Yes"| FillBots["Remaining indices<br/>filled with bots"]
    MatchStart -->|"No"| WaitReady["Wait for all ready"]
```

## Message Security

The network session applies sanitization to incoming messages:

- **Tick validation**: Input ticks must be within a reasonable range of the current tick
- **Index validation**: Player indices must match the sender's assigned index
- **Size limits**: Messages exceeding maximum expected size are dropped
- **Type validation**: Unknown message types are discarded

## Disconnect Handling

When a player disconnects mid-match:

1. Their tank continues with last known input (drifts to stop)
2. A bot can optionally take over their slot
3. The lobby state is updated for remaining players
4. If the host disconnects, the match ends for all clients
