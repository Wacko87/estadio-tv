import Foundation

public struct LiveCategory: Identifiable, Codable, Sendable, Hashable {
    public let id: String
    public let name: String
    public let parentID: Int

    enum CodingKeys: String, CodingKey {
        case id = "category_id"
        case name = "category_name"
        case parentID = "parent_id"
    }

    public init(id: String, name: String, parentID: Int = 0) {
        self.id = id
        self.name = name
        self.parentID = parentID
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(FlexibleString.self, forKey: .id).value
        self.name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Sin categoría"
        if let intParent = try? container.decode(Int.self, forKey: .parentID) {
            self.parentID = intParent
        } else if let strParent = try? container.decode(String.self, forKey: .parentID), let parsed = Int(strParent) {
            self.parentID = parsed
        } else {
            self.parentID = 0
        }
    }
}

public struct LiveChannel: Identifiable, Codable, Sendable, Hashable {
    public let streamID: Int
    public let number: Int
    public let name: String
    public let iconURL: String?
    public let epgChannelID: String?
    public let categoryID: String
    public let hasArchive: Bool

    public var id: Int { streamID }

    enum CodingKeys: String, CodingKey {
        case streamID = "stream_id"
        case number = "num"
        case name
        case iconURL = "stream_icon"
        case epgChannelID = "epg_channel_id"
        case categoryID = "category_id"
        case tvArchive = "tv_archive"
    }

    public init(
        streamID: Int,
        number: Int = 0,
        name: String,
        iconURL: String? = nil,
        epgChannelID: String? = nil,
        categoryID: String,
        hasArchive: Bool = false
    ) {
        self.streamID = streamID
        self.number = number
        self.name = name
        self.iconURL = iconURL
        self.epgChannelID = epgChannelID
        self.categoryID = categoryID
        self.hasArchive = hasArchive
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let intID = try? container.decode(Int.self, forKey: .streamID) {
            self.streamID = intID
        } else {
            let strID = try container.decode(String.self, forKey: .streamID)
            self.streamID = Int(strID) ?? 0
        }
        self.number = (try? container.decode(Int.self, forKey: .number)) ?? 0
        self.name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Canal \(streamID)"
        let rawIcon = try container.decodeIfPresent(String.self, forKey: .iconURL)
        self.iconURL = (rawIcon?.isEmpty == false) ? rawIcon : nil
        let rawEPG = try container.decodeIfPresent(String.self, forKey: .epgChannelID)
        self.epgChannelID = (rawEPG?.isEmpty == false) ? rawEPG : nil
        self.categoryID = (try? container.decode(FlexibleString.self, forKey: .categoryID).value) ?? "0"
        let archiveInt = (try? container.decode(Int.self, forKey: .tvArchive)) ?? 0
        self.hasArchive = archiveInt == 1
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(streamID, forKey: .streamID)
        try container.encode(number, forKey: .number)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(iconURL, forKey: .iconURL)
        try container.encodeIfPresent(epgChannelID, forKey: .epgChannelID)
        try container.encode(categoryID, forKey: .categoryID)
        try container.encode(hasArchive ? 1 : 0, forKey: .tvArchive)
    }

    /// Devuelve la URL del icono solo si usa un esquema web seguro (`http` o `https`) y tiene host válido.
    public var safeIconURL: URL? {
        guard let iconURL,
              let components = URLComponents(string: iconURL),
              let scheme = components.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = components.host,
              !host.isEmpty else {
            return nil
        }
        return components.url
    }

    /// Construye la URL de reproducción Xtream Codes para el canal.
    public func streamURL(server: XtreamServer, password: String, format: StreamFormat? = nil) -> URL? {
        let targetFormat = format ?? server.preferredFormat
        let unreserved = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        let encodedUser = server.username.addingPercentEncoding(withAllowedCharacters: unreserved) ?? server.username
        let encodedPass = password.addingPercentEncoding(withAllowedCharacters: unreserved) ?? password
        return URL(string: "\(server.baseURL)/live/\(encodedUser)/\(encodedPass)/\(streamID).\(targetFormat.rawValue)")
    }

    /// Construye la URL de Catch-Up / Timeshift Xtream Codes cuando `hasArchive == true`.
    public func timeshiftURL(
        server: XtreamServer,
        password: String,
        start: Date,
        durationMinutes: Int
    ) -> URL? {
        guard hasArchive, durationMinutes > 0 else { return nil }
        let unreserved = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        let encodedUser = server.username.addingPercentEncoding(withAllowedCharacters: unreserved) ?? server.username
        let encodedPass = password.addingPercentEncoding(withAllowedCharacters: unreserved) ?? password

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd:HH-mm"
        let startString = formatter.string(from: start)

        return URL(string: "\(server.baseURL)/timeshift/\(encodedUser)/\(encodedPass)/\(durationMinutes)/\(startString)/\(streamID).m3u8")
    }
}
