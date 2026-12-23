import AppKit
import CryptoKit
import XCTest
@testable import Incursion2

final class TankArenaClassPortraitTests: XCTestCase {
    private struct Manifest: Decodable {
        struct Portrait: Decodable { let sha256: String; let model: String }
        let inputs: [String: String]
        let portraits: [String: Portrait]
    }

    func testBundledPortraitsMatchTheCurrentBattlefieldAssets() throws {
        let resources = try XCTUnwrap(Bundle.main.resourceURL)
        let previews = resources.appendingPathComponent("TankArena/Previews")
        let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: previews.appendingPathComponent("manifest.json")))
        XCTAssertEqual(Set(manifest.portraits.keys), Set(TankClass.allCases.map(\.rawValue)))
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let models = ["light": "scout.glb", "medium": "vanguard.glb", "heavy": "juggernaut.glb"]
        for (path, expected) in manifest.inputs {
            let data = try Data(contentsOf: source.appendingPathComponent(path))
            XCTAssertEqual(Self.digest(data), expected, "Stale lobby art. Run BridgeStudy/Art/portraits.py with Blender.")
        }
        for (tankClass, preview) in manifest.portraits {
            XCTAssertEqual(preview.model, models[tankClass])
            XCTAssertNotNil(manifest.inputs["BridgeStudy/Models/" + preview.model])
            let data = try Data(contentsOf: previews.appendingPathComponent(tankClass + ".png"))
            XCTAssertEqual(Self.digest(data), preview.sha256, "Preview image differs from its generation manifest")
        }
    }

    @MainActor
    func testPortraitCacheContainsDistinctUnclippedClassImages() throws {
        var occupiedWidths: [TankClass: Int] = [:]
        for tankClass in TankClass.allCases {
            let image = TankArenaClassPortraits.image(tankClass)
            XCTAssertTrue(image === TankArenaClassPortraits.image(tankClass), "Lobby redraw decoded another image")
            let bitmap = try XCTUnwrap(image.representations.first as? NSBitmapImageRep)
            XCTAssertEqual(bitmap.pixelsWide, 512)
            XCTAssertEqual(bitmap.pixelsHigh, 312)
            XCTAssertTrue(bitmap.hasAlpha)
            var minX = bitmap.pixelsWide, minY = bitmap.pixelsHigh, maxX = -1, maxY = -1
            for y in 0..<bitmap.pixelsHigh {
                for x in 0..<bitmap.pixelsWide where (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.05 {
                    minX = min(minX, x); minY = min(minY, y)
                    maxX = max(maxX, x); maxY = max(maxY, y)
                }
            }
            XCTAssertGreaterThan(minX, 8); XCTAssertGreaterThan(minY, 8)
            XCTAssertLessThan(maxX, bitmap.pixelsWide - 8); XCTAssertLessThan(maxY, bitmap.pixelsHigh - 8)
            XCTAssertGreaterThan(maxY - minY, 180, "Tank would be too small in the 104-point portrait")
            occupiedWidths[tankClass] = maxX - minX
        }
        XCTAssertLessThan(try XCTUnwrap(occupiedWidths[.light]), try XCTUnwrap(occupiedWidths[.medium]))
        XCTAssertLessThan(try XCTUnwrap(occupiedWidths[.medium]), try XCTUnwrap(occupiedWidths[.heavy]))
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
