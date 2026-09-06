import SpriteKit

func terrainColor(tileID: UInt16) -> SKColor {
    guard let tile = TerrainTile(rawValue: tileID) else {
        return SKColor(calibratedRed: 0.26, green: 0.26, blue: 0.26, alpha: 1.0)
    }

    switch tile {
    case .grass:
        return SKColor(calibratedRed: 0.16, green: 0.47, blue: 0.20, alpha: 1.0)
    case .water:
        return SKColor(calibratedRed: 0.10, green: 0.27, blue: 0.60, alpha: 1.0)
    case .forest:
        return SKColor(calibratedRed: 0.06, green: 0.32, blue: 0.12, alpha: 1.0)
    case .mountain:
        return SKColor(calibratedRed: 0.45, green: 0.42, blue: 0.40, alpha: 1.0)
    }
}

func playerColor(index: Int) -> SKColor {
    switch index {
    case 1:
        return SKColor.systemBlue
    case 2:
        return SKColor.systemRed
    case 3:
        return SKColor.systemGreen
    case 4:
        return SKColor.systemOrange
    default:
        return SKColor.systemGray
    }
}

func factionColor(for faction: GameFaction) -> SKColor {
    switch faction {
    case .human:
        return SKColor(calibratedRed: 0.18, green: 0.69, blue: 0.89, alpha: 1.0)
    case .alien:
        return SKColor(calibratedRed: 0.77, green: 0.22, blue: 0.35, alpha: 1.0)
    }
}

func resourceColor(for resourceType: GameResourceType) -> SKColor {
    switch resourceType {
    case .ore:
        return SKColor(calibratedRed: 0.86, green: 0.76, blue: 0.34, alpha: 1.0)
    case .biomass:
        return SKColor(calibratedRed: 0.35, green: 0.71, blue: 0.33, alpha: 1.0)
    }
}

func buildingColor(for buildingType: GameBuildingType, faction: GameFaction) -> SKColor {
    switch buildingType {
    case .commandHub:
        switch faction {
        case .human:
            return SKColor(calibratedRed: 0.20, green: 0.39, blue: 0.70, alpha: 1.0)
        case .alien:
            return SKColor(calibratedRed: 0.62, green: 0.20, blue: 0.40, alpha: 1.0)
        }
    case .barracks:
        return SKColor(calibratedRed: 0.28, green: 0.53, blue: 0.82, alpha: 1.0)
    case .xenoHatch:
        return SKColor(calibratedRed: 0.74, green: 0.29, blue: 0.50, alpha: 1.0)
    }
}
