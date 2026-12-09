import Foundation
import Testing
@testable import EstadioCore

@Suite("EstadioCore Tests")
struct EstadioCoreTests {

    @Test("Normaliza URL del servidor Xtream y genera URL de stream")
    func serverNormalizationAndStreamURL() {
        let server = XtreamServer(
            name: "Servidor Principal",
            baseURL: "demo.example.com:8080///",
            username: "user1",
            preferredFormat: .hls
        )
        #expect(server.baseURL == "https://demo.example.com:8080")
        #expect(XtreamServer.isValidBaseURL("demo.example.com:8080") == true)
        #expect(XtreamServer.isValidBaseURL("javascript:alert(1)") == false)
        #expect(XtreamServer.isValidBaseURL("http://") == false)

        let channel = LiveChannel(
            streamID: 4201,
            number: 1,
            name: "Estadio Deportes 1",
            categoryID: "10"
        )
        let hlsURL = channel.streamURL(server: server, password: "se/cr?et#1")
        #expect(hlsURL?.absoluteString == "https://demo.example.com:8080/live/user1/se%2Fcr%3Fet%231/4201.m3u8")

        let tsURL = channel.streamURL(server: server, password: "secret", format: .mpegTS)
        #expect(tsURL?.absoluteString == "https://demo.example.com:8080/live/user1/secret/4201.ts")

        let archiveChannel = LiveChannel(streamID: 4202, name: "Archivo HD", categoryID: "10", hasArchive: true)
        let catchup = archiveChannel.timeshiftURL(
            server: server,
            password: "secret",
            start: Date(timeIntervalSince1970: 1_700_000_000),
            durationMinutes: 90
        )
        #expect(catchup?.absoluteString.contains("/timeshift/user1/secret/90/") == true)
        #expect(catchup?.absoluteString.hasSuffix("/4202.m3u8") == true)
    }

