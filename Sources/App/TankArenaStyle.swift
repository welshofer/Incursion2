import SwiftUI

@MainActor
enum ArenaStyle {
    static let ink = Color(red: 0.045, green: 0.06, blue: 0.055)
    static let gold = Color(red: 1, green: 0.74, blue: 0.29)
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
            .background(prominent ? ArenaStyle.gold : ArenaStyle.ink.opacity(0.88), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(prominent ? .clear : .white.opacity(0.2)))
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
        case .medium: "Balanced armor. Steady firepower."
        case .heavy: "Heavy armor. Devastating shells."
        }
    }
    var abilityName: String {
        switch self { case .light: "SMOKE"; case .medium: "RADAR"; case .heavy: "ARTILLERY" }
    }
}
