import Foundation

public struct TDTChannel: Identifiable, Codable, Sendable, Hashable {
    public let id: String
    public let name: String
    public let ambit: String
    public let logoURL: URL?
    public let webURL: URL?
    public let epgID: String?
    public let streamURLs: [URL]
    public let isRadio: Bool

    public var primaryURL: URL? { streamURLs.first }
    public var isWebOnly: Bool { streamURLs.isEmpty && webURL != nil }

    public init(
        id: String,
        name: String,
        ambit: String,
        logoURL: URL?,
        webURL: URL? = nil,
        epgID: String?,
        streamURLs: [URL],
        isRadio: Bool
    ) {
        self.id = id
        self.name = name
        self.ambit = ambit
        self.logoURL = logoURL
        self.webURL = webURL
        self.epgID = epgID
        self.streamURLs = streamURLs
        self.isRadio = isRadio
    }
}

// MARK: - DTOs JSON oficiales de TDTChannels

struct TDTListRootDTO: Decodable {
    let countries: [TDTCountryDTO]
}

struct TDTCountryDTO: Decodable {
    let name: String
    let ambits: [TDTAmbitDTO]
}

struct TDTAmbitDTO: Decodable {
    let name: String
    let channels: [TDTChannelDTO]
}

struct TDTChannelDTO: Decodable {
    let name: String
    let web: String?
    let logo: String?
    let epgID: String?
    let options: [TDTOptionDTO]

    enum CodingKeys: String, CodingKey {
        case name
        case web
        case logo
        case epgID = "epg_id"
        case options
    }
}

struct TDTOptionDTO: Decodable {
    let format: String?
    let url: String?
}

struct TDTEPGChannelDTO: Decodable {
    let name: String
    let events: [TDTEPGEventDTO]
}

struct TDTEPGEventDTO: Decodable {
    let hi: TimeInterval
    let hf: TimeInterval
    let t: String
    let d: String?
}
