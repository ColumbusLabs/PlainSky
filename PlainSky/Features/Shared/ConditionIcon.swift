import SwiftUI

struct ConditionIcon: View {
    let condition: WeatherCondition
    var isDaytime = true
    var size: CGFloat = 24
    var precipitationChance: Double?

    var body: some View {
        Image(systemName: condition.symbolName(isDaytime: isDaytime))
            .symbolRenderingMode(.multicolor)
            .foregroundStyle(WeatherTheme.accent)
            .font(.system(size: size, weight: .medium))
            .overlay(alignment: .bottomTrailing) {
                if let level = PrecipitationChanceLevel(chance: precipitationChance) {
                    PrecipitationChanceIcon(level: level, size: max(12, size * 0.45))
                        .padding(2)
                        .background(.white, in: Circle())
                        .offset(x: 7, y: 4)
                }
            }
            .accessibilityHidden(true)
    }
}

/// Uses the displayed rounded percentage so the icon and label agree at a boundary.
enum PrecipitationChanceLevel: Equatable {
    case low, medium, high

    init?(chance: Double?) {
        guard let chance, chance.isFinite else { return nil }
        let percent = (chance * 100).rounded()
        guard percent > 0 else { return nil }
        if percent < 30 {
            self = .low
        } else if percent < 60 {
            self = .medium
        } else {
            self = .high
        }
    }
}

struct PrecipitationChanceIcon: View {
    let level: PrecipitationChanceLevel
    var size: CGFloat = 11

    var body: some View {
        ZStack {
            Image(systemName: "drop")
            if level == .medium {
                Image(systemName: "drop.fill")
                    .mask {
                        GeometryReader { geometry in
                            Rectangle()
                                .frame(height: geometry.size.height / 2)
                                .frame(maxHeight: .infinity, alignment: .bottom)
                        }
                    }
            } else if level == .high {
                Image(systemName: "drop.fill")
            }
        }
        .font(.system(size: size, weight: .semibold))
        .foregroundStyle(WeatherTheme.accent)
        .accessibilityHidden(true)
    }
}

struct PrecipitationChanceLabel: View {
    let chance: Double?
    var showsIcon = true

    var body: some View {
        HStack(spacing: 2) {
            if showsIcon, let level = PrecipitationChanceLevel(chance: chance) {
                PrecipitationChanceIcon(level: level)
            }
            Text(WeatherFormatters.percent(chance))
                .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(chance.map { "Precipitation chance \(WeatherFormatters.percent($0))" }
            ?? "Precipitation chance unavailable")
    }
}
