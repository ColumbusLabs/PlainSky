import Foundation

enum NWSParsing {
    // Formatters and the duration pattern are expensive to build and are
    // shared: grid enrichment parses thousands of intervals per refresh.
    // ISO8601DateFormatter and NSRegularExpression are thread safe for parsing
    // and matching.
    private static let fractionalFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let standardFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static let durationPattern = try? NSRegularExpression(
        pattern: #"^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+(?:\.\d+)?)S)?)?$"#
    )

    static func date(_ string: String?) -> Date? {
        guard let string else { return nil }
        return fractionalFormatter.date(from: string) ?? standardFormatter.date(from: string)
    }

    /// NWS product text is hard-wrapped at about 70 columns. Joins wrapped
    /// lines back into paragraphs without changing any words. Blank lines
    /// separate paragraphs, and "* " or "- " lines start a new one.
    static func unwrapped(_ text: String) -> String {
        var paragraphs: [String] = []
        var current: [String] = []

        func flush() {
            guard !current.isEmpty else { return }
            paragraphs.append(current.joined(separator: " "))
            current = []
        }

        let lines = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")
        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                flush()
                continue
            }
            if line.hasPrefix("* ") || line.hasPrefix("- ") {
                flush()
            }
            current.append(line)
        }
        flush()

        return paragraphs.joined(separator: "\n\n")
    }

    static func interval(_ string: String) -> (start: Date, end: Date)? {
        let parts = string.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2,
              let start = date(parts[0]),
              let duration = duration(parts[1]) else {
            return nil
        }

        return (start, start.addingTimeInterval(duration))
    }

    static func duration(_ string: String) -> TimeInterval? {
        guard let regex = durationPattern,
              let match = regex.firstMatch(
                in: string,
                range: NSRange(string.startIndex..., in: string)
              ) else {
            return nil
        }

        func group(_ index: Int) -> Double {
            let range = match.range(at: index)
            guard range.location != NSNotFound,
                  let swiftRange = Range(range, in: string) else {
                return 0
            }
            return Double(string[swiftRange]) ?? 0
        }

        return group(1) * 86_400
            + group(2) * 3_600
            + group(3) * 60
            + group(4)
    }
}

/// A grid series with its ISO 8601 intervals parsed and sorted once, for repeated lookups.
struct NWSParsedGridSeries: Sendable {
    let uom: String?
    private let entries: [(start: Date, end: Date, value: Double?)]
    private let hasOverlaps: Bool

    init(_ series: NWSGridValueSeries) {
        uom = series.uom
        var parsed: [(start: Date, end: Date, value: Double?)] = []
        parsed.reserveCapacity(series.values.count)
        var isSorted = true
        for entry in series.values {
            guard let interval = NWSParsing.interval(entry.validTime),
                  interval.end > interval.start else {
                continue
            }
            if let last = parsed.last, interval.start < last.start {
                isSorted = false
            }
            parsed.append((interval.start, interval.end, entry.value))
        }
        if !isSorted {
            parsed.sort { $0.start < $1.start }
        }
        var overlaps = false
        if parsed.count > 1 {
            for index in 1..<parsed.count where parsed[index].start < parsed[index - 1].end {
                overlaps = true
                break
            }
        }
        entries = parsed
        hasOverlaps = overlaps
    }

    func value(at date: Date) -> Double? {
        guard !entries.isEmpty else { return nil }
        var low = 0
        var high = entries.count
        while low < high {
            let mid = low + (high - low) / 2
            if entries[mid].start <= date {
                low = mid + 1
            } else {
                high = mid
            }
        }
        guard low > 0 else { return nil }

        if !hasOverlaps {
            let candidate = entries[low - 1]
            return date < candidate.end ? candidate.value : nil
        }

        for index in 0..<low where date < entries[index].end {
            return entries[index].value
        }
        return nil
    }
}

extension NWSGridValueSeries {
    func value(at date: Date) -> Double? {
        NWSParsedGridSeries(self).value(at: date)
    }
}
