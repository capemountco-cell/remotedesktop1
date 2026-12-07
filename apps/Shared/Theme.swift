import SwiftUI

/// Desk design tokens: graphite surfaces, thin light edges, light display type,
/// small monospaced labels and colored dots for status.
public enum DeskTheme {
    public static let background = Color(red: 0.055, green: 0.055, blue: 0.059)       // #0E0E0F
    public static let sidebar = Color(red: 0.071, green: 0.071, blue: 0.075)          // #121213
    public static let panel = Color(red: 0.090, green: 0.090, blue: 0.102)            // #17171A, cards
    public static let panelRaised = Color(red: 0.133, green: 0.133, blue: 0.145)      // #222225, selected rows, keycaps
    public static let trackpad = Color(red: 0.078, green: 0.078, blue: 0.090)         // #141417
    public static let hairline = Color.white.opacity(0.07)
    public static let hairlineStrong = Color.white.opacity(0.10)
    public static let key = Color(red: 0.200, green: 0.200, blue: 0.216)              // #333337
    public static let keyPressed = Color(red: 0.330, green: 0.330, blue: 0.350)
    public static let textPrimary = Color(red: 0.929, green: 0.929, blue: 0.937)      // #EDEDEF
    public static let textSecondary = Color(red: 0.557, green: 0.557, blue: 0.576)    // #8E8E93
    public static let textTertiary = Color(red: 0.486, green: 0.486, blue: 0.510)     // #7C7C82
    public static let accent = Color(red: 0.039, green: 0.518, blue: 1.0)             // #0A84FF
    public static let success = Color(red: 0.373, green: 0.827, blue: 0.553)          // #5FD38D
    public static let warning = Color(red: 1.0, green: 0.624, blue: 0.039)            // #FF9F0A
    public static let danger = Color(red: 1.0, green: 0.271, blue: 0.227)             // #FF453A
    public static let geek = Color(red: 0.655, green: 0.545, blue: 0.980)             // #A78BFA, Emma / Geek Squad
    public static let orange = Color(red: 0.949, green: 0.329, blue: 0.106)           // #F2541B

    /// Status dots, in order: yellow, green, blue, pink, purple.
    public static let dotYellow = Color(red: 0.949, green: 0.757, blue: 0.306)        // #F2C14E
    public static let dotGreen = success
    public static let dotBlue = Color(red: 0.416, green: 0.655, blue: 0.973)          // #6AA7F8
    public static let dotPink = Color(red: 0.933, green: 0.494, blue: 0.706)          // #EE7EB4
    public static let dotPurple = geek
    public static let dots: [Color] = [dotBlue, dotPink, dotYellow, dotGreen, dotPurple]
    /// A steady dot color for a name, so a Mac or iPhone keeps its color.
    public static func dot(for name: String) -> Color {
        let sum = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return dots[sum % dots.count]
    }

    public static let radiusSmall: CGFloat = 10
    public static let radius: CGFloat = 16
    public static let radiusCard: CGFloat = 18
    public static let radiusLarge: CGFloat = 24
    public static let minTouch: CGFloat = 44
}

/// Desk's type: light display titles, medium stat numbers, monospaced labels and details.
public enum DeskType {
    public static let display = Font.system(size: 36, weight: .light)
    public static let stat = Font.system(size: 30, weight: .medium)
    public static let label = Font.system(size: 12, weight: .medium, design: .monospaced)
    public static let meta = Font.system(size: 12.5, weight: .regular, design: .monospaced)
}

public extension View {
    func deskCard(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous).strokeBorder(DeskTheme.hairline))
    }

    /// The selected-row look: a raised fill with a light edge.
    func deskSelected(_ on: Bool, radius: CGFloat = 12) -> some View {
        self.background(on ? DeskTheme.panelRaised : Color.clear, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(on ? DeskTheme.hairlineStrong : Color.clear))
    }
}

/// A small glowing status dot.
public struct DeskDot: View {
    public var color: Color
    public var size: CGFloat
    public init(_ color: Color, size: CGFloat = 9) { self.color = color; self.size = size }
    public var body: some View {
        Circle().fill(color).frame(width: size, height: size)
            .shadow(color: color.opacity(0.45), radius: 4)
            .accessibilityHidden(true)
    }
}

