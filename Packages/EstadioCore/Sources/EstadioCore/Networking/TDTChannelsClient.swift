import Foundation

public struct TDTChannelsPayload: Sendable {
    public let tvChannels: [TDTChannel]
    public let radioChannels: [TDTChannel]
    public let epgByID: [String: [EPGProgram]]
    public let updatedFromRemote: Bool
}

public protocol TDTChannelsServicing: Sendable {
    func fetchAll(forceRefresh: Bool) async throws -> TDTChannelsPayload
}

private struct CacheMetadata: Codable {
    var etag: String?
    var lastModified: String?
    var lastCheckedAt: Date
}

public actor TDTChannelsClient: TDTChannelsServicing {
    private let session: URLSession
    private let cacheDir: URL
    private let checkInterval: TimeInterval = 2 * 3600

    private static let tvURL = URL(string: "https://www.tdtchannels.com/lists/tv.json")!
    private static let iptvOrgURL = URL(string: "https://iptv-org.github.io/iptv/countries/es.m3u")!
    private static let radioURL = URL(string: "https://www.tdtchannels.com/lists/radio.json")!
    private static let epgURL = URL(string: "https://www.tdtchannels.com/epg/TV.json")!

    public init(session: URLSession = XtreamClient.makeEphemeralSession(), cacheDir: URL? = nil) {
        self.session = session
        self.cacheDir = cacheDir
            ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
    }

    public func fetchAll(forceRefresh: Bool = false) async throws -> TDTChannelsPayload {
        async let tvResult = fetchDataConditional(url: Self.tvURL, cacheName: "tdt-tv-v2.json", maxBytes: 4 * 1024 * 1024, forceRefresh: forceRefresh)
        async let iptvOrgResult = fetchDataConditional(url: Self.iptvOrgURL, cacheName: "iptv-org-es.m3u", maxBytes: 4 * 1024 * 1024, forceRefresh: forceRefresh)
        async let radioResult = fetchDataConditional(url: Self.radioURL, cacheName: "tdt-radio.json", maxBytes: 4 * 1024 * 1024, forceRefresh: forceRefresh)
        async let epgResult = fetchDataConditional(url: Self.epgURL, cacheName: "tdt-epg.json", maxBytes: 12 * 1024 * 1024, forceRefresh: forceRefresh)

        let (tvRes, iptvRes, radioRes, epgRes) = try await (tvResult, iptvOrgResult, radioResult, epgResult)

        let tdtChannels = try Self.parseChannelList(data: tvRes.data, isRadio: false)
        let iptvOrgChannels = (try? Self.parseIPTVOrgM3U(data: iptvRes.data)) ?? []
        let mergedTV = Self.mergeChannels(primary: tdtChannels, secondary: iptvOrgChannels)
        let radioChannels = try Self.parseChannelList(data: radioRes.data, isRadio: true)
        let epgByID = (try? Self.parseEPG(data: epgRes.data)) ?? [:]

        return TDTChannelsPayload(
            tvChannels: mergedTV,
            radioChannels: radioChannels,
            epgByID: epgByID,
            updatedFromRemote: tvRes.wasUpdated || iptvRes.wasUpdated || radioRes.wasUpdated || epgRes.wasUpdated
        )
    }

    // MARK: - Parsers públicos

    public static func parseChannelList(data: Data, isRadio: Bool) throws -> [TDTChannel] {
        let root = try JSONDecoder().decode(TDTListRootDTO.self, from: data)
        let allowedFormats: Set<String> = isRadio
            ? ["aac", "mp3", "m3u8", "stream"]
            : ["m3u8", "mp4"]

        var result: [TDTChannel] = []
        for country in root.countries where country.name.caseInsensitiveCompare("Spain") == .orderedSame {
            for ambit in country.ambits {
                for dto in ambit.channels {
                    let urls: [URL] = dto.options.compactMap { opt in
                        guard let fmt = opt.format?.lowercased(), allowedFormats.contains(fmt),
                              let rawURL = opt.url,
                              !rawURL.contains("[DEVICE_ID]"),
                              let components = URLComponents(string: rawURL),
                              let scheme = components.scheme?.lowercased(),
                              scheme == "https" || scheme == "http",
                              let host = components.host, !host.isEmpty else {
                            return nil
                        }
                        return components.url
                    }
                    let safeWeb = validatedWebURL(dto.web)
                    guard !urls.isEmpty || (!isRadio && safeWeb != nil) else { continue }

                    let safeLogo = validatedWebURL(dto.logo)
                    let cleanEPG = (dto.epgID?.isEmpty == false) ? dto.epgID : nil
                    let id = "\(isRadio ? "radio" : "tv")-\(ambit.name)-\(dto.name)"

                    result.append(TDTChannel(
                        id: id,
                        name: dto.name,
                        ambit: ambit.name,
                        logoURL: safeLogo,
                        webURL: safeWeb,
                        epgID: cleanEPG,
                        streamURLs: urls,
                        isRadio: isRadio
                    ))
                }
            }
        }
        return result
    }

    public static func parseIPTVOrgM3U(data: Data) throws -> [TDTChannel] {
        guard let text = String(data: data, encoding: .utf8) else { return [] }
        let lines = text.components(separatedBy: .newlines)
        var channels: [TDTChannel] = []
        var pendingName: String?
        var pendingLogo: URL?

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }
            if line.hasPrefix("#EXTINF") {
                pendingLogo = extractAttribute("tvg-logo", from: line).flatMap { validatedWebURL($0) }
                if let commaIndex = line.lastIndex(of: ",") {
                    let rawName = String(line[line.index(after: commaIndex)...]).trimmingCharacters(in: .whitespaces)
                    pendingName = cleanDisplayName(rawName)
                }
            } else if !line.hasPrefix("#"), let name = pendingName {
                if let url = validatedWebURL(line),
                   url.pathExtension.lowercased() == "m3u8" || line.lowercased().contains(".m3u8") {
                    channels.append(TDTChannel(
                        id: "iptvorg-\(name)",
                        name: name,
                        ambit: "IPTV-Org España",
                        logoURL: pendingLogo,
                        epgID: nil,
                        streamURLs: [url],
                        isRadio: false
                    ))
                }
                pendingName = nil
                pendingLogo = nil
            }
        }
        return channels
    }

    public static func mergeChannels(primary: [TDTChannel], secondary: [TDTChannel]) -> [TDTChannel] {
        var merged = primary
        var indexByKey: [String: Int] = [:]
        for (idx, ch) in merged.enumerated() {
            let key = normalizedChannelKey(ch.name)
            if indexByKey[key] == nil {
                indexByKey[key] = idx
            }
        }

        for sec in secondary {
            let key = normalizedChannelKey(sec.name)
            if let existingIdx = indexByKey[key] {
                let existing = merged[existingIdx]
                var combinedURLs = existing.streamURLs
                for url in sec.streamURLs where !combinedURLs.contains(url) {
                    combinedURLs.append(url)
                }
                if combinedURLs.count != existing.streamURLs.count {
                    merged[existingIdx] = TDTChannel(
                        id: existing.id,
                        name: existing.name,
                        ambit: existing.ambit,
                        logoURL: existing.logoURL ?? sec.logoURL,
                        webURL: existing.webURL ?? sec.webURL,
                        epgID: existing.epgID,
                        streamURLs: combinedURLs,
                        isRadio: existing.isRadio
                    )
                }
            } else {
                indexByKey[key] = merged.count
                merged.append(sec)
            }
        }
        return merged
    }

    public static func parseEPG(data: Data) throws -> [String: [EPGProgram]] {
        let channels = try JSONDecoder().decode([TDTEPGChannelDTO].self, from: data)
        var map: [String: [EPGProgram]] = [:]
        map.reserveCapacity(channels.count)
        for ch in channels {
            let programs = ch.events.map { ev in
                EPGProgram(
                    id: "\(ch.name)-\(Int(ev.hi))",
                    title: ev.t,
                    descriptionText: ev.d,
                    start: Date(timeIntervalSince1970: ev.hi),
                    end: Date(timeIntervalSince1970: ev.hf)
                )
            }
            map[ch.name] = programs
        }
        return map
    }

    // MARK: - Helpers

    private static func validatedWebURL(_ raw: String?) -> URL? {
        guard let raw,
              let comp = URLComponents(string: raw),
              let s = comp.scheme?.lowercased(), s == "https" || s == "http",
              let h = comp.host, !h.isEmpty else { return nil }
        return comp.url
    }

    private static func extractAttribute(_ attr: String, from line: String) -> String? {
        let token = "\(attr)=\""
        guard let startRange = line.range(of: token) else { return nil }
        let rest = line[startRange.upperBound...]
        guard let endQuote = rest.firstIndex(of: "\"") else { return nil }
        return String(rest[..<endQuote])
    }

    private static func cleanDisplayName(_ raw: String) -> String {
        var name = raw
        let patterns = [
            #"\s*\([^)]*\)"#,
            #"\s*\[[^\]]*\]"#
        ]
        for pattern in patterns {
            name = name.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        return name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func normalizedChannelKey(_ name: String) -> String {
        let cleaned = cleanDisplayName(name)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
        let parts = cleaned
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty && $0 != "hd" && $0 != "fhd" && $0 != "uhd" && $0 != "sd" && $0 != "tv" }
        return parts.joined()
    }

    // MARK: - Red condicional con ETag / Last-Modified + anti-OOM

    private func fetchDataConditional(
        url: URL,
        cacheName: String,
        maxBytes: Int,
        forceRefresh: Bool
    ) async throws -> (data: Data, wasUpdated: Bool) {
        let cacheURL = cacheDir.appendingPathComponent(cacheName)
        let metaURL = cacheDir.appendingPathComponent("\(cacheName).meta.json")
        let meta = (try? Data(contentsOf: metaURL)).flatMap { try? JSONDecoder().decode(CacheMetadata.self, from: $0) }

        if !forceRefresh,
           let meta,
           Date.now.timeIntervalSince(meta.lastCheckedAt) < checkInterval,
           let cached = try? Data(contentsOf: cacheURL) {
            return (cached, false)
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 25
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        if !forceRefresh, let meta {
            if let etag = meta.etag {
                req.setValue(etag, forHTTPHeaderField: "If-None-Match")
            }
            if let lastMod = meta.lastModified {
                req.setValue(lastMod, forHTTPHeaderField: "If-Modified-Since")
            }
        }

        let (bytes, response) = try await session.bytes(for: req)
        if let http = response as? HTTPURLResponse {
            if http.statusCode == 304, let cached = try? Data(contentsOf: cacheURL) {
                let refreshedMeta = CacheMetadata(etag: meta?.etag, lastModified: meta?.lastModified, lastCheckedAt: .now)
                if let encoded = try? JSONEncoder().encode(refreshedMeta) {
                    try? encoded.write(to: metaURL, options: .atomic)
                }
                return (cached, false)
            }
            if !(200...299).contains(http.statusCode) {
                if let fallback = try? Data(contentsOf: cacheURL) {
                    return (fallback, false)
                }
                throw XtreamClientError.httpError(http.statusCode)
            }
            if http.expectedContentLength > Int64(maxBytes) {
                throw XtreamClientError.responseTooLarge(maxBytes)
            }
        }

        var data = Data()
        data.reserveCapacity(128 * 1024)
        for try await byte in bytes {
            data.append(byte)
            if data.count > maxBytes {
                throw XtreamClientError.responseTooLarge(maxBytes)
            }
        }

        try? data.write(to: cacheURL, options: .atomic)
        let http = response as? HTTPURLResponse
        let newMeta = CacheMetadata(
            etag: http?.value(forHTTPHeaderField: "ETag"),
            lastModified: http?.value(forHTTPHeaderField: "Last-Modified"),
            lastCheckedAt: .now
        )
        if let encoded = try? JSONEncoder().encode(newMeta) {
            try? encoded.write(to: metaURL, options: .atomic)
        }
        return (data, true)
    }
}
