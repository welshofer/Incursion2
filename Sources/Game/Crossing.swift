import Foundation

// The coordinates use the same tile origin as the editable Blender scene.
struct Crossing: Decodable {
    struct Spawn: Decodable {
        var model: String
        var x: Double
        var y: Double
        var hull: Double
        var turret: Double
        var point: TankArenaVector2 { .init(x: 32 + x, y: 32 + y) }
    }
    var width: Int
    var height: Int
    var channel: Int
    var crossing: Int
    var tanks: [Spawn]
    var crates: [[Int]]
    var straw: [[Int]]
    var stone: [[Int]]
    var oak: [[Int]]

    static func read() throws -> Self {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("GodotGame/layout.json")
        else { throw CocoaError(.fileNoSuchFile) }
        let layout = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        guard layout.tanks.map(\.model) == ["vanguard", "juggernaut"],
              [layout.width, layout.height, layout.channel, layout.crossing].allSatisfy({
                  (2...60).contains($0) && $0.isMultiple(of: 2)
              }) else { throw CocoaError(.fileReadCorruptFile) }
        return layout
    }

    private func originalTerrain() throws -> [TankArenaTileType] {
        var tiles = Array(repeating: TankArenaTileType.rock, count: 4096)
        for y in (-height/2)..<(height/2) {
            for x in (-width/2)..<(width/2) {
                let road = (-crossing/2..<crossing/2).contains(y)
                let bank = x < 0 ? -4.74 : (y < 0 ? 5.63 : 9.41)
                let sideRoad = abs(Double(x) + 0.5 - bank) < 1.32
                let river = (-channel/2..<channel/2).contains(x)
                tiles[(32 + y)*64 + 32 + x] = river ? (road ? .bridge : .water) :
                    (road || sideRoad ? .road : .groundC)
            }
        }
        for (cells, kind) in [(crates + straw + stone, TankArenaTileType.barricade), (oak, .forest)] {
            for pair in cells {
                guard pair.count == 2, (-width/2..<width/2).contains(pair[0]),
                      (-height/2..<height/2).contains(pair[1]) else { throw CocoaError(.fileReadCorruptFile) }
                let i = (32 + pair[1])*64 + 32 + pair[0]
                guard tiles[i] == .groundC || tiles[i] == .road else { throw CocoaError(.fileReadCorruptFile) }
                tiles[i] = kind
            }
        }
        return tiles
    }

    enum Field: String, CaseIterable {
        case river, canyon, crossing
        var base: TankArenaMapSelection { self == .canyon ? .canyonPass : .riverValley }
        var playerCount: Int { self == .crossing ? 2 : 4 }
        var center: Int { self == .crossing ? 0 : 1 }
    }

    struct Site: Decodable {
        struct Route: Decodable { let x, y: Int }
        struct Landmark: Decodable { let x, y: Int }
        let routes: [Route]
        let landmarks: [Landmark]

        static func read(_ field: Field) throws -> Self {
            guard let url = Bundle.main.resourceURL?.appendingPathComponent("GodotGame/fields.json"),
                  let site = try JSONDecoder().decode([String: Site].self, from: Data(contentsOf: url))[field.rawValue],
                  site.routes.count == (field == .crossing ? 1 : 3),
                  site.routes.allSatisfy({ (8..<56).contains($0.x) && (3..<61).contains($0.y) }),
                  site.landmarks.allSatisfy({ (1..<62).contains($0.x) && (1..<62).contains($0.y) })
            else { throw CocoaError(.fileReadCorruptFile) }
            return site
        }
    }

    struct Deployment {
        let field: Field
        let lane: Int
        let heavy: Bool
        let scout: Bool
        let duel: Bool

        init?(_ code: String) {
            let parts = code.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 4, let field = Field(rawValue: String(parts[0])),
                  let lane = Int(parts[1]), (0...(field == .crossing ? 0 : 2)).contains(lane),
                  ["scout", "vanguard", "juggernaut"].contains(parts[2]), ["range", "duel"].contains(parts[3])
            else { return nil }
            self.field = field
            self.lane = lane
            heavy = parts[2] == "juggernaut"
            scout = parts[2] == "scout"
            duel = parts[3] == "duel"
        }
    }

