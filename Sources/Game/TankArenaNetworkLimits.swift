import Foundation

/// Value-only protocol boundaries, independently testable without a live Game Center match.
enum TankArenaNetworkLimits {
    static func dimensions(_ size: TankArenaVector2) -> (Int, Int)? {
        guard size.x.isFinite, size.y.isFinite,
              (1...512).contains(size.x), (1...512).contains(size.y),
              let width = Int(exactly: size.x), let height = Int(exactly: size.y),
              width * height <= 250_000 else { return nil }
        return (width, height)
    }

    static func worldTarget(_ target: TankArenaVector2?) -> TankArenaVector2? {
        guard let target, target.x.isFinite, target.y.isFinite,
              (0..<512).contains(target.x), (0..<512).contains(target.y) else { return nil }
        return target
    }

    static func mineInventory(_ count: Int, carryCap: Int) -> Int {
        carryCap > 0 ? min(carryCap, max(0, count)) : max(0, count)
    }
}
