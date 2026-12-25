import SwiftUI
import UIKit

extension WeatherAlert {
    typealias Severity = WeatherAlertSeverity
}

enum WeatherTheme {
    private static func adaptive(
        light: UIColor,
        dark: UIColor,
        lightHighContrast: UIColor? = nil,
        darkHighContrast: UIColor? = nil
    ) -> Color {
        Color(uiColor: UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let isHighContrast = traits.accessibilityContrast == .high
            if isDark {
                return isHighContrast ? (darkHighContrast ?? dark) : dark
            }
            return isHighContrast ? (lightHighContrast ?? light) : light
        })
    }

    static let accent = adaptive(
        light: UIColor(red: 0.08, green: 0.40, blue: 0.84, alpha: 1),
        dark: UIColor(red: 0.42, green: 0.72, blue: 1.00, alpha: 1),
        lightHighContrast: UIColor(red: 0.05, green: 0.30, blue: 0.70, alpha: 1),
        darkHighContrast: UIColor(red: 0.56, green: 0.81, blue: 1.00, alpha: 1)
    )

    /// WCAG AA (>= 5.4:1) fill color behind white foreground text/icons on prominent
    /// buttons in both Light (#0A66C2, 5.69:1) and Dark (#1769C6, 5.42:1) modes.
    static let prominentButtonFill = adaptive(
        light: UIColor(red: 10.0 / 255.0, green: 102.0 / 255.0, blue: 194.0 / 255.0, alpha: 1),
        dark: UIColor(red: 23.0 / 255.0, green: 105.0 / 255.0, blue: 198.0 / 255.0, alpha: 1),
        lightHighContrast: UIColor(red: 8.0 / 255.0, green: 76.0 / 255.0, blue: 158.0 / 255.0, alpha: 1),
        darkHighContrast: UIColor(red: 15.0 / 255.0, green: 82.0 / 255.0, blue: 166.0 / 255.0, alpha: 1)
    )

    static let primaryText = adaptive(
        light: UIColor(red: 0.06, green: 0.16, blue: 0.32, alpha: 1),
        dark: UIColor(red: 0.95, green: 0.97, blue: 1.00, alpha: 1),
        lightHighContrast: UIColor(red: 0.03, green: 0.09, blue: 0.20, alpha: 1),
        darkHighContrast: UIColor.white
    )

    static let secondaryText = adaptive(
        light: UIColor(red: 0.21, green: 0.30, blue: 0.43, alpha: 1),
        dark: UIColor(red: 0.75, green: 0.82, blue: 0.91, alpha: 1),
        lightHighContrast: UIColor(red: 0.13, green: 0.21, blue: 0.33, alpha: 1),
        darkHighContrast: UIColor(red: 0.86, green: 0.91, blue: 0.97, alpha: 1)
    )

    /// WCAG AA (>= 4.5:1) muted label color on both light and dark cards.
    static let tertiaryText = adaptive(
        light: UIColor(red: 0.26, green: 0.35, blue: 0.47, alpha: 1),
        dark: UIColor(red: 0.66, green: 0.74, blue: 0.85, alpha: 1),
        lightHighContrast: UIColor(red: 0.17, green: 0.25, blue: 0.37, alpha: 1),
        darkHighContrast: UIColor(red: 0.78, green: 0.85, blue: 0.94, alpha: 1)
    )

    static let heroText = Color.white
    static let heroSecondaryText = Color.white.opacity(0.92)

    /// Always-dark sky navy used for photo scrims and shadows behind white hero text.
    static let skyScrim = Color(red: 0.04, green: 0.11, blue: 0.22)

    static let cardFill = adaptive(
        light: UIColor(white: 1.0, alpha: 0.56),
        dark: UIColor(red: 0.07, green: 0.11, blue: 0.18, alpha: 0.64)
    )

    static let opaqueCardFill = adaptive(
        light: UIColor(red: 0.95, green: 0.97, blue: 1.00, alpha: 0.98),
        dark: UIColor(red: 0.09, green: 0.13, blue: 0.21, alpha: 0.98),
        lightHighContrast: UIColor.white,
        darkHighContrast: UIColor(red: 0.06, green: 0.09, blue: 0.15, alpha: 1)
    )

    static let cardStroke = adaptive(
        light: UIColor(white: 1.0, alpha: 0.78),
        dark: UIColor(red: 0.68, green: 0.80, blue: 0.96, alpha: 0.22)
    )

    static let highContrastCardStroke = adaptive(
        light: UIColor(red: 0.12, green: 0.24, blue: 0.42, alpha: 0.32),
        dark: UIColor(red: 0.74, green: 0.85, blue: 0.98, alpha: 0.46)
    )

    static let insetFill = adaptive(
        light: UIColor(white: 1.0, alpha: 0.52),
        dark: UIColor(red: 0.13, green: 0.19, blue: 0.28, alpha: 0.72)
    )

    static let opaqueInsetFill = adaptive(
        light: UIColor(red: 0.90, green: 0.94, blue: 0.99, alpha: 0.98),
        dark: UIColor(red: 0.14, green: 0.20, blue: 0.30, alpha: 0.98),
        lightHighContrast: UIColor(red: 0.93, green: 0.96, blue: 1.00, alpha: 1),
        darkHighContrast: UIColor(red: 0.12, green: 0.17, blue: 0.26, alpha: 1)
    )

    static let insetStroke = adaptive(
        light: UIColor(white: 1.0, alpha: 0.68),
        dark: UIColor(red: 0.70, green: 0.82, blue: 0.96, alpha: 0.20)
    )

    static let highContrastInsetStroke = adaptive(
        light: UIColor(red: 0.12, green: 0.24, blue: 0.42, alpha: 0.28),
        dark: UIColor(red: 0.74, green: 0.85, blue: 0.98, alpha: 0.40)
    )

    /// Adaptive badge backing for overlays like `ConditionIcon`'s precipitation drop.
    static let iconBadgeBackground = adaptive(
        light: UIColor(red: 0.98, green: 0.99, blue: 1.00, alpha: 0.96),
        dark: UIColor(red: 0.11, green: 0.16, blue: 0.25, alpha: 0.96)
    )

    /// Adaptive active pill fill for segmented controls on frosted cards.
    static let selectedSegmentFill = adaptive(
        light: UIColor(white: 1.0, alpha: 0.92),
        dark: UIColor(red: 0.20, green: 0.28, blue: 0.40, alpha: 0.94),
        lightHighContrast: UIColor.white,
        darkHighContrast: UIColor(red: 0.24, green: 0.34, blue: 0.48, alpha: 1)
    )

    static let divider = adaptive(
        light: UIColor(red: 0.06, green: 0.16, blue: 0.32, alpha: 0.11),
        dark: UIColor(white: 1.0, alpha: 0.14),
        lightHighContrast: UIColor(red: 0.06, green: 0.16, blue: 0.32, alpha: 0.24),
        darkHighContrast: UIColor(white: 1.0, alpha: 0.30)
    )

    static let shadow = adaptive(
        light: UIColor(red: 0.06, green: 0.16, blue: 0.32, alpha: 0.14),
        dark: UIColor(white: 0.0, alpha: 0.42)
    )

    private static let alertExtremeColor = adaptive(
        light: UIColor(red: 0.75, green: 0.08, blue: 0.12, alpha: 1),
        dark: UIColor(red: 1.00, green: 0.42, blue: 0.42, alpha: 1),
        lightHighContrast: UIColor(red: 0.62, green: 0.04, blue: 0.08, alpha: 1),
        darkHighContrast: UIColor(red: 1.00, green: 0.54, blue: 0.54, alpha: 1)
    )

    private static let alertSevereColor = adaptive(
        light: UIColor(red: 0.68, green: 0.23, blue: 0.00, alpha: 1),
        dark: UIColor(red: 1.00, green: 0.62, blue: 0.26, alpha: 1),
        lightHighContrast: UIColor(red: 0.56, green: 0.17, blue: 0.00, alpha: 1),
        darkHighContrast: UIColor(red: 1.00, green: 0.72, blue: 0.38, alpha: 1)
    )

    private static let alertModerateColor = adaptive(
        light: UIColor(red: 0.55, green: 0.33, blue: 0.00, alpha: 1),
        dark: UIColor(red: 0.98, green: 0.78, blue: 0.24, alpha: 1),
        lightHighContrast: UIColor(red: 0.45, green: 0.26, blue: 0.00, alpha: 1),
        darkHighContrast: UIColor(red: 1.00, green: 0.84, blue: 0.38, alpha: 1)
    )

    /// WCAG AA (>= 4.5:1) severity color for alert banners, details, and settings badges.
    static func alertSeverityColor(for severity: WeatherAlert.Severity) -> Color {
        switch severity {
        case .extreme:
            alertExtremeColor
        case .severe:
            alertSevereColor
        case .moderate:
            alertModerateColor
        case .minor, .unknown:
            accent
        }
    }

    static let horizontalPadding: CGFloat = 16
    static let sectionSpacing: CGFloat = 12
    static let cardPadding: CGFloat = 16
    static let cardRadius: CGFloat = 20
    static let smallRadius: CGFloat = 14
}

