import XCTest
import RealityKit
@testable import Incursion2

final class Incursion2PrototypeTests: XCTestCase {
    @MainActor
    func testGameplayAssetsUseTheBoundedMeshBudget() throws {
        let assets = Battlefield3DAssets()
        let shoe = assets.box([0.26, 0.045, 0.075], assets.steel, bevel: 0.006)
        let part = try XCTUnwrap(shoe.model?.mesh.contents.models.first?.parts.first)
        XCTAssertLessThanOrEqual(try XCTUnwrap(part.triangleIndices).elements.count / 3, 50)
    }

    @MainActor
    func testBeveledPropMeshHasABoundedTriangleBudgetAndOutwardFaces() throws {
        let size = SIMD3<Float>(0.26, 0.045, 0.075)
        let mesh = BattlefieldMeshFactory.box(size: size, bevel: 0.006)
        let part = try XCTUnwrap(mesh.contents.models.first?.parts.first)
        let indices = try XCTUnwrap(part.triangleIndices).elements
        XCTAssertLessThanOrEqual(indices.count / 3, 50)
        let positions = part.positions.elements
        let normals = try XCTUnwrap(part.normals).elements
        for i in stride(from: 0, to: indices.count, by: 3) {
            let a = Int(indices[i]), b = Int(indices[i+1]), c = Int(indices[i+2])
            XCTAssertGreaterThan(simd_dot(simd_cross(positions[b]-positions[a], positions[c]-positions[a]), normals[a]), 0)
        }
        for p in positions {
            XCTAssertLessThanOrEqual(abs(p.x), size.x / 2)
            XCTAssertLessThanOrEqual(abs(p.y), size.y / 2)
            XCTAssertLessThanOrEqual(abs(p.z), size.z / 2)
        }
    }

    @MainActor
    func testSmallFoliageSphereStaysWithinItsGeometryBudget() throws {
        let mesh = BattlefieldMeshFactory.sphere(radius: 1)
        let part = try XCTUnwrap(mesh.contents.models.first?.parts.first)
        XCTAssertLessThanOrEqual(try XCTUnwrap(part.triangleIndices).elements.count / 3, 400)
        for position in part.positions.elements { XCTAssertEqual(simd_length(position), 1, accuracy: 0.0001) }
    }

    func testMouseAimingMatchesTheMatrixSubmittedToTheRenderer() {
        let camera = Battlefield3DCamera()
        let back = simd_normalize(camera.eye - camera.target)
        let up = simd_cross(back, camera.right)
        let cameraTransform = simd_float4x4(columns: (SIMD4(camera.right, 0), SIMD4(up, 0), SIMD4(back, 0), SIMD4(camera.eye, 1)))
        for viewport in [CGSize(width: 3008, height: 1630), CGSize(width: 1280, height: 800)] {
            let projection = camera.projectionMatrix(viewport: viewport)
            let matrix = projection * cameraTransform.inverse
            for screen in [CGPoint(x: 80, y: 120), CGPoint(x: viewport.width - 100, y: viewport.height - 150)] {
                let aim = camera.groundPoint(screen: screen, viewport: viewport, planeHeight: Battlefield3DAiming.firingHeight)
                let clip = matrix * SIMD4<Float>(Float(aim.x), Battlefield3DAiming.firingHeight, -Float(aim.y), 1)
                let projected = CGPoint(x: Double(clip.x / clip.w + 1) * viewport.width / 2,
                                        y: Double(1 - clip.y / clip.w) * viewport.height / 2)
                XCTAssertEqual(projected.x, screen.x, accuracy: 0.003)
                XCTAssertEqual(projected.y, screen.y, accuracy: 0.003)
            }
            XCTAssertEqual((projection * SIMD4<Float>(0, 0, -0.1, 1)).z, 1, accuracy: 0.00001)
            XCTAssertEqual((projection * SIMD4<Float>(0, 0, -180, 1)).z, 0, accuracy: 0.00001)
        }
    }

    @MainActor
    func testPreloadedSceneryStaysHiddenUntilExploredThenBecomesMemory() async throws {
        let simulation = try TankArenaSimulation(config: Incursion2Battlefield.config, arenaWidthTiles: 64,
            arenaHeightTiles: 64, battlefield: Incursion2Battlefield.generate())
        var snapshot = simulation.playerSnapshot(forPlayerIndex: 1)
        let visible = Set(snapshot.visibleTileIndicesByPlayer[1] ?? [])
        let index = try XCTUnwrap(snapshot.terrain.indices.first { snapshot.terrain[$0] == .wall && !visible.contains($0) })
        let world = Battlefield3DWorld(localPlayerIndex: 1)
        try await world.load(snapshot)
        defer { world.stop() }
        let wall = try XCTUnwrap(world.root.findEntity(named: "terrain-\(index)"))
        XCTAssertFalse(wall.isEnabled)
        snapshot.tick += 1; snapshot.visibleTileIndicesByPlayer = [1: [index]]
        world.consume(snapshot)
        XCTAssertTrue(wall.isEnabled)
        snapshot.tick += 1; snapshot.visibleTileIndicesByPlayer = [1: []]
        world.consume(snapshot)
        XCTAssertTrue(wall.isEnabled)
        XCTAssertEqual(try XCTUnwrap(wall.components[OpacityComponent.self]).opacity, 0.3, accuracy: 0.001)
    }

