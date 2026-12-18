import SwiftUI

enum VIPTheme {
    static let ink = Color(red: 0.035, green: 0.071, blue: 0.102)
    static let panel = Color(red: 0.059, green: 0.113, blue: 0.151)
    static let muted = Color(red: 0.62, green: 0.72, blue: 0.76)
    static let paper = Color(red: 0.93, green: 0.95, blue: 0.94)
    static let gold = Color(red: 0.95, green: 0.73, blue: 0.44)
    static let mint = Color(red: 0.48, green: 0.85, blue: 0.79)
    static let red = Color(red: 0.99, green: 0.39, blue: 0.33)

    static func mono(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

struct VIPMark: View {
    var size: CGFloat = 35
    var body: some View {
        Image(systemName: "shield.lefthalf.filled")
            .font(.system(size: size * 0.58, weight: .medium))
            .foregroundColor(VIPTheme.gold)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.19).fill(VIPTheme.panel))
            .overlay(RoundedRectangle(cornerRadius: size * 0.19).strokeBorder(VIPTheme.gold.opacity(0.48), lineWidth: 1))
            .accessibilityHidden(true)
    }
}

struct GameButton: View {
    let title: String
    let icon: String
    var primary = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
                    .font(VIPTheme.mono(12, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 10, weight: .bold))
                    .opacity(0.72)
            }
            .padding(.horizontal, 15)
            .frame(minHeight: 40)
            .foregroundColor(primary ? VIPTheme.ink : VIPTheme.paper)
            .background(primary ? VIPTheme.gold : VIPTheme.panel.opacity(0.92))
            .overlay(Rectangle().strokeBorder(primary ? Color.clear : VIPTheme.muted.opacity(0.28), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

struct MenuBackdrop: View {
    var prominent = false

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                VIPTheme.ink
                Image("KeyArt")
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                    .opacity(prominent ? 1 : 0.42)
                LinearGradient(stops: [
                    .init(color: VIPTheme.ink.opacity(0.98), location: 0),
                    .init(color: VIPTheme.ink.opacity(prominent ? 0.71 : 0.92), location: 0.41),
                    .init(color: VIPTheme.ink.opacity(prominent ? 0.04 : 0.52), location: 1)
                ], startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [.clear, VIPTheme.ink.opacity(0.75)], startPoint: .center, endPoint: .bottom)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