/// A small monospaced section label, such as "Paired".
public struct DeskSectionLabel: View {
    public var text: String
    public init(_ text: String) { self.text = text }
    public var body: some View {
        Text(text).font(DeskType.label).foregroundStyle(DeskTheme.textTertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A light display title with a muted second part: "Your Macs" + "2".
public struct DeskTitle: View {
    public var text: String
    public var muted: String?
    public init(_ text: String, muted: String? = nil) { self.text = text; self.muted = muted }
    public var body: some View {
        (Text(text).foregroundColor(DeskTheme.textPrimary)
         + Text(muted.map { " " + $0 } ?? "").foregroundColor(DeskTheme.textTertiary))
            .font(DeskType.display)
            .tracking(-0.8)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A stat card: grey title, big number, a green highlight and a grey note in mono.
public struct DeskStatCard: View {
    public var title: String
    public var value: String
    public var highlight: String
    public var note: String
    public var monoValue: Bool
    public init(_ title: String, value: String, highlight: String = "", note: String = "", monoValue: Bool = false) {
        self.title = title; self.value = value; self.highlight = highlight; self.note = note; self.monoValue = monoValue
    }
    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 14)).foregroundStyle(DeskTheme.textSecondary)
            Text(value)
                .font(monoValue ? .system(size: 28, weight: .medium, design: .monospaced) : DeskType.stat)
                .tracking(monoValue ? 1 : -0.8)
                .foregroundStyle(DeskTheme.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.6)
            if !highlight.isEmpty || !note.isEmpty {
                (Text(highlight).foregroundColor(DeskTheme.success) + Text(highlight.isEmpty ? note : " " + note).foregroundColor(DeskTheme.textTertiary))
                    .font(DeskType.meta).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .deskCard()
        .accessibilityElement(children: .combine)
    }
}

/// A keycap chip, as in "⌘ K".
public struct DeskKeycap: View {
    public var key: String
    public init(_ key: String) { self.key = key }
    public var body: some View {
        Text(key).font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(DeskTheme.textSecondary)
            .frame(minWidth: 22, minHeight: 22).padding(.horizontal, 3)
            .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
    }
}

/// Desk's one button look: a 52pt capsule with 17pt semibold text.
/// Primary is a light capsule with dark text, secondary a raised grey with a light edge,
/// destructive the same grey with red text.
/// Use it as `.buttonStyle(.desk(.primary))`. Plain SwiftUI so the Mac app can use it too.
public struct DeskButtonStyle: ButtonStyle {
    public enum Role { case primary, secondary, destructive }

    public var role: Role
    public var fullWidth: Bool
    @Environment(\.isEnabled) private var isEnabled

    public init(_ role: Role = .primary, fullWidth: Bool = true) {
        self.role = role
        self.fullWidth = fullWidth
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(foreground)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 52)
            .background(background, in: Capsule())
            .overlay(Capsule().strokeBorder(role == .primary ? Color.clear : DeskTheme.hairlineStrong))
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }

    private var foreground: Color {
        switch role {
        case .primary: return DeskTheme.background
        case .secondary: return DeskTheme.textPrimary
        case .destructive: return DeskTheme.danger
        }
    }

    private var background: Color {
        role == .primary ? DeskTheme.textPrimary : DeskTheme.panelRaised
    }
}

public extension ButtonStyle where Self == DeskButtonStyle {
    /// `.buttonStyle(.desk(.primary))`
    static func desk(_ role: DeskButtonStyle.Role = .primary, fullWidth: Bool = true) -> DeskButtonStyle {
        DeskButtonStyle(role, fullWidth: fullWidth)
    }
}

/// The look of an app icon in Desk's app rows: the app in front on the Mac in full color,
/// the others greyed and dimmed, fading softly when the front app changes.
public enum ActiveAppStyle {
    public static let dimmedOpacity = 0.45
    public static let dimmedScale = 0.94
    public static let fade = Animation.easeInOut(duration: 0.35)
}

public extension View {
    func activeAppIcon(_ isActive: Bool) -> some View {
        self.saturation(isActive ? 1 : 0)
            .opacity(isActive ? 1 : ActiveAppStyle.dimmedOpacity)
            .scaleEffect(isActive ? 1 : ActiveAppStyle.dimmedScale)
            .animation(ActiveAppStyle.fade, value: isActive)
    }
}
