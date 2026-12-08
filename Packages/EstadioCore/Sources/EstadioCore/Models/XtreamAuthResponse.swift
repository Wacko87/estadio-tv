import Foundation

/// Helper de decodificación para campos Xtream que a veces llegan como String o Int.
public struct FlexibleString: Codable, Sendable, Hashable {
    public let value: String

    public init(_ value: String) {
        self.value = value
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let stringValue = try? container.decode(String.self) {
            self.value = stringValue
        } else if let intValue = try? container.decode(Int.self) {
            self.value = String(intValue)
        } else if let doubleValue = try? container.decode(Double.self) {
            self.value = String(Int(doubleValue))
        } else {
            self.value = ""
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

public struct XtreamAuthResponse: Codable, Sendable, Equatable {
    public let userInfo: XtreamUserInfo
    public let serverInfo: XtreamServerInfo?

    enum CodingKeys: String, CodingKey {
        case userInfo = "user_info"
        case serverInfo = "server_info"
    }
}

public struct XtreamUserInfo: Codable, Sendable, Equatable {
    public let username: String?
    public let status: String?
    public let expDate: String?
    public let activeCons: FlexibleString?
    public let maxConnections: FlexibleString?

    enum CodingKeys: String, CodingKey {
        case username
        case status
        case expDate = "exp_date"
        case activeCons = "active_cons"
        case maxConnections = "max_connections"
    }

    public var isActive: Bool {
        status?.lowercased() == "active"
    }

    public var expirationDate: Date? {
        guard let expDate, let timestamp = TimeInterval(expDate) else { return nil }
        return Date(timeIntervalSince1970: timestamp)
    }
}

public struct XtreamServerInfo: Codable, Sendable, Equatable {
    public let url: String?
    public let port: FlexibleString?
    public let httpsPort: FlexibleString?
    public let serverProtocol: String?
    public let timezone: String?

    enum CodingKeys: String, CodingKey {
        case url
        case port
        case httpsPort = "https_port"
        case serverProtocol = "server_protocol"
        case timezone
    }
}
