import AppKit

/// Pre-rendered Godot class models, decoded once for every lobby redraw.
@MainActor
enum TankArenaClassPortraits {
    private static let images: [TankClass: NSImage] = {
        var result: [TankClass: NSImage] = [:]
        for tankClass in TankClass.allCases {
            guard let url = Bundle.main.url(forResource: tankClass.rawValue, withExtension: "png",
                                            subdirectory: "TankArena/Previews"),
                  let data = try? Data(contentsOf: url),
                  let bitmap = NSBitmapImageRep(data: data) else {
                assertionFailure("Missing battlefield class portrait: \(tankClass.rawValue)")
                continue
            }
            let image = NSImage(size: bitmap.size)
            image.addRepresentation(bitmap)
            result[tankClass] = image
        }
        return result
    }()

    static func image(_ tankClass: TankClass) -> NSImage {
        images[tankClass] ?? NSImage(size: NSSize(width: 512, height: 312))
    }
}
