import Combine
import Foundation

final class TankArenaRuntimeSettings: ObservableObject {
    nonisolated(unsafe) static let shared = TankArenaRuntimeSettings()

    @Published var persistentBrightExploredTiles: Bool = false
    @Published var minimapRespectsFog: Bool = true
    @Published var hiddenFogOpacity: Double = 1.0
    @Published var debugTileOverlayEnabled: Bool = false
    @Published var showNetworkDebugHUD: Bool = false
    @Published var strictMinimapPickupVisibility: Bool = true

    @Published var menuPresented = false
    @Published var mouseAimEnabled = true {
        didSet { UserDefaults.standard.set(mouseAimEnabled, forKey: "mouseAimEnabled") }
    }
    @Published var showMinimap = true
    @Published var effectsVolume: Double = 0.65 {
        didSet { UserDefaults.standard.set(effectsVolume, forKey: "effectsVolume") }
    }
    @Published var reducedEffects = false {
        didSet { UserDefaults.standard.set(reducedEffects, forKey: "reducedEffects") }
    }

    private init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "effectsVolume") != nil { effectsVolume = defaults.double(forKey: "effectsVolume") }
        if defaults.object(forKey: "mouseAimEnabled") != nil { mouseAimEnabled = defaults.bool(forKey: "mouseAimEnabled") }
        reducedEffects = defaults.bool(forKey: "reducedEffects")
    }

    var hiddenFogAlpha: UInt8 {
        UInt8(max(0, min(255, Int(round(hiddenFogOpacity * 255.0)))))
    }

    func exploredFogAlpha(hiddenAlpha: UInt8) -> UInt8 {
        if persistentBrightExploredTiles {
            return 0
        }
        let alpha = Int(round(Double(hiddenAlpha) * 0.68))
        return UInt8(max(0, min(255, alpha)))
    }
}
