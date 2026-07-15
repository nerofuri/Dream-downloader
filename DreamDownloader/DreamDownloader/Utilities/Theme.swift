import SwiftUI

extension Color {
    init(hex: UInt, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xff) / 255,
                  green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255,
                  opacity: alpha)
    }
}

/// The app's visual design system: a cool blue→violet brand gradient plus
/// reusable building blocks (cards, gradient progress, icon tiles).
enum Theme {
    static let brandStart = Color(hex: 0x4F7CFA)   // vivid blue
    static let brandEnd   = Color(hex: 0x8B5CF6)   // violet

    static var gradient: LinearGradient {
        LinearGradient(colors: [brandStart, brandEnd],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var gradientH: LinearGradient {
        LinearGradient(colors: [brandStart, brandEnd],
                       startPoint: .leading, endPoint: .trailing)
    }
}

// MARK: - Reusable components

/// A gradient-filled progress bar with a soft track.
struct GradientProgressBar: View {
    var value: Double
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule().fill(Theme.gradientH)
                    .frame(width: max(0, geo.size.width * CGFloat(min(1, max(0, value)))))
            }
        }
        .frame(height: height)
    }
}

/// An iOS-Settings-style rounded, colored icon tile.
struct IconTile: View {
    let system: String
    var color: Color = Theme.brandStart
    var gradient: LinearGradient? = nil

    var body: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(gradient ?? LinearGradient(colors: [color, color], startPoint: .top, endPoint: .bottom))
            .frame(width: 29, height: 29)
            .overlay(
                Image(systemName: system)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
            )
    }
}

/// Card container styling for list rows.
struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(.secondarySystemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.05), lineWidth: 0.5)
            )
            .shadow(color: Color.black.opacity(0.06), radius: 8, x: 0, y: 3)
    }
}

extension View {
    func cardBackground() -> some View { modifier(CardBackground()) }
}
