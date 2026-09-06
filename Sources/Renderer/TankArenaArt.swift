import AppKit
import SpriteKit

/// Sprite sheets use normalized cells, with mount points at each cell's center.
@MainActor
enum TankArenaArt {
    private static var textures: [String: SKTexture] = [:]
    private static var images: [String: NSImage] = [:]

    static func atlas(_ name: String, column: Int, row: Int, columns: Int, rows: Int) -> SKTexture {
        let key = "\(name)-\(column)-\(row)"
        if let cached = textures[key] { return cached }
        let sheet: SKTexture
        if let cached = textures[name] {
            sheet = cached
        } else if let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "TankArena/Revival"),
                  let image = NSImage(contentsOf: url) {
            if name != "terrain", name != "ground", name != "masonry", let cutout = TankArenaSpriteImport.imageWithAlpha(image) {
                sheet = SKTexture(cgImage: cutout)
            } else {
                sheet = SKTexture(image: image)
            }
            sheet.filteringMode = .linear
            textures[name] = sheet
        } else {
            assertionFailure("Missing Revival atlas: \(name)")
            return SKTexture()
        }
        // Half-pixel inset prevents neighboring atlas cells bleeding at smaller scales.
        let insetX = 0.5 / max(1, sheet.size().width)
        let insetY = 0.5 / max(1, sheet.size().height)
        let rowTop = name == "tanks" ? (row == 0 ? 0.0 : 540.0 / 1024.0) : Double(row) / Double(rows)
        let rowBottom = name == "tanks" ? (row == 0 ? 540.0 / 1024.0 : 1.0) : Double(row + 1) / Double(rows)
        let rect = CGRect(x: Double(column) / Double(columns) + insetX,
                          y: 1 - rowBottom + insetY,
                          width: 1 / Double(columns) - insetX * 2,
                          height: rowBottom - rowTop - insetY * 2)
        let texture = SKTexture(rect: rect, in: sheet)
        texture.filteringMode = .linear
        textures[key] = texture
        return texture
    }

    static func hull(_ tankClass: TankClass) -> SKTexture {
        atlas("tanks", column: classColumn(tankClass), row: 0, columns: 3, rows: 2)
    }
    static func turret(_ tankClass: TankClass) -> SKTexture {
        atlas("tanks", column: classColumn(tankClass), row: 1, columns: 3, rows: 2)
    }
    static func terrain(_ type: TankArenaTileType) -> SKTexture {
        let index: Int
        switch type {
        case .groundA, .wall, .rock, .barricade: index = 0
        case .groundB: index = 1
        case .groundC, .forest: index = 3
        case .mud: index = 4
        case .road: index = 5
        case .water: index = 6
        case .bridge: index = 7
        }
        return atlas("terrain", column: index % 4, row: index / 4, columns: 4, rows: 2)
    }
    static func treadShoe(_ tankClass: TankClass) -> SKTexture {
        let key = "tread-shoe-\(tankClass.rawValue)"
        if let texture = textures[key] { return texture }
        _ = hull(tankClass)
        let col = classColumn(tankClass)
        let x = [177.0, 618.0, 1072.0][col]
        let y = [163.0, 119.0, 96.0][col]
        let width = [35.0, 46.0, 48.0][col]
        let height = [14.0, 18.0, 19.0][col]
        let rect = CGRect(x: x / 1536, y: 1 - (y + height) / 1024, width: width / 1536, height: height / 1024)
        let texture = SKTexture(rect: rect, in: textures["tanks"]!)
        texture.filteringMode = .linear
        textures[key] = texture
        return texture
    }
    static func wallSegment(_ index: Int) -> SKTexture {
        let key = "wall-segment-\(index % 12)"
        if let texture = textures[key] { return texture }
        let source = atlas("masonry", column: 0, row: 0, columns: 1, rows: 1)
        let texture = SKTexture(rect: CGRect(x: (28 + Double(index % 12) * 176) / 2172,
                                             y: 1 - 460.0 / 724, width: 176.0 / 2172, height: 210.0 / 724), in: source)
        texture.filteringMode = .linear
        textures[key] = texture
        return texture
    }
    static func groundTile(x: Int, y: Int) -> SKTexture {
        atlas("ground", column: x % 6, row: 5 - y % 6, columns: 6, rows: 6)
    }
    static func surface(_ type: TankArenaTileType, x: Int, y: Int) -> SKTexture {
        switch type {
        case .groundA, .groundB, .wall, .road, .rock, .barricade: return groundTile(x: x, y: y)
        case .groundC, .forest, .mud, .water, .bridge:
            let span = type == .bridge ? 1 : 3
            let key = "surface-\(type.rawValue)-\(x % span)-\(y % span)"
            if let texture = textures[key] { return texture }
            let region = terrain(type).textureRect()
            // SpriteKit subtexture coordinates refer to the original atlas, not the parent cell.
            let rect = CGRect(x: region.minX + Double(x % span) / Double(span) * region.width,
                              y: region.minY + Double(y % span) / Double(span) * region.height,
                              width: region.width / Double(span), height: region.height / Double(span))
            let texture = SKTexture(rect: rect, in: textures["terrain"]!)
            texture.filteringMode = .linear
            textures[key] = texture
            return texture
        }
    }
    static func prop(_ index: Int) -> SKTexture {
        atlas("props", column: index % 4, row: index / 4, columns: 4, rows: 2)
    }
    static func item(_ index: Int) -> SKTexture {
        atlas("items", column: index % 4, row: index / 4, columns: 4, rows: 3)
    }
    static func pickupIndex(_ type: TankPickupType) -> Int {
        switch type {
        case .health: 0
        case .shield: 1
        case .speed: 2
        case .ammo: 3
        case .attackBoost: 4
        case .nuke: 5
        }
    }
    static func tankImage(_ tankClass: TankClass) -> NSImage {
        let key = "portrait-\(tankClass.rawValue)"
        if let image = images[key] { return image }
        // Compose the same two registered sprites the battlefield uses.
        let image = NSImage(size: NSSize(width: 512, height: 512))
        image.lockFocus()
        for (texture, anchor) in [(hull(tankClass), hullAnchor(tankClass)), (turret(tankClass), turretAnchor(tankClass))] {
            let width: CGFloat = 450
            let height = width * texture.size().height / texture.size().width
            let rect = NSRect(x: 256 - anchor.x * width, y: 225 - anchor.y * height, width: width, height: height)
            NSImage(cgImage: texture.cgImage(), size: texture.size()).draw(in: rect)
        }
        image.unlockFocus()
        images[key] = image
        return image
    }
    static func itemImage(_ index: Int) -> NSImage {
        let key = "item-image-\(index)"
        if let image = images[key] { return image }
        let image = NSImage(cgImage: item(index).cgImage(), size: NSSize(width: 128, height: 128))
        images[key] = image
        return image
    }
    static func hullAnchor(_ tankClass: TankClass) -> CGPoint {
        let column = classColumn(tankClass)
        return CGPoint(x: [277.0, 241.0, 211.0][column] / 512, y: 1 - [318.0, 311.0, 304.0][column] / 540)
    }
    static func turretAnchor(_ tankClass: TankClass) -> CGPoint {
        let column = classColumn(tankClass)
        return CGPoint(x: [277.0, 241.0, 211.0][column] / 512, y: 1 - ([850.0, 847.0, 839.0][column] - 540) / 484)
    }
    static func classColumn(_ tankClass: TankClass) -> Int {
        switch tankClass { case .light: 0; case .medium: 1; case .heavy: 2 }
    }
    static func color(_ index: Int) -> NSColor {
        switch index {
        case 1: NSColor(calibratedRed: 0.20, green: 0.64, blue: 1, alpha: 1)
        case 2: NSColor(calibratedRed: 1, green: 0.28, blue: 0.22, alpha: 1)
        case 3: NSColor(calibratedRed: 0.57, green: 0.85, blue: 0.25, alpha: 1)
        default: NSColor(calibratedRed: 1, green: 0.72, blue: 0.17, alpha: 1)
        }
    }
}
