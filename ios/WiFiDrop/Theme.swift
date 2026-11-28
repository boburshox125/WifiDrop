import SwiftUI

enum Theme {
    static let accent = Color(hex: 0xD97757)
    static let accent2 = Color(hex: 0xC4623F)
    static let ok = Color(hex: 0x5E9E6E)
    static let danger = Color(hex: 0xC94A4A)

    static let gradient = LinearGradient(colors: [Color(hex: 0xE08A6B), accent2],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)

    static func bg(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x1A1917) : Color(hex: 0xF5F3EE)
    }
    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x2A2826) : Color.white
    }
    static func soft(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x23211F) : Color(hex: 0xECE9E1)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

/// Iliq, yumshoq fon — sahifa orqasida.
struct WarmBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack {
            Theme.bg(scheme)
            RadialGradient(colors: [Theme.accent.opacity(scheme == .dark ? 0.18 : 0.14), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 480)
            RadialGradient(colors: [Theme.accent.opacity(scheme == .dark ? 0.12 : 0.10), .clear],
                           center: .bottomLeading, startRadius: 0, endRadius: 420)
        }
        .ignoresSafeArea()
    }
}

struct CardModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content
            .padding(18)
            .background(.ultraThinMaterial)
            .background(Theme.card(scheme).opacity(0.6))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07)))
            .shadow(color: .black.opacity(scheme == .dark ? 0.35 : 0.06), radius: 18, y: 8)
    }
}

extension View {
    func card() -> some View { modifier(CardModifier()) }
}

struct PrimaryButton: ButtonStyle {
    var filled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, design: .rounded).weight(.semibold))
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .foregroundStyle(filled ? Color.white : Color.primary)
            .background {
                if filled {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.gradient)
                        .shadow(color: Theme.accent.opacity(0.35), radius: 12, y: 6)
                } else {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.06))
                }
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25), value: configuration.isPressed)
    }
}

struct LogoBadge: View {
    var size: CGFloat = 44
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(Theme.gradient)
            .frame(width: size, height: size)
            .overlay(Image(systemName: "wifi").font(.system(size: size * 0.45, weight: .bold)).foregroundStyle(.white))
            .shadow(color: Theme.accent.opacity(0.4), radius: 10, y: 5)
    }
}

func formatSize(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}