    // The Swift playfield is the source of both collisions and render geometry. Nothing
    // in the renderer can move an obstacle, determine line of sight, or deal damage.
    func terrain(for field: Field, site: Site) throws -> [TankArenaTileType] {
        if field == .crossing { return try originalTerrain() }
        var tiles = try field.base.sourceMap().terrain
        func set(_ x: Int, _ y: Int, _ kind: TankArenaTileType) {
            tiles[y * 64 + x] = kind
        }
        func scatter(_ cells: [(Int, Int)], _ kind: TankArenaTileType) {
            for (x,y) in cells {
                let old = tiles[y * 64 + x]
                if old != .water && old != .bridge && old != .rock { set(x, y, kind) }
            }
        }
        if field == .river {
            // Keep a continuous four-tile channel. Cross streets and supply pads in
            // the original layout occasionally paint over an outside bend.
            for y in 1..<63 {
                let route = site.routes.first { ($0.y-2..<$0.y+2).contains(y) }
                // Straight quays at each bridge, with the bends between crossings.
                let spacing = min(y,64-y,abs(y-32))
                let offset = spacing <= 6 ? 0 : (spacing <= 9 ? 1 : 2)
                let center = route?.x ?? (32 + (y < 32 ? offset : -offset))
                for x in 27...36 where tiles[y*64+x] == .water || tiles[y*64+x] == .bridge {
                    set(x, y, .groundC)
                }
                for x in (center-2)..<(center+2) { set(x,y,route == nil ? .water : .bridge) }
            }
            // Preserve the near-bank sightlines and familiar hay, crates and orchard.
            for (cells, kind) in [(crates, TankArenaTileType.barricade), (straw, .barricade),
                                  (stone, .wall), (oak, .forest)] {
                scatter(cells.filter { abs($0[0]) <= 11 && abs($0[1]) <= 8 }
                    .map { (32 + $0[0],32 + $0[1]) }, kind)
            }
            scatter([(26,52),(24,47),(25,47),(25,46),(33,52),(34,52),(33,47),
                     (30,11),(31,11),(36,16),(39,11),(40,11)], .barricade)
            scatter([(25,53),(26,53),(26,54),(34,46),(34,45),(29,11),(29,10),(38,18),(39,18),
                     (39,17),(39,16),(43,45),(42,45),(41,45)], .wall)
            scatter([(24,54),(25,54),(23,46),(35,53),(34,54),(35,55),(36,54),(37,55),
                     (29,18),(30,19),(30,9),(31,9),(37,10),(38,10),(40,18),(40,19)], .forest)
        } else {
            // Quarry cuts, short parapets and a few islands of cover in the open.
            scatter([(25,36),(24,36),(23,36),(28,31),(28,30),(34,36),(35,36),(36,36),
                     (26,50),(27,50),(27,49),(34,50),(34,49),(38,55),(28,18),(27,18),
                     (25,13),(26,13),(26,12),(35,13),(36,13),(37,13)], .barricade)
            scatter([(23,37),(23,38),(24,38),(36,31),(37,31),(38,31),(38,30),
                     (21,55),(22,55),(23,55),(23,56),(36,49),(37,49),(37,48),
                     (37,18),(38,18),(39,18),(39,19),(22,13),(22,12),(21,12)], .wall)
            for (x,y) in [(19,6),(5,8),(28,7),(48,23),(16,40),(6,55),(17,19),(21,39),(26,59),(4,21)] {
                for (dx,dy) in [(0,0),(0,1),(1,0),(1,1),(2,0),(1,-1)] {
                    for index in [(y+dy)*64+x+dx, (63-y-dy)*64+(63-x-dx)] where tiles[index] == .groundB {
                        tiles[index] = .rock
                    }
                }
            }
            scatter([(24,39),(25,39),(26,40),(24,40),(41,30),(42,30),(43,29),
                     (26,55),(27,56),(24,55),(23,49),(24,49),(37,50),
                     (27,13),(28,12),(36,19),(37,20),(35,11),(34,10),(38,19)], .forest)
        }
        // Architectural footprints are solid and use the same two-by-two base as the kit.
        for landmark in site.landmarks {
            for dy in 0...1 { for dx in 0...1 {
                let x = landmark.x + dx, y = landmark.y + dy
                guard ![TankArenaTileType.water, .bridge].contains(tiles[y * 64 + x])
                    else { throw CocoaError(.fileReadCorruptFile) }
                set(x, y, .rock)
            } }
        }
        for route in site.routes {
            for y in (route.y-2)..<(route.y+2) { for x in (route.x-7)..<(route.x+7) {
                let deck = field == .river && (route.x-2..<route.x+2).contains(x)
                set(x,y,deck ? .bridge : .road)
            } }
        }
        // The middle route stays entirely open. Staggered screens at the other
        // approaches give a reversing hull a place to wait out its reload.
        if field == .river {
            scatter([(24,51),(25,51),(33,48),(34,48),(26,12),(27,12),(40,15),(41,15)], .barricade)
            // The river narrows the original longitudinal roads at the two outer bends.
            // Give both hulls room to drive the winding bank without scraping a quay.
            for y in 40...55 where !(48...51).contains(y) {
                for x in 26...27 {
                    set(x,y,.road)
                    set(63-x,63-y,.road)
                }
            }
        } else {
            scatter([(28,54),(29,54),(35,51),(36,51),(24,14),(25,14),(38,17),(39,17)], .wall)
        }
        return tiles
    }

