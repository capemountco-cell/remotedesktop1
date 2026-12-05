import SwiftUI

/// Desk design tokens, taken from the reference designs: near-black glass panels, a dark trackpad well,
/// pill toolbars, one bright blue action color.
public enum DeskTheme {
    public static let background = Color(red: 0.039, green: 0.039, blue: 0.047)       // #0A0A0C
    public static let panel = Color(red: 0.110, green: 0.110, blue: 0.122)            // #1C1C1F
    public static let panelRaised = Color(red: 0.165, green: 0.165, blue: 0.180)      // #2A2A2E
    public static let trackpad = Color(red: 0.078, green: 0.078, blue: 0.090)         // #141417
    public static let hairline = Color.white.opacity(0.08)
    public static let key = Color(red: 0.200, green: 0.200, blue: 0.216)              // #333337
    public static let keyPressed = Color(red: 0.330, green: 0.330, blue: 0.350)
    public static let textPrimary = Color.white
    public static let textSecondary = Color.white.opacity(0.62)
    public static let textTertiary = Color.white.opacity(0.38)
    public static let accent = Color(red: 0.039, green: 0.518, blue: 1.0)             // #0A84FF
    public static let success = Color(red: 0.188, green: 0.820, blue: 0.345)          // #30D158
    public static let warning = Color(red: 1.0, green: 0.624, blue: 0.039)            // #FF9F0A
    public static let danger = Color(red: 1.0, green: 0.271, blue: 0.227)             // #FF453A
    public static let geek = Color(red: 0.486, green: 0.361, blue: 1.0)               // #7C5CFF, Geek Squad
    public static let orange = Color(red: 0.949, green: 0.329, blue: 0.106)           // #F2541B

    public static let radiusSmall: CGFloat = 10
    public static let radius: CGFloat = 16
    public static let radiusLarge: CGFloat = 24
    public static let minTouch: CGFloat = 44
}

public extension View {
    func deskCard(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous).stroke(DeskTheme.hairline))
    }
}

/// Desk's one button look: a 52pt capsule with 17pt semibold text.
/// Primary is the blue action, secondary a raised grey, destructive a raised grey with red text.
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
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }

    private var foreground: Color {
        role == .destructive ? DeskTheme.danger : DeskTheme.textPrimary
    }

    private var background: Color {
        role == .primary ? DeskTheme.accent : DeskTheme.panelRaised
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
