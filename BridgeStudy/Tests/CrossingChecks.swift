import Foundation

/// Runs in the study host, never in the production scheme. No GPU or network needed.
enum CrossingChecks {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private static func check(_ value: @autoclosure () -> Bool, _ message: String) throws {
        if !value() { throw Failure(message: message) }
    }

    static func run() throws {
        let layout = try Crossing.read()
        try checkFields(layout)
        for heavy in [false, true] {
            let sim = try layout.simulation(heavy: heavy, duel: false)
            let state = sim.playerSnapshot(forPlayerIndex: 1)
            try check(state.tanks.count == 2, "Missing visible opponent")
            try check(state.terrain.filter { $0 == .bridge }.count == 16, "Invalid bridge footprint")
            try check(state.terrain.filter { $0 == .barricade }.count == 46, "Cover mismatch")
            try check(state.pickups.isEmpty && state.pillboxes.isEmpty, "Unrendered entities in range")
            try check(state.tanks[0].tankClass == (heavy ? .heavy : .medium), "Wrong vehicle")
            let aim = (state.tanks[1].position - state.tanks[0].position).normalized()
            var input = TankArenaInputState.idle
            input.aim = aim
            func tick() {
                sim.setInput(for: 1, input: input)
                sim.advanceTick()
            }
            for _ in 0..<60 { tick() }
            input.firing = true
            tick()
            let duration = heavy ? 300 : 225
            let first = sim.playerSnapshot(forPlayerIndex: 1)
            try check(first.tanks[0].reloadTicksRemaining == duration, "Initial reload duration mismatch")
            input.firing = false
            for _ in 1..<duration { tick() }
            let last = sim.playerSnapshot(forPlayerIndex: 1)
            try check(last.tanks[0].reloadTicksRemaining == 1, "Cannon readied early")
            try check(last.tanks[1].health < state.tanks[1].health, "On-axis shot missed")
            tick()
            let ready = sim.playerSnapshot(forPlayerIndex: 1)
            try check(ready.tanks[0].reloadTicksRemaining == 0, "Cannon readied late")
            try check(ready.reloadProgressByPlayerIndex[1] == 1, "Readiness gauge inconsistent")
            print("PASS · \(state.tanks[0].tankClass) hit and reloaded in \(duration) ticks")
        }
        let sim = try layout.simulation(heavy: false, duel: false)
        var state = sim.snapshot()
        state.tanks[0].bodyAngle = -.pi / 2
        state.tanks[1].position = .init(x: 44.5, y: 32.5)
        sim.restoreState(from: state)
        try check(sim.playerSnapshot(forPlayerIndex: 1).tanks.count == 1, "Remote tank visible past sight range")
        var input = TankArenaInputState.idle
        input.throttle = 1
        for _ in 0..<260 {
            sim.setInput(for: 1, input: input)
            sim.advanceTick()
        }
        try check(sim.snapshot().tanks[0].position.x > 34.5, "Bridge obstructed")
        let river = try layout.simulation(heavy: false, duel: false)
        state = river.snapshot()
        state.tanks[0].position = .init(x: 27.5, y: 35.5)
        state.tanks[0].bodyAngle = -.pi / 2
        river.restoreState(from: state)
        for _ in 0..<260 {
            river.setInput(for: 1, input: input)
            river.advanceTick()
        }
        let edge = river.snapshot().tanks[0].position.x
        try check(edge > 29 && edge < 30, "The canal did not stop the hull")
        let cover = try layout.simulation(heavy: true, duel: false)
        state = cover.snapshot()
        state.tanks[0].position = .init(x: 35.5, y: 32.0)
        state.tanks[0].turretAngle = 0
        cover.restoreState(from: state)
        input = .idle
        input.firing = true
        for tick in 0..<320 {
            cover.setInput(for: 1, input: input)
            cover.advanceTick()
            if tick == 280 {
                try check(!cover.snapshot().terrain[34*64+35].isPassable, "Bales broke on first hit")
            }
        }
        try check(cover.snapshot().terrain[34*64+35].isPassable, "Bales did not break under fire")
        let duel = try layout.simulation(heavy: false, duel: true)
        let start = duel.snapshot().tanks[1]
        for _ in 0..<160 { duel.advanceTick() }
        let end = duel.snapshot().tanks[1]
        try check(end.playerKind == .bot && (end.position != start.position || end.reloadTicksRemaining > 0),
                  "Duel bot is inactive")
        print("PASS · Fog, bridge traversal, water contact, breakable cover and duel bot")
    }
}

