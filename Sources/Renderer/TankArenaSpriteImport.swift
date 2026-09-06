import AppKit

/// Converts a light production matte to alpha at import time. Enclosed highlights are preserved.
/// This runs once per sheet, never in the frame loop.
@MainActor
enum TankArenaSpriteImport {
    static func imageWithAlpha(_ image: NSImage) -> CGImage? {
        guard let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let width = source.width, height = source.height
        let count = width * height
        var pixels = [UInt8](repeating: 0, count: count * 4)
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmapInfo) else { return nil }
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        var visited = [Bool](repeating: false, count: count)
        var queue = [Int]()
        queue.reserveCapacity(count / 2)
        func enqueue(_ index: Int) {
            guard !visited[index] else { return }
            visited[index] = true
            let offset = index * 4
            let r = Int(pixels[offset]), g = Int(pixels[offset + 1]), b = Int(pixels[offset + 2])
            if min(r, g, b) >= 216 && max(r, g, b) - min(r, g, b) <= 18 {
                queue.append(index)
            }
        }
        for x in 0..<width { enqueue(x); enqueue((height - 1) * width + x) }
        for y in 0..<height { enqueue(y * width); enqueue(y * width + width - 1) }
        var cursor = 0
        while cursor < queue.count {
            let index = queue[cursor]
            cursor += 1
            let x = index % width, y = index / width
            if x > 0 { enqueue(index - 1) }
            if x + 1 < width { enqueue(index + 1) }
            if y > 0 { enqueue(index - width) }
            if y + 1 < height { enqueue(index + width) }
        }
        for index in queue {
            let offset = index * 4
            pixels[offset] = 0; pixels[offset + 1] = 0; pixels[offset + 2] = 0; pixels[offset + 3] = 0
        }
        // Neutral matte shadows need translucent black, otherwise they make pale halos on stone.
        // Feather only a narrow band connected to the removed matte, leaving interior highlights intact.
        var distance = [UInt8](repeating: 255, count: count)
        for index in queue { distance[index] = 0 }
        cursor = 0
        while cursor < queue.count {
            let index = queue[cursor]; cursor += 1
            guard distance[index] < 10 else { continue }
            let x = index % width, y = index / width
            let adjacent = [x > 0 ? index - 1 : -1, x + 1 < width ? index + 1 : -1,
                            y > 0 ? index - width : -1, y + 1 < height ? index + width : -1]
            for next in adjacent where next >= 0 && distance[next] == 255 {
                let offset = next * 4
                let r = Int(pixels[offset]), g = Int(pixels[offset + 1]), b = Int(pixels[offset + 2])
                guard min(r, g, b) >= 145, max(r, g, b) - min(r, g, b) <= 28 else { continue }
                distance[next] = distance[index] + 1
                pixels[offset + 3] = UInt8(min(180, (255 - min(r, g, b)) * 2))
                pixels[offset] = 0; pixels[offset + 1] = 0; pixels[offset + 2] = 0
                queue.append(next)
            }
        }
        let data = Data(pixels) as CFData
        guard let provider = CGDataProvider(data: data) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo), provider: provider,
            decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
