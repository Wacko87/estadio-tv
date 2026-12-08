import Foundation

public enum XtreamClientError: Error, LocalizedError, Sendable, Equatable {
    case invalidURL
    case httpError(Int)
    case responseTooLarge(Int)
    case decodingError(String)
    case inactiveAccount(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            "La dirección del servidor Xtream no es válida."
        case .httpError(let code):
            "El servidor respondió con error HTTP \(code)."
        case .responseTooLarge(let maxBytes):
            "La respuesta del servidor supera el límite seguro (\(maxBytes / (1024 * 1024)) MB)."
        case .decodingError(let detail):
            "No se pudo interpretar la respuesta del servidor: \(detail)"
        case .inactiveAccount(let status):
            "La cuenta Xtream no está activa (\(status))."
        }
    }
}

public protocol XtreamServicing: Sendable {
    func authenticate(server: XtreamServer, password: String) async throws -> XtreamAuthResponse
    func fetchLiveCategories(server: XtreamServer, password: String) async throws -> [LiveCategory]
    func fetchLiveChannels(server: XtreamServer, password: String, categoryID: String?) async throws -> [LiveChannel]
    func fetchShortEPG(server: XtreamServer, password: String, streamID: Int, limit: Int) async throws -> [EPGProgram]
}

public final class XtreamClient: XtreamServicing, @unchecked Sendable {
    private let session: URLSession
    private let decoder: JSONDecoder

    public static func makeEphemeralSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }

    public init(session: URLSession = XtreamClient.makeEphemeralSession()) {
        self.session = session
        self.decoder = JSONDecoder()
    }

    public func authenticate(server: XtreamServer, password: String) async throws -> XtreamAuthResponse {
        let url = try buildAPIURL(server: server, password: password, action: nil)
        let response: XtreamAuthResponse = try await request(url: url, maxBytes: 1 * 1024 * 1024)
        if !response.userInfo.isActive {
            throw XtreamClientError.inactiveAccount(response.userInfo.status ?? "desconocido")
        }
        return response
    }

    public func fetchLiveCategories(server: XtreamServer, password: String) async throws -> [LiveCategory] {
        let url = try buildAPIURL(server: server, password: password, action: "get_live_categories")
        return try await request(url: url, maxBytes: 2 * 1024 * 1024)
    }

    public func fetchLiveChannels(
        server: XtreamServer,
        password: String,
        categoryID: String? = nil
    ) async throws -> [LiveChannel] {
        var extra: [URLQueryItem] = []
        if let categoryID {
            extra.append(URLQueryItem(name: "category_id", value: categoryID))
        }
        let url = try buildAPIURL(server: server, password: password, action: "get_live_streams", extraItems: extra)
        return try await request(url: url, maxBytes: 20 * 1024 * 1024)
    }

    public func fetchShortEPG(
        server: XtreamServer,
        password: String,
        streamID: Int,
        limit: Int = 6
    ) async throws -> [EPGProgram] {
        let extra = [
            URLQueryItem(name: "stream_id", value: String(streamID)),
            URLQueryItem(name: "limit", value: String(limit))
        ]
        let url = try buildAPIURL(server: server, password: password, action: "get_short_epg", extraItems: extra)
        let response: XtreamShortEPGResponse = try await request(url: url, maxBytes: 2 * 1024 * 1024)
        return response.epgListings.compactMap { $0.toEPGProgram() }
    }

    // MARK: - Helpers

    public func buildAPIURL(
        server: XtreamServer,
        password: String,
        action: String?,
        extraItems: [URLQueryItem] = []
    ) throws -> URL {
        guard var components = URLComponents(string: "\(server.baseURL)/player_api.php") else {
            throw XtreamClientError.invalidURL
        }
        var items = [
            URLQueryItem(name: "username", value: server.username),
            URLQueryItem(name: "password", value: password)
        ]
        if let action {
            items.append(URLQueryItem(name: "action", value: action))
        }
        items.append(contentsOf: extraItems)
        components.queryItems = items

        guard let url = components.url else {
            throw XtreamClientError.invalidURL
        }
        return url
    }

    public func request<T: Decodable>(url: URL, maxBytes: Int = 20 * 1024 * 1024) async throws -> T {
        var req = URLRequest(url: url)
        req.timeoutInterval = 20
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("EstadioTV/1.0", forHTTPHeaderField: "User-Agent")

        let (bytes, response) = try await session.bytes(for: req)
        if let http = response as? HTTPURLResponse {
            if !(200...299).contains(http.statusCode) {
                throw XtreamClientError.httpError(http.statusCode)
            }
            if http.expectedContentLength > Int64(maxBytes) {
                throw XtreamClientError.responseTooLarge(maxBytes)
            }
        }

        var data = Data()
        data.reserveCapacity(min(maxBytes, 64 * 1024))
        for try await byte in bytes {
            data.append(byte)
            if data.count > maxBytes {
                throw XtreamClientError.responseTooLarge(maxBytes)
            }
        }

        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw XtreamClientError.decodingError(error.localizedDescription)
        }
    }
}
