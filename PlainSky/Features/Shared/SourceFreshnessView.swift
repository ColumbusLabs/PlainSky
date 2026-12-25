import SwiftUI

struct SourceFreshnessView: View {
    let metadata: WeatherSourceMetadata
    var compact = false

    private var referenceDate: Date {
        metadata.observedAt ?? metadata.issuedAt ?? metadata.fetchedAt
    }

    private var prefix: String {
        if metadata.observedAt != nil { return "Observed" }
        if metadata.issuedAt != nil { return "Issued" }
        return "Fetched"
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let isExpired = metadata.expiresAt.map { $0 < context.date } ?? false
            let freshnessText = "\(prefix) \(relativeAge(from: referenceDate, now: context.date))"

            HStack(spacing: 6) {
                Circle()
                    .fill(isExpired ? Color.orange : WeatherTheme.accent)
                    .frame(width: 6, height: 6)
                    .accessibilityHidden(true)

                if !compact {
                    Text(metadata.sourceName ?? metadata.provider.rawValue)
                        .lineLimit(1)

                    Text("·")
                        .foregroundStyle(WeatherTheme.tertiaryText)
                        .accessibilityHidden(true)
                }

                Text(freshnessText)
            }
            .font(.caption)
            .foregroundStyle(WeatherTheme.secondaryText)
            .accessibilityElement(children: .combine)
        }
    }

    private func relativeAge(from date: Date, now: Date) -> String {
        let elapsed = max(0, Int(now.timeIntervalSince(date)))
        if elapsed < 60 {
            return "just now"
        }

        let minutes = elapsed / 60
        if minutes < 60 {
            return "\(minutes) min ago"
        }

        let hours = minutes / 60
        if hours < 24 {
            return hours == 1 ? "1 hr ago" : "\(hours) hr ago"
        }

        let days = hours / 24
        return days == 1 ? "1 day ago" : "\(days) days ago"
    }
}