private struct WeatherSurfaceModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let cornerRadius: CGFloat

    private var usesOpaqueSurface: Bool {
        reduceTransparency || colorSchemeContrast == .increased
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let strokeColor = usesOpaqueSurface
            ? WeatherTheme.highContrastCardStroke
            : WeatherTheme.cardStroke
        let strokeWidth: CGFloat = colorSchemeContrast == .increased ? 1.5 : 1

        content.background {
            ZStack {
                // Keep the shadow on a single base shape so CoreAnimation uses a
                // clean shadowPath rather than offscreen compositing over material.
                shape
                    .fill(usesOpaqueSurface ? WeatherTheme.opaqueCardFill : WeatherTheme.cardFill)
                    .shadow(color: WeatherTheme.shadow, radius: 14, y: 6)

                if !usesOpaqueSurface {
                    shape
                        .fill(.ultraThinMaterial)
                }

                shape
                    .strokeBorder(strokeColor, lineWidth: strokeWidth)
            }
        }
    }
}

private struct WeatherInsetSurfaceModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let cornerRadius: CGFloat

    private var usesOpaqueSurface: Bool {
        reduceTransparency || colorSchemeContrast == .increased
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let fillColor = usesOpaqueSurface
            ? WeatherTheme.opaqueInsetFill
            : WeatherTheme.insetFill
        let strokeColor = usesOpaqueSurface
            ? WeatherTheme.highContrastInsetStroke
            : WeatherTheme.insetStroke
        let strokeWidth: CGFloat = colorSchemeContrast == .increased ? 1.5 : 1

        content.background {
            ZStack {
                shape
                    .fill(fillColor)
                shape
                    .strokeBorder(strokeColor, lineWidth: strokeWidth)
            }
        }
    }
}

