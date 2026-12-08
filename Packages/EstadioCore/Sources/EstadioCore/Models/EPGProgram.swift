import Foundation

public struct EPGProgram: Identifiable, Codable, Sendable, Hashable {
    public let id: String
    public let title: String
    public let descriptionText: String?
    public let start: Date
    public let end: Date

    public init(
        id: String,
        title: String,
        descriptionText: String? = nil,
        start: Date,
        end: Date
    ) {
        self.id = id
        self.title = title
        self.descriptionText = descriptionText
        self.start = start
        self.end = end
    }

    public func isLive(at date: Date = .now) -> Bool {
        date >= start && date < end
    }

    public func progress(at date: Date = .now) -> Double {
        let total = end.timeIntervalSince(start)
        guard total > 0 else { return 0 }
        let elapsed = date.timeIntervalSince(start)
        return min(max(elapsed / total, 0), 1)
    }
}

struct XtreamShortEPGResponse: Decodable {
    let epgListings: [XtreamEPGListing]

    enum CodingKeys: String, CodingKey {
        case epgListings = "epg_listings"
    }
}

struct XtreamEPGListing: Decodable {
    let id: FlexibleString?
    let title: String?
    let description: String?
    let startTimestamp: FlexibleString?
    let stopTimestamp: FlexibleString?
    let start: String?
    let end: String?

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case description
        case startTimestamp = "start_timestamp"
        case stopTimestamp = "stop_timestamp"
        case start
        case end
    }

    func toEPGProgram() -> EPGProgram? {
        guard let startDate = parseDate(timestamp: startTimestamp?.value, isoFallback: start),
              let endDate = parseDate(timestamp: stopTimestamp?.value, isoFallback: end) else {
            return nil
        }

        let decodedTitle = decodeBase64IfNeeded(title) ?? "Emisión en directo"
        let decodedDesc = decodeBase64IfNeeded(description)
        let programID = id?.value ?? "\(Int(startDate.timeIntervalSince1970))-\(decodedTitle)"

        return EPGProgram(
            id: programID,
            title: decodedTitle,
            descriptionText: decodedDesc?.isEmpty == true ? nil : decodedDesc,
            start: startDate,
            end: endDate
        )
    }

    private func parseDate(timestamp: String?, isoFallback: String?) -> Date? {
        if let timestamp, let seconds = TimeInterval(timestamp), seconds > 0 {
            return Date(timeIntervalSince1970: seconds)
        }
        if let isoFallback {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
            if let date = formatter.date(from: isoFallback) {
                return date
            }
        }
        return nil
    }

    private func decodeBase64IfNeeded(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        if let data = Data(base64Encoded: raw),
           let decoded = String(data: data, encoding: .utf8),
           !decoded.isEmpty {
            return decoded
        }
        return raw
    }
}
