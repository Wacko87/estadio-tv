import Foundation

/// Perfil de buffering para equilibrar estabilidad anti-microcortes y latencia en directo.
public enum BufferProfile: String, Codable, Sendable, CaseIterable, Identifiable {
    case maximumStability = "stability"
    case balanced = "balanced"
    case lowLatency = "low_latency"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .maximumStability: "Estabilidad máxima (10 s — Anti-cortes)"
        case .balanced: "Equilibrado (6 s)"
        case .lowLatency: "Baja latencia (3 s)"
        }
    }

    public var forwardBufferDuration: TimeInterval {
        switch self {
        case .maximumStability: 10.0
        case .balanced: 6.0
        case .lowLatency: 3.0
        }
    }
}

/// Formato de stream preferido para canales en directo Xtream Codes.
public enum StreamFormat: String, Codable, Sendable, CaseIterable, Identifiable {
    case hls = "m3u8"
    case mpegTS = "ts"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .hls: "HLS (.m3u8)"
        case .mpegTS: "MPEG-TS (.ts)"
        }
    }
}

/// Configuración de un servidor Xtream Codes (la contraseña se guarda aparte en Keychain).
public struct XtreamServer: Identifiable, Codable, Sendable, Hashable {
    public let id: UUID
    public var name: String
    public var baseURL: String
    public var username: String
    public var preferredFormat: StreamFormat
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        baseURL: String,
        username: String,
        preferredFormat: StreamFormat = .hls,
        createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.baseURL = Self.normalizedBaseURL(baseURL)
        self.username = username
        self.preferredFormat = preferredFormat
        self.createdAt = createdAt
    }

    public static func normalizedBaseURL(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.lowercased().hasPrefix("http://") && !trimmed.lowercased().hasPrefix("https://") {
            trimmed = "https://" + trimmed
        }
        while trimmed.hasSuffix("/") && !trimmed.lowercased().hasSuffix("://") {
            trimmed.removeLast()
        }
        return trimmed
    }

    public static func isValidBaseURL(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let normalized = normalizedBaseURL(trimmed)
        guard let components = URLComponents(string: normalized),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host,
              !host.isEmpty,
              !host.contains(":") else {
            return false
        }
        return true
    }
}