extension View {
    func weatherSurface(cornerRadius: CGFloat = WeatherTheme.cardRadius) -> some View {
        modifier(WeatherSurfaceModifier(cornerRadius: cornerRadius))
    }

    func weatherInsetSurface(cornerRadius: CGFloat = WeatherTheme.smallRadius) -> some View {
        modifier(WeatherInsetSurfaceModifier(cornerRadius: cornerRadius))
    }

    /// Keeps white hero text legible over the brightest parts of the sky image.
    /// A tight edge shadow defines letterforms against white clouds; the soft
    /// one lifts the text off the photo.
    func heroTextShadow() -> some View {
        shadow(color: WeatherTheme.skyScrim.opacity(0.5), radius: 1.5, y: 1)
            .shadow(color: WeatherTheme.skyScrim.opacity(0.35), radius: 8, y: 2)
    }
}

struct WeatherCard<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    init(
        padding: CGFloat = WeatherTheme.cardPadding,
        @ViewBuilder content: () -> Content
    ) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .weatherSurface()
    }
}

struct SectionHeader: View {
    let title: String
    var subtitle: String?
    var showsChevron = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(WeatherTheme.primaryText)

                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(WeatherTheme.secondaryText)
                }
            }

            Spacer(minLength: 8)

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(WeatherTheme.tertiaryText)
                    .accessibilityHidden(true)
            }
        }
    }
}