    // Positions are tile centers. Each side has all six supply types in config order.
    // The main-road guns defend the flanks, outside the opening engagement.
    private func objectives(for field: Field) -> (supplies: [(Int, Int)], guns: [(Int, Int)]) {
        switch field {
        case .river:
            return ([(14,13), (26,29), (14,50), (27,23), (27,40), (5,32),
                     (49,50), (37,34), (49,13), (36,40), (36,23), (58,31)],
                    [(14,20), (49,43), (12,40), (51,23)])
        case .canyon:
            return ([(16,16), (26,32), (16,52), (23,24), (23,43), (5,34),
                     (47,52), (37,35), (47,16), (40,39), (40,20), (58,33)],
                    [(10,22), (53,41), (10,41), (53,22)])
        case .crossing:
            return ([(25,25), (26,29), (20,31), (38,29), (41,36), (27,40)],
                    [(20,39), (44,24)])
        }
    }

    private typealias Start = (point: TankArenaVector2, hull: Double, turret: Double)

    // Regular matches enter from four corners, with the first two players diagonally
    // opposite. A selected route puts the driver on that approach instead.
    private func battleStarts(for field: Field, site: Site, lane: Int?, heavyFirst: Bool) -> [Start] {
        func entry(_ x: Int, _ y: Int, _ heading: Double) -> Start {
            (.init(x: Double(x) + 0.5, y: Double(y) + 0.5), heading, heading)
        }
        func approach(_ x: Int, _ y: Int, _ route: Site.Route, offset: Int = 0) -> Start {
            let dx = Double(route.x + offset - x) - 0.5
            let dy = Double(route.y - y) - 0.5
            return entry(x, y, atan2(-dx, dy))
        }
        let east = -Double.pi / 2, west = Double.pi / 2
        var starts: [Start]
        switch field {
        case .river where lane == field.center:
            starts = [entry(18, 31, east), entry(45, 32, west), entry(36, 58, .pi), entry(27, 5, 0)]
        case .canyon where lane == field.center:
            starts = [entry(18, 33, east), entry(45, 33, west), entry(52, 59, .pi), entry(11, 5, 0)]
        case .crossing:
            starts = [entry(19, 25, east), entry(41, 39, west)]
        case .river, .canyon:
            let north = site.routes[0], south = site.routes[2]
            let nw, ne, sw, se: Start
            if field == .river {
                nw = approach(8, 51, north)
                se = approach(55, 12, south)
                // Follow the side roads to the junctions, avoiding the muddy fields.
                let bankHeading = 0.2
                sw = entry(6, 8, bankHeading)
                ne = entry(57, 55, bankHeading - .pi)
            } else {
                nw = approach(10, 53, north)
                ne = approach(53, 53, north)
                // Approach the two ends of Miner's Gate around the wall and mud.
                sw = approach(8, 11, south, offset: -6)
                se = approach(55, 11, south, offset: 6)
            }
            switch lane {
            case 0: starts = [nw, ne, sw, se]
            case 2: starts = [sw, se, nw, ne]
            default: starts = [nw, se, sw, ne]
            }
        }
        if heavyFirst { starts.swapAt(0, 1) }
        return starts
    }

