import Foundation
import Compression

// MARK: - Message Type Discriminator

enum TankArenaMessageType: UInt8, Sendable {
    case input = 1
    case dynamicState = 2
    case fullSnapshot = 3
    case lobbyUpdate = 4
    case lobbyReady = 5
    case startMatch = 6
    case playerEvent = 7
    case terminalResult = 8
    case terminalAcknowledgment = 9
}

struct TankArenaTerminalAcknowledgment: Codable, Sendable {
    let tick: Int
}

// MARK: - Input Message (Client → Host)

struct TankArenaInputMessage: Codable, Sendable {
    var playerIndex: Int
    var input: TankArenaInputState
    var tick: Int
    /// Sample age is distinct from the monotonically advancing input sequence.
    var observedTick: Int? = nil
    var life: Int? = nil
    var actions: [TankArenaAction]? = nil
}

// MARK: - Lobby Messages

// Compatibility carries the selected battle length and exact match rules in each
// lobby update, ready acknowledgment and start packet. Readiness is rules-specific.

struct TankArenaLobbyPlayer: Codable, Equatable, Sendable {
    var gamePlayerID: String
    var displayName: String
    var playerIndex: Int
    var selectedClass: TankClass
    var isReady: Bool
    var isHost: Bool
}

struct TankArenaLobbyUpdateMessage: Codable, Sendable {
    var players: [TankArenaLobbyPlayer]
    var hostGamePlayerID: String
    var compatibility: TankArenaCompatibility? = nil
}

struct TankArenaLobbyReadyMessage: Codable, Sendable {
    var gamePlayerID: String
    var isReady: Bool
    var selectedClass: TankClass
    var compatibility: TankArenaCompatibility? = nil
}

// MARK: - Start Match Message (Host → Clients)

struct TankArenaStartMatchMessage: Codable, Sendable {
    var randomSeed: UInt64
    var humanPlayerIndices: [Int]
    var classSelections: [Int: TankClass]
    var playerIndexByGamePlayerID: [String: Int]
    var compatibility: TankArenaCompatibility? = nil
    var swapApproaches: Bool? = nil
}

// MARK: - Player Event Message

enum TankArenaPlayerEventType: String, Codable, Sendable {
    case convertedToBot
    case disconnected
}

struct TankArenaPlayerEventMessage: Codable, Sendable {
    var playerIndex: Int
    var event: TankArenaPlayerEventType
}

// MARK: - Serializer (Binary PropertyList + LZ4 compression)

enum TankArenaMessageSerializer {
    private static let protocolVersion: UInt8 = 4 // Restricted battlefield views include public standings
    private static let maxSerializedMessageBytes = 300_000
    private static let maxCompressedPayloadBytes = 280_000
    private static let maxDecodedPayloadBytes = 1_200_000

    static func encode<T: Encodable>(_ value: T, type: TankArenaMessageType, matchID: UInt64 = 0) -> Data? {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard let binaryData = try? encoder.encode(value) else { return nil }
        guard binaryData.count <= maxDecodedPayloadBytes else { return nil }
        
        guard let compressed = try? (binaryData as NSData).compressed(using: .lz4) as Data else { return nil }
        guard compressed.count <= maxCompressedPayloadBytes else { return nil }
        
        let protocolTag = Self.protocolVersion
        let typeTag = type.rawValue
        var result = Data()
        result.append(contentsOf: [protocolTag, typeTag])
        for shift in stride(from: 0, to: 64, by: 8) { result.append(UInt8(truncatingIfNeeded: matchID >> shift)) }
        result.append(compressed)
        return result
    }

    struct Header: Sendable {
        let type: TankArenaMessageType
        let matchID: UInt64
    }

    static func inspect(data: Data) -> Header? {
        guard data.count <= maxSerializedMessageBytes else { return nil }
        guard data.count >= 10 else { return nil }
        guard data.first == protocolVersion else { return nil }
        
        let messageTypeRaw = data[data.startIndex + 1]
        guard let messageType = TankArenaMessageType(rawValue: messageTypeRaw) else { return nil }
        
        var matchID: UInt64 = 0
        for offset in 0..<8 { matchID |= UInt64(data[data.startIndex + 2 + offset]) << (offset * 8) }
        let compressedPayload = data.dropFirst(10)
        guard compressedPayload.count <= maxCompressedPayloadBytes else { return nil }
        
        return Header(type: messageType, matchID: matchID)
    }

    static func decode(data: Data) -> (type: TankArenaMessageType, matchID: UInt64, payload: Data)? {
        guard let header = inspect(data: data) else { return nil }
        let compressedPayload = data.dropFirst(10)
        var finalData = Data()
        do {
            // The filter emits bounded chunks; never materialize an unbounded expanded payload.
            let filter = try OutputFilter(.decompress, using: .lz4, bufferCapacity: 32_768) { chunk in
                guard let chunk else { return }
                guard chunk.count <= maxDecodedPayloadBytes - finalData.count else {
                    throw CocoaError(.coderReadCorrupt)
                }
                finalData.append(chunk)
            }
            try filter.write(compressedPayload)
            try filter.finalize()
        } catch { return nil }
        return (header.type, header.matchID, finalData)
    }

    static func decodePayload<T: Decodable>(_ type: T.Type, from payload: Data) -> T? {
        try? PropertyListDecoder().decode(type, from: payload)
    }
}
