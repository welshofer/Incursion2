import SwiftUI

@MainActor
enum ArenaStyle {
    static let fieldArt = Bundle.main.url(forResource: "crossing", withExtension: "png").flatMap(NSImage.init(contentsOf:))
    static let ink = Color(red: 0.044, green: 0.085, blue: 0.11)
    static let gold = Color(red: 0.957, green: 0.765, blue: 0.45)
    static let cream = Color(red: 0.95, green: 0.94, blue: 0.85)
    static func heading(_ size: CGFloat) -> Font { .custom("AvenirNext-Heavy", size: size) }
    static func label(_ size: CGFloat = 11) -> Font { .custom("AvenirNext-DemiBold", size: size) }
    static func player(_ index: Int) -> Color { Color(nsColor: TankArenaArt.color(index)) }
}

struct ArenaButtonStyle: ButtonStyle {
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ArenaStyle.label(13))
            .tracking(1)
            .padding(.horizontal, 22)
            .frame(height: 46)
            .foregroundStyle(prominent ? ArenaStyle.ink : ArenaStyle.cream)
            .background(prominent ? ArenaStyle.gold : ArenaStyle.ink.opacity(0.88), in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(prominent ? .clear : .white.opacity(0.2)))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

extension TankClass {
    var arcadeName: String {
        switch self { case .light: "SCOUT"; case .medium: "VANGUARD"; case .heavy: "JUGGERNAUT" }
    }
    var arcadeDescription: String {
        switch self {
        case .light: "Fast tracks. Quick fire."
        case .medium: "Balanced armor. Steady fire."
        case .heavy: "Heavy armor. Hard hits."
        }
    }
    var abilityName: String {
        switch self { case .light: "SMOKE"; case .medium: "RADAR"; case .heavy: "ARTILLERY" }
    }
}

/// The exact river scene drawn by Godot, shared across the window handoff and lobby.
struct CrossingBackdrop: View {
    var body: some View {
        GeometryReader { geo in
            if let art = ArenaStyle.fieldArt {
                Image(nsImage: art).resizable().scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            }
        }.background(ArenaStyle.ink).accessibilityHidden(true)
    }
}