    func battlefield(for field: Field, lane: Int? = nil, heavyFirst: Bool = false,
                     equipped: Bool = true, practice: Bool = false) throws -> TankArenaMapGenerator.GeneratedMap {
        let site = try Site.read(field)
        if let lane, !site.routes.indices.contains(lane) { throw CocoaError(.fileReadCorruptFile) }
        let tiles = try terrain(for: field, site: site)
        var spawns = battleStarts(for: field, site: site, lane: lane, heavyFirst: heavyFirst)
        if practice, let lane {
            // Free Drive keeps the player's bridge view. Only the standalone
            // Blender study poses a stationary target directly across the span.
            func posed(_ index: Int, at route: Site.Route) -> Start {
                let tank = tanks[index]
                return (.init(x: Double(route.x) + tank.x, y: Double(route.y) + tank.y), tank.hull, tank.turret)
            }
            spawns[0] = posed(heavyFirst ? 1 : 0, at: site.routes[lane])
            if !equipped {
                spawns = [spawns[0], posed(heavyFirst ? 0 : 1, at: site.routes[lane])]
                for (index, route) in site.routes.enumerated() where index != lane {
                    spawns.append(posed(spawns.count == 2 ? 0 : 1, at: route))
                }
            }
        }
        func points(_ cells: [(Int, Int)]) throws -> [TankArenaVector2] {
            try cells.map { x, y in
                guard (1..<63).contains(x), (1..<63).contains(y),
                      tiles[y * 64 + x].isPassable else { throw CocoaError(.fileReadCorruptFile) }
                return .init(x: Double(x) + 0.5, y: Double(y) + 0.5)
            }
        }
        let pads = objectives(for: field)
        return try .init(terrain: tiles, width: 64, height: 64, spawnPoints: spawns.map(\.point),
            pickupSpawnPoints: equipped ? points(pads.supplies) : [],
            pillboxSpawnPoints: equipped ? points(pads.guns) : [],
            facing: spawns.map { ($0.hull, $0.turret) })
    }

    func simulation(heavy: Bool, duel: Bool, field: Field = .crossing, lane: Int = 0,
                    scout: Bool = false, equipped: Bool = false,
                    battleLength: TankArenaBattleLength = .short, swapApproaches: Bool = false) throws -> TankArenaSimulation {
        var map = try battlefield(for: field, lane: lane, heavyFirst: heavy, equipped: equipped, practice: !duel)
        if duel && swapApproaches { map.swapApproaches() }
        var config = field.base.config(battleLength: battleLength)
        if !duel || !equipped { config.rules.turretDefenseSeconds = nil }
        if equipped && !duel {
            // Practice has no competitive score or short-round countdown.
            config.rules.killTarget = 100_000
            config.rules.timeLimitSeconds = 86_400
        }
        config.rules.maxPlayers = field.playerCount
        config.pillbox.count = map.pillboxSpawnPoints.count
        config.pickups.spawnPointCount = map.pickupSpawnPoints.count
        let people: Set<Int> = duel ? [1] : Set(1...field.playerCount)
        let classes: [Int: TankClass] = [
            1: scout ? .light : (heavy ? .heavy : .medium),
            2: heavy ? .medium : .heavy, 3: equipped ? .light : .medium, 4: .heavy
        ]
        // A selected skirmish already assigns the two ends of the chosen
        // road to seats one and two. Keep that opening on a side swap too.
        let centerApproachBot = lane == field.center ? 2 : 3
        let sim = try TankArenaSimulation(config: config, humanPlayerCount: people.count,
            arenaWidthTiles: 64, arenaHeightTiles: 64, randomSeed: 0xB41D6E, humanPlayerIndices: people,
            classSelections: classes, battlefield: map, centerApproachBot: centerApproachBot)
        if !duel {
            var state = sim.snapshot()
            for i in state.tanks.indices { state.tanks[i].invulnerabilityTicksRemaining = 0 }
            sim.restoreState(from: state)
        }
        return sim
    }
}