extension CrossingChecks {
    private static func checkFields(_ layout: Crossing) throws {
        for code in ["", "river/3/vanguard/duel", "canyon/-1/juggernaut/range", "crossing/1/vanguard/duel", "river/1/bogus/duel"] {
            try check(Crossing.Deployment(code) == nil, "Malformed deployment accepted")
        }
        for field in [Crossing.Field.river, .canyon] {
            let site = try Crossing.Site.read(field)
            let tiles = try layout.terrain(for: field, site: site)
            let name = field.rawValue
            let center = site.routes[1]
            try check(tiles.count == 4096, "Wrong field size")
            try check(tiles.filter { $0 == .bridge }.count == (field == .river ? 48 : 0), "Wrong bridge count")
            if field == .river {
                for y in 1..<63 {
                    let row = tiles[y*64..<(y+1)*64]
                    try check(row.filter { $0 == .water || $0 == .bridge }.count == 4, "Broken river at row \(y)")
                }
            }
            if let dir = ProcessInfo.processInfo.environment["CROSSING_FIXTURES"] {
                try JSONEncoder().encode(tiles).write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".json"))
            }
            // Drive graph includes only open tiles and never crosses a corner diagonally.
            var queue = [center.y * 64 + center.x]
            var visited = Set(queue)
            var cursor = 0
            while cursor < queue.count {
                let i = queue[cursor]
                cursor += 1
                for j in [i-1,i+1,i-64,i+64] where tiles.indices.contains(j) && tiles[j].isPassable {
                    if visited.insert(j).inserted { queue.append(j) }
                }
            }
            try check(visited.count == tiles.filter(\.isPassable).count, "Unreachable driveable terrain in \(name)")
            for obj in site.landmarks {
                let root = obj.x + obj.y * 64
                try check([0,1,64,65].allSatisfy { tiles[root+$0] == .rock }, "Incomplete landmark collision")
            }
            // Closing any two passages still leaves a route to the other side.
            // Closing all three must cut the field in half.
            for open in -1..<3 {
                var denied = Set<Int>()
                for (lane,route) in site.routes.enumerated() where lane != open {
                    for row in route.y-2..<route.y+2 {
                        for x in route.x-2..<route.x+2 { denied.insert(row*64+x) }
                    }
                }
                let origin = (center.y*64+center.x-5)
                var cells = [origin]
                var reached = Set(cells)
                var head = 0
                while head < cells.count {
                    let p = cells[head]
                    head += 1
                    for q in [p-1,p+1,p-64,p+64] where tiles.indices.contains(q) && tiles[q].isPassable && !denied.contains(q) {
                        if reached.insert(q).inserted { cells.append(q) }
                    }
                }
                try check(reached.contains(origin+10) == (open>=0), "Unexpected route across \(name), opening \(open)")
            }
            for lane in site.routes.indices {
                let route = site.routes[lane]
                for heavy in [false,true] {
                    let sim = try layout.simulation(heavy: heavy, duel: false, field: field, lane: lane)
                    let view = sim.playerSnapshot(forPlayerIndex: 1)
                    if !heavy, let dir = ProcessInfo.processInfo.environment["CROSSING_FIXTURES"] {
                        var mask = Data(repeating: 255, count: 4096)
                        for i in view.visibleTileIndicesByPlayer[1] ?? [] { mask[i] = 0 }
                        try mask.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name)-\(lane).bin"))
                    }
                    try check(view.tanks.map(\.playerIndex).sorted() == [1,2], "Leaked or missing target in \(name)")
                    var state = sim.snapshot()
                    for tank in state.tanks {
                        try check(!TankArenaCollision.isBlocked(tank.position,radius: 1.14,width: 64,height: 64,terrain: tiles),
                                  "Tight starting turn for player \(tank.playerIndex) in \(name) · lane \(lane)")
                    }
                    try check(state.pickups.isEmpty && state.pillboxes.isEmpty, "Unexpected field entities")
                    try check(state.tanks.count == 4 && state.tanks.allSatisfy { $0.playerKind == .human }, "Incorrect range slots")
                    try check(state.tanks[0].tankClass == (heavy ? .heavy : .medium), "Wrong class at deployment")
                    state.tanks[0].bodyAngle = heavy ? .pi / 2 : -.pi / 2
                    var input = TankArenaInputState.idle
                    input.throttle = 1
                    sim.restoreState(from: state)
                    for _ in 0..<265 {
                        sim.setInput(for: 1, input: input)
                        sim.advanceTick()
                    }
                    let x = sim.snapshot().tanks[0].position.x
                    try check((x-Double(route.x))*(heavy ? -1 : 1) > 2.05, "Blocked route \(lane) in \(name) at \(x)")
                }
                let skirmish = try layout.simulation(heavy: false, duel: true, field: field, lane: lane)
                let start = skirmish.snapshot()
                try check(start.tanks.filter { $0.playerKind == .bot }.count == 3, "Missing skirmish bots")
                for _ in 0..<180 { skirmish.advanceTick() }
                let end = skirmish.snapshot()
                for i in 1..<4 {
                    try check(start.tanks[i].position != end.tanks[i].position || end.tanks[i].reloadTicksRemaining > 0,
                              "Inactive opponent \(i) in \(name)")
                }
            }
            print("PASS · \(name) · \(queue.count) connected tiles, 3 routes, both hulls, private sight and 3 active bots")
        }
    }
}
