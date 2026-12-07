import SwiftUI

/// iPhone pieces of the Desk look that build on the shared tokens in Theme.swift:
/// 44 pt icon buttons on card fill, the grid app mark, a compact light button and a sheet header.

/// The look of a 44 x 44 icon button: card fill, a hairline, a light symbol.
struct DeskIconLabel: View {
    let systemImage: String
    var tint: Color = DeskTheme.textPrimary

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: DeskTheme.minTouch, height: DeskTheme.minTouch)
            .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
            .contentShape(Rectangle())
    }
}

/// A 44 x 44 icon button with a spoken label.
struct DeskIconButton: View {
    let systemImage: String
    let label: String
    var tint: Color = DeskTheme.textPrimary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            DeskIconLabel(systemImage: systemImage, tint: tint)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Desk's mark: four rounded squares, one lit.
struct DeskAppMark: View {
    var size: CGFloat = 26

    var body: some View {
        let gap: CGFloat = 3
        let cell = (size - gap) / 2
        VStack(spacing: gap) {
            HStack(spacing: gap) {
                square(DeskTheme.textPrimary, cell)
                square(DeskTheme.textTertiary, cell)
            }
            HStack(spacing: gap) {
                square(DeskTheme.textTertiary, cell)
                square(DeskTheme.textTertiary.opacity(0.5), cell)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func square(_ color: Color, _ side: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: side * 0.3, style: .continuous)
            .fill(color)
            .frame(width: side, height: side)
    }
}

/// A 44 pt light capsule with dark text, for buttons that sit in a row with icon buttons.
struct DeskCompactPrimaryStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(DeskTheme.background)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: DeskTheme.minTouch)
            .background(DeskTheme.textPrimary, in: Capsule())
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A sheet's top bar: an icon button on the left, a centered title, and an optional trailing view.
struct DeskSheetHeader<Trailing: View>: View {
    let title: String
    var leadingImage: String = "xmark"
    var leadingLabel: String = "Close"
    let onLeading: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        ZStack {
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(DeskTheme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            HStack {
                DeskIconButton(systemImage: leadingImage, label: leadingLabel, action: onLeading)
                Spacer()
                trailing()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

extension DeskSheetHeader where Trailing == EmptyView {
    init(title: String, leadingImage: String = "xmark", leadingLabel: String = "Close", onLeading: @escaping () -> Void) {
        self.title = title
        self.leadingImage = leadingImage
        self.leadingLabel = leadingLabel
        self.onLeading = onLeading
        self.trailing = { EmptyView() }
    }
}

extension View {
    /// A Form or List section header in Desk's small mono label style.
    func deskFormHeaderStyle() -> some View {
        self.font(DeskType.label)
            .foregroundStyle(DeskTheme.textTertiary)
            .textCase(nil)
    }

    /// Graphite background for a Form or List, with rows on card fill.
    func deskFormBackground() -> some View {
        self.scrollContentBackground(.hidden)
            .background(DeskTheme.background.ignoresSafeArea())
    }
}