    @Test("Decodifica categorías y canales con IDs mixtos Int/String")
    func decodesMixedXtreamJSON() throws {
        let categoryJSON = Data(#"[{"category_id": 12, "category_name": "Fútbol", "parent_id": "0"}]"#.utf8)
        let categories = try JSONDecoder().decode([LiveCategory].self, from: categoryJSON)
        #expect(categories.count == 1)
        #expect(categories[0].id == "12")
        #expect(categories[0].name == "Fútbol")

        let channelJSON = Data(#"[{"stream_id": "99", "num": 5, "name": "Motor HD", "stream_icon": "", "epg_channel_id": "motor.es", "category_id": 12, "tv_archive": 1}]"#.utf8)
        let channels = try JSONDecoder().decode([LiveChannel].self, from: channelJSON)
        #expect(channels.count == 1)
        #expect(channels[0].streamID == 99)
        #expect(channels[0].iconURL == nil)
        #expect(channels[0].hasArchive == true)
    }

    @Test("Calcula progreso de programa EPG en directo")
    func epgProgressCalculation() {
        let start = Date(timeIntervalSince1970: 1_000)
        let end = Date(timeIntervalSince1970: 2_000)
        let program = EPGProgram(id: "1", title: "Partido en Vivo", start: start, end: end)

        #expect(program.isLive(at: Date(timeIntervalSince1970: 1_500)) == true)
        #expect(program.progress(at: Date(timeIntervalSince1970: 1_500)) == 0.5)
        #expect(program.isLive(at: Date(timeIntervalSince1970: 2_100)) == false)
    }

    @Test("LibraryStore sincroniza servidor, favoritos y oculta categorías")
    @MainActor
    func libraryStoreSyncAndPreferences() async throws {
        let suiteName = "estadio.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let mockService = MockXtreamService()
        let credStore = InMemoryCredentialStore()
        let store = LibraryStore(client: mockService, credentials: credStore, defaults: defaults)

        let server = XtreamServer(name: "Test", baseURL: "https://iptv.example.com", username: "demo")
        try store.addOrUpdateServer(server, password: "pass")
        await store.refreshActiveServer()

        #expect(store.lastError == nil)
        #expect(store.categories.count == 2)
        #expect(store.channels.count == 2)

        store.toggleFavorite(streamID: 101)
        #expect(store.favoriteChannels.map(\.streamID) == [101])

        store.toggleCategoryVisibility(categoryID: "2")
        #expect(store.visibleCategories.map(\.id) == ["1"])
        #expect(store.visibleChannels.map(\.streamID) == [101])
    }

    @Test("DiskEPGCache guarda, lee y detecta expiración TTL")
    func diskEPGCacheTTL() async {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("epg-test-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let cache = DiskEPGCache(directory: tempDir)
        let program = EPGProgram(
            id: "p1",
            title: "Final Copa",
            start: Date(timeIntervalSince1970: 100),
            end: Date(timeIntervalSince1970: 200)
        )
        let entry = CachedEPGEntry(programs: [program], fetchedAt: Date(timeIntervalSince1970: 1_000))
        await cache.saveEntry(entry, for: 229)

        let reloadedCache = DiskEPGCache(directory: tempDir)
        let loaded = await reloadedCache.loadEntry(for: 229)
        #expect(loaded?.programs.first?.title == "Final Copa")
        #expect(loaded?.isExpired(ttl: 1_500, relativeTo: Date(timeIntervalSince1970: 2_000)) == false)
        #expect(loaded?.isExpired(ttl: 1_500, relativeTo: Date(timeIntervalSince1970: 3_000)) == true)
    }

    @Test("LiveChannel.safeIconURL filtra esquemas no seguros")
    func safeIconURLValidation() {
        let valid = LiveChannel(streamID: 1, name: "HD", iconURL: "https://cdn.example.com/logo.png", categoryID: "1")
        #expect(valid.safeIconURL?.absoluteString == "https://cdn.example.com/logo.png")

        let fileScheme = LiveChannel(streamID: 2, name: "File", iconURL: "file:///etc/passwd", categoryID: "1")
        #expect(fileScheme.safeIconURL == nil)

        let jsScheme = LiveChannel(streamID: 3, name: "JS", iconURL: "javascript:alert(1)", categoryID: "1")
        #expect(jsScheme.safeIconURL == nil)
    }

    @Test("LibraryStore sugiere canales espejo y guarda respaldos manuales")
    @MainActor
    func backupChannelsMatchingAndPersistence() async throws {
        let suiteName = "estadio.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = LibraryStore(client: MockXtreamService(), credentials: InMemoryCredentialStore(), defaults: defaults)
        let server = XtreamServer(name: "Test", baseURL: "https://iptv.example.com", username: "demo")
        try store.addOrUpdateServer(server, password: "pass")
        await store.refreshActiveServer()

        let ch1 = LiveChannel(streamID: 101, name: "Estadio 1", categoryID: "1")
        store.setBackupChannels([102], for: ch1.streamID)
        #expect(store.backupChannels(for: ch1).map(\.streamID) == [102])

        store.addMomentBookmark(channel: ch1, programTitle: "Gol Minuto 88")
        #expect(store.momentBookmarks.count == 1)
        #expect(store.momentBookmarks.first?.programTitle == "Gol Minuto 88")

        store.isAntiSpoilerEnabled = true
        #expect(store.displayProgramTitle(for: ch1.streamID) == "Modo Anti-Spoiler activo")

        store.requireAuthForSettings = true
        let reloadedStore = LibraryStore(client: MockXtreamService(), credentials: InMemoryCredentialStore(), defaults: defaults)
        #expect(reloadedStore.requireAuthForSettings == true)
        #expect(reloadedStore.isAntiSpoilerEnabled == true)
    }

    @Test("TDTChannelsClient decodifica tv.json, radio.json y epg/TV.json filtrando formatos")
    func tdtChannelsParsing() throws {
        let tvJSON = Data("""
        {
          "countries": [{
            "name": "Spain",
            "ambits": [{
              "name": "Generalistas",
              "channels": [{
                "name": "La 1",
                "logo": "https://img.example.com/la1.png",
                "epg_id": "La1.TV",
                "options": [
                  {"format": "m3u8", "url": "https://rtve.example.com/la1.m3u8"},
                  {"format": "mpd", "url": "https://rtve.example.com/la1.mpd"}
                ]
              }]
            }]
          }]
        }
        """.utf8)
        let tv = try TDTChannelsClient.parseChannelList(data: tvJSON, isRadio: false)
        #expect(tv.count == 1)
        #expect(tv[0].name == "La 1")
        #expect(tv[0].streamURLs.count == 1)
        #expect(tv[0].primaryURL?.absoluteString == "https://rtve.example.com/la1.m3u8")

        let radioJSON = Data("""
        {
          "countries": [{
            "name": "Spain",
            "ambits": [{
              "name": "Deportivas",
              "channels": [{
                "name": "Cadena SER",
                "logo": null,
                "epg_id": null,
                "options": [{"format": "aac", "url": "https://stream.example.com/ser.aac"}]
              }]
            }]
          }]
        }
        """.utf8)
        let radios = try TDTChannelsClient.parseChannelList(data: radioJSON, isRadio: true)
        #expect(radios.count == 1)
        #expect(radios[0].isRadio == true)

        let epgJSON = Data("""
        [{"name": "La1.TV", "events": [{"hi": 1000, "hf": 2000, "t": "Telediario", "d": "Noticias"}]}]
        """.utf8)
        let epg = try TDTChannelsClient.parseEPG(data: epgJSON)
        #expect(epg["La1.TV"]?.first?.title == "Telediario")

        let m3u = Data("""
        #EXTM3U
        #EXTINF:-1 tvg-logo="https://img.example.com/la1-alt.png",La 1 (1080p) [Geo-blocked]
        https://iptvorg.example.com/la1.m3u8
        #EXTINF:-1,Canal Exclusivo (720p)
        https://iptvorg.example.com/exclusivo.m3u8
        """.utf8)
        let iptvOrg = try TDTChannelsClient.parseIPTVOrgM3U(data: m3u)
        #expect(iptvOrg.count == 2)

        let merged = TDTChannelsClient.mergeChannels(primary: tv, secondary: iptvOrg)
        #expect(merged.count == 2)
        #expect(merged[0].streamURLs.count == 2)
        #expect(merged[1].ambit == "IPTV-Org España")
    }
}

private struct MockXtreamService: XtreamServicing {
    func authenticate(server: XtreamServer, password: String) async throws -> XtreamAuthResponse {
        XtreamAuthResponse(
            userInfo: XtreamUserInfo(
                username: server.username,
                status: "Active",
                expDate: nil,
                activeCons: FlexibleString("0"),
                maxConnections: FlexibleString("2")
            ),
            serverInfo: nil
        )
    }

    func fetchLiveCategories(server: XtreamServer, password: String) async throws -> [LiveCategory] {
        [
            LiveCategory(id: "1", name: "Deportes"),
            LiveCategory(id: "2", name: "Noticias")
        ]
    }

    func fetchLiveChannels(server: XtreamServer, password: String, categoryID: String?) async throws -> [LiveChannel] {
        [
            LiveChannel(streamID: 101, number: 1, name: "Estadio 1", categoryID: "1"),
            LiveChannel(streamID: 102, number: 2, name: "24h", categoryID: "2")
        ]
    }

    func fetchShortEPG(server: XtreamServer, password: String, streamID: Int, limit: Int) async throws -> [EPGProgram] {
        []
    }
}
