import SwiftUI

struct NextHourPrecipitationCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let samples: [MinutePrecipitationSample]

    private func summary(for peakProbability: Double) -> String {
        switch peakProbability {
        case ..<0.2: "Low chance of precipitation"
        case ..<0.5: "Precipitation possible"
        default: "Precipitation likely"
        }
    }

    private var spanMinutes: Int {
        guard let first = samples.first, let last = samples.last else { return 0 }
        return Int((last.date.timeIntervalSince(first.date) / 60).rounded())
    }

    private var timeLabels: [String] {
        if spanMinutes >= 55 {
            if dynamicTypeSize >= .xxLarge {
                return ["Now", "30m", "1h"]
            }
            return ["Now", "10m", "20m", "30m", "40m", "50m", "1h"]
        }
        return ["Now", "\(spanMinutes)m"]
    }

    var body: some View {
        let peakProbability = samples.map(\.probability).max() ?? 0
        let summaryText = summary(for: peakProbability)
        let labels = timeLabels

        WeatherCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    SectionHeader(title: "Next Hour", subtitle: summaryText)

                    Text(WeatherFormatters.percent(peakProbability))
                        .font(.title2.weight(.bold).monospacedDigit())
                        .foregroundStyle(WeatherTheme.accent)
                }

                PrecipitationBars(samples: samples)
                    .frame(height: 36)

                HStack(spacing: 0) {
                    ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                        Text(label)
                        if index < labels.count - 1 {
                            Spacer(minLength: 0)
                        }
                    }
                }
                .font(.caption2)
                .foregroundStyle(WeatherTheme.tertiaryText)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "Next hour: \(summaryText), up to \(WeatherFormatters.percent(peakProbability))"
        )
    }
}

private struct PrecipitationBars: View {
    let samples: [MinutePrecipitationSample]

    var body: some View {
        Canvas { context, size in
            let count = samples.count
            guard count > 0, size.width > 0, size.height > 0 else { return }

            let spacing: CGFloat = count > 30 ? 1.5 : 3
            let totalSpacing = spacing * CGFloat(count - 1)
            let barWidth = max(1, (size.width - totalSpacing) / CGFloat(count))
            let cornerRadius = min(2, barWidth / 2)
            let trackColor = WeatherTheme.accent.opacity(0.16)

            for (index, sample) in samples.enumerated() {
                let x = CGFloat(index) * (barWidth + spacing)
                let trackRect = CGRect(x: x, y: 0, width: barWidth, height: size.height)
                let trackPath = Path(roundedRect: trackRect, cornerRadius: cornerRadius)
                context.fill(trackPath, with: .color(trackColor))

                let probability = min(max(sample.probability, 0), 1)
                guard probability > 0 else { continue }

                let fillHeight = min(size.height, max(4, size.height * probability))
                let fillRect = CGRect(
                    x: x,
                    y: size.height - fillHeight,
                    width: barWidth,
                    height: fillHeight
                )
                let fillPath = Path(roundedRect: fillRect, cornerRadius: cornerRadius)
                let fillColor = WeatherTheme.accent.opacity(0.78 + 0.22 * probability)
                context.fill(fillPath, with: .color(fillColor))
            }
        }
    }
}
