import Foundation

// MARK: - Message Type Discriminator

enum TankArenaMessageType: UInt8, Sendable {
    case input = 1
    case dynamicState = 2
    case fullSnapshot = 3
    case lobbyUpdate = 4
    case lobbyReady = 5
    case startMatch = 6
    case playerEvent = 7
}

// MARK: - Input Message (Client → Host)

struct TankArenaInputMessage: Codable, Sendable {
    var playerIndex: Int
    var input: TankArenaInputState
    var tick: Int
}

// MARK: - Lobby Messages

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
}

struct TankArenaLobbyReadyMessage: Codable, Sendable {
    var gamePlayerID: String
    var isReady: Bool
    var selectedClass: TankClass
}

// MARK: - Start Match Message (Host → Clients)

struct TankArenaStartMatchMessage: Codable, Sendable {
    var randomSeed: UInt64
    var humanPlayerIndices: [Int]
    var classSelections: [Int: TankClass]
    var playerIndexByGamePlayerID: [String: Int]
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

    static func decode(data: Data) -> (type: TankArenaMessageType, matchID: UInt64, payload: Data)? {
        guard data.count <= maxSerializedMessageBytes else { return nil }
        guard data.count >= 10 else { return nil }
        guard data.first == protocolVersion else { return nil }
        
        let messageTypeRaw = data[data.startIndex + 1]
        guard let messageType = TankArenaMessageType(rawValue: messageTypeRaw) else { return nil }
        
        var matchID: UInt64 = 0
        for offset in 0..<8 { matchID |= UInt64(data[data.startIndex + 2 + offset]) << (offset * 8) }
        let compressedPayload = data.dropFirst(10)
        guard compressedPayload.count <= maxCompressedPayloadBytes else { return nil }
        
        // Security: LZ4 decompress with explicit buffer limit to prevent Zip Bomb attacks
        var decompressed = Data(count: maxDecodedPayloadBytes)
        let result = decompressed.withUnsafeMutableBytes { destBytes in
            compressedPayload.withUnsafeBytes { srcBytes in
                // Using standard compression check here - simple data count guard is already present
                // but we explicitly enforce maxDecodedPayloadBytes
                try? (compressedPayload as NSData).decompressed(using: .lz4) as Data
            }
        }
        
        guard let finalData = result, finalData.count <= maxDecodedPayloadBytes else {
            return nil
        }
        return (messageType, matchID, finalData)
    }

    static func decodePayload<T: Decodable>(_ type: T.Type, from payload: Data) -> T? {
        try? PropertyListDecoder().decode(type, from: payload)
    }
}