    func testIrregularRenderingDoesNotSlowTheSimulationClock() {
        var clock = Battlefield3DClock()
        _ = clock.advance(at: 100, initialDelta: 0)
        var elapsed = 0.0
        // The renderer reports a nominal 60 Hz interval even if delivery is late.
        for time in [100.016, 100.066, 100.081, 100.2] {
            elapsed += clock.advance(at: time, initialDelta: 1.0 / 60)
        }
        XCTAssertEqual(elapsed, 0.2, accuracy: 0.000001)
        XCTAssertEqual(clock.advance(at: 105, initialDelta: 1.0 / 60), 0.25)
    }

    func testOrthographicAimingTracksResizeZoomAndCameraMovement() {
        var camera = Battlefield3DCamera()
        for target in [SIMD3<Float>(25.5, 0, -31.5), [49, 0, -12]] {
            camera.target = target
            for width: Float in [14, 24, 36] {
                camera.width = width
                for viewport in [CGSize(width: 1280, height: 800), CGSize(width: 1000, height: 1000)] {
                    let center = camera.groundPoint(screen: CGPoint(x: viewport.width / 2, y: viewport.height / 2), viewport: viewport)
                    XCTAssertEqual(center.x, Double(target.x), accuracy: 0.0001)
                    XCTAssertEqual(center.y, Double(-target.z), accuracy: 0.0001)
                    for offset in [TankArenaVector2(x: 4, y: 6), .init(x: -7, y: -3)] {
                        let world = center + offset
                        let screen = camera.screenPoint(world: world, viewport: viewport)
                        let result = camera.groundPoint(screen: screen, viewport: viewport)
                        XCTAssertEqual(result.x, world.x, accuracy: 0.0001)
                        XCTAssertEqual(result.y, world.y, accuracy: 0.0001)
                    }
                    let north = camera.screenPoint(world: center + .init(x: 0, y: 1), viewport: viewport)
                    XCTAssertLessThan(north.y, viewport.height / 2)
                }
            }
        }
    }

    func testEverySpawnIsOutsidePillboxRangeWithSafetyMargin() {
        let map = Incursion2Battlefield.generate()
        XCTAssertEqual(map.terrain.count, 64 * 64)
        XCTAssertEqual(map.pillboxSpawnPoints.count, Incursion2Battlefield.config.pillbox.count)
        for spawn in map.spawnPoints {
            XCTAssertFalse(TankArenaCollision.isBlocked(spawn, radius: 0.46, width: map.width, height: map.height, terrain: map.terrain))
            for pillbox in map.pillboxSpawnPoints {
                XCTAssertGreaterThan((spawn - pillbox).length, Incursion2Battlefield.config.pillbox.rangeTiles + 2)
            }
        }
    }

    func testSpawnAreasRemainSafeFromPillboxesWhilePlayersLearnControls() throws {
        let simulation = try TankArenaSimulation(config: Incursion2Battlefield.config, humanPlayerCount: 4,
            arenaWidthTiles: 64, arenaHeightTiles: 64, humanPlayerIndices: [1, 2, 3, 4], battlefield: Incursion2Battlefield.generate())
        for _ in 0..<360 { simulation.advanceTick() }
        for tank in simulation.snapshot().tanks {
            XCTAssertEqual(tank.health, tank.maxHealth)
            XCTAssertEqual(tank.deaths, 0)
        }
    }

    func testRelocatedObjectivesHaveRoutesWithTankClearance() {
        let map = Incursion2Battlefield.generate()
        let start = Int(map.spawnPoints[0].y) * map.width + Int(map.spawnPoints[0].x)
        var reached: Set<Int> = [start], queue = [start], cursor = 0
        while cursor < queue.count {
            let index = queue[cursor]; cursor += 1
            for (dx, dy) in [(0, 1), (0, -1), (1, 0), (-1, 0)] {
                let x = index % map.width + dx, y = index / map.width + dy
                guard x >= 0, y >= 0, x < map.width, y < map.height else { continue }
                let next = y * map.width + x
                guard !reached.contains(next), !TankArenaCollision.isBlocked(.init(x: Double(x) + 0.5, y: Double(y) + 0.5),
                    radius: 0.46, width: map.width, height: map.height, terrain: map.terrain) else { continue }
                reached.insert(next); queue.append(next)
            }
        }
        for point in map.spawnPoints + map.pickupSpawnPoints + map.pillboxSpawnPoints {
            XCTAssertTrue(reached.contains(Int(point.y) * map.width + Int(point.x)), "Unreachable objective: \(point)")
        }
    }

    @MainActor
    func testShortClickAndAbilityPressesSurviveUntilTheNextTick() throws {
        let session = try Battlefield3DSession(mode: .solo, localPlayerIndex: 1, classSelections: nil, humanPlayerIndices: nil, randomSeed: 1)
        session.firePressed = true; session.abilityPressed = true; session.minePressed = true
        let first = session.consumeInput(aim: .zero)
        XCTAssertTrue(first.firing); XCTAssertTrue(first.abilityActivated); XCTAssertTrue(first.dropMine)
        let next = session.consumeInput(aim: .zero)
        XCTAssertFalse(next.firing); XCTAssertFalse(next.abilityActivated); XCTAssertFalse(next.dropMine)
        session.mouseFiring = true
        XCTAssertTrue(session.consumeInput(aim: .zero).firing)
        XCTAssertTrue(session.consumeInput(aim: .zero).firing)
        session.keys = [13, 49]; session.firePressed = true
        session.clearInput()
        XCTAssertEqual(session.consumeInput(aim: .zero), .idle)
        session.stop()
    }
}
