import Foundation
import Observation

@MainActor
@Observable
public final class LibraryStore {
    public private(set) var servers: [XtreamServer] = []
    public var activeServerID: UUID?
    public private(set) var categories: [LiveCategory] = []
    public private(set) var channels: [LiveChannel] = []
    public private(set) var epgByStreamID: [Int: [EPGProgram]] = [:]
    public private(set) var orderedFavoriteIDs: [Int] = []
    public var favoriteStreamIDs: Set<Int> { Set(orderedFavoriteIDs) }
    public private(set) var recentStreamIDs: [Int] = []
    public private(set) var hiddenCategoryIDs: Set<String> = []
    public private(set) var backupStreamIDsByChannel: [Int: [Int]] = [:]
    public private(set) var momentBookmarks: [MomentBookmark] = []
    public private(set) var accountInfo: XtreamUserInfo?
    public var bufferProfile: BufferProfile = .maximumStability {
        didSet { persistLocalState() }
    }
    public var requireAuthForSettings: Bool = false {
        didSet { persistLocalState() }
    }
    public var isAntiSpoilerEnabled: Bool = false {
        didSet { persistLocalState() }
    }
    public private(set) var isLoading = false
    public var lastError: String?

    private let client: any XtreamServicing
    private let credentials: any CredentialStoring
    private let epgCache: any EPGCaching
    private let defaults: UserDefaults
    private let epgTTL: TimeInterval = 25 * 60
    private var isLoadingLocalState = false

    private enum Keys {
        static let servers = "estadio.servers"
        static let activeServerID = "estadio.activeServerID"
        static let favorites = "estadio.favorites"
        static let recents = "estadio.recents"
        static let hiddenCategories = "estadio.hiddenCategories"
        static let bufferProfile = "estadio.bufferProfile"
        static let requireAuthForSettings = "estadio.requireAuthForSettings"
        static let backupChannels = "estadio.backupChannels"
        static let antiSpoiler = "estadio.antiSpoiler"
        static let moments = "estadio.moments"
    }

    public init(
        client: any XtreamServicing = XtreamClient(),
        credentials: any CredentialStoring = KeychainStore(),
        epgCache: any EPGCaching = DiskEPGCache(),
        defaults: UserDefaults = .standard
    ) {
        self.client = client
        self.credentials = credentials
        self.epgCache = epgCache
        self.defaults = defaults
        loadLocalState()
    }

    public var activeServer: XtreamServer? {
        guard let activeServerID else { return servers.first }
        return servers.first(where: { $0.id == activeServerID }) ?? servers.first
    }

    public var visibleCategories: [LiveCategory] {
        categories.filter { !hiddenCategoryIDs.contains($0.id) }
    }

    public var visibleChannels: [LiveChannel] {
        channels.filter { !hiddenCategoryIDs.contains($0.categoryID) }
    }

    public var favoriteChannels: [LiveChannel] {
        orderedFavoriteIDs.compactMap { id in
            visibleChannels.first(where: { $0.streamID == id })
        }
    }

    public var recentChannels: [LiveChannel] {
        recentStreamIDs.compactMap { id in
            visibleChannels.first(where: { $0.streamID == id })
        }
    }

    /// Devuelve el penúltimo canal visto distinto al actual para alternar con 1 toque.
    public func previousChannel(excluding currentStreamID: Int) -> LiveChannel? {
        guard let previousID = recentStreamIDs.first(where: { $0 != currentStreamID }) else {
            return nil
        }
        return visibleChannels.first(where: { $0.streamID == previousID })
    }

    // MARK: - Servidores

    public func addOrUpdateServer(_ server: XtreamServer, password: String) throws {
        try credentials.savePassword(password, forServerID: server.id)
        if let index = servers.firstIndex(where: { $0.id == server.id }) {
            servers[index] = server
        } else {
            servers.append(server)
        }
        if activeServerID == nil {
            activeServerID = server.id
        }
        persistLocalState()
    }

    public func removeServer(id: UUID) throws {
        try credentials.deletePassword(forServerID: id)
        servers.removeAll { $0.id == id }
        if activeServerID == id {
            activeServerID = servers.first?.id
            categories = []
            channels = []
            epgByStreamID = [:]
            accountInfo = nil
        }
        persistLocalState()
    }

    public func selectServer(id: UUID) {
        activeServerID = id
        persistLocalState()
    }

    public func password(for server: XtreamServer) -> String? {
        try? credentials.loadPassword(forServerID: server.id)
    }

    // MARK: - Sincronización Live TV & EPG

    public func refreshActiveServer(passwordOverride: String? = nil) async {
        guard let server = activeServer else { return }
        guard let password = passwordOverride ?? (try? credentials.loadPassword(forServerID: server.id)) else {
            lastError = "Falta la contraseña del servidor seleccionado."
            return
        }

        isLoading = true
        lastError = nil
        defer { isLoading = false }

        do {
            async let authTask = client.authenticate(server: server, password: password)
            async let categoriesTask = client.fetchLiveCategories(server: server, password: password)
            async let channelsTask = client.fetchLiveChannels(server: server, password: password, categoryID: nil)

            let (auth, fetchedCategories, fetchedChannels) = try await (authTask, categoriesTask, channelsTask)
            accountInfo = auth.userInfo
            categories = fetchedCategories
            channels = fetchedChannels
        } catch {
            lastError = error.localizedDescription
        }
    }

    public func loadShortEPG(for streamID: Int, forceRefresh: Bool = false, passwordOverride: String? = nil) async {
        if !forceRefresh, let cached = await epgCache.loadEntry(for: streamID), !cached.isExpired(ttl: epgTTL) {
            epgByStreamID[streamID] = cached.programs
            return
        }
        guard let server = activeServer,
              let password = passwordOverride ?? (try? credentials.loadPassword(forServerID: server.id)) else {
            return
        }
        if let programs = try? await client.fetchShortEPG(server: server, password: password, streamID: streamID, limit: 6) {
            epgByStreamID[streamID] = programs
            await epgCache.saveEntry(CachedEPGEntry(programs: programs), for: streamID)
            syncWidgetSnapshot()
        }
    }

    public func currentProgram(for streamID: Int, at date: Date = .now) -> EPGProgram? {
        guard !isAntiSpoilerEnabled else { return nil }
        return epgByStreamID[streamID]?.first { $0.isLive(at: date) }
    }

    public func displayProgramTitle(for streamID: Int, at date: Date = .now) -> String? {
        if isAntiSpoilerEnabled {
            return "Modo Anti-Spoiler activo"
        }
        return currentProgram(for: streamID, at: date)?.title
    }

    public func addMomentBookmark(channel: LiveChannel, programTitle: String?) {
        let item = MomentBookmark(
            streamID: channel.streamID,
            channelName: channel.name,
            programTitle: isAntiSpoilerEnabled ? nil : programTitle
        )
        momentBookmarks.insert(item, at: 0)
        if momentBookmarks.count > 50 {
            momentBookmarks = Array(momentBookmarks.prefix(50))
        }
        persistLocalState()
    }

    public func removeMomentBookmark(id: UUID) {
        momentBookmarks.removeAll { $0.id == id }
        persistLocalState()
    }

    // MARK: - Favoritos, Recientes y Categorías ocultas

    public func toggleFavorite(streamID: Int) {
        if let index = orderedFavoriteIDs.firstIndex(of: streamID) {
            orderedFavoriteIDs.remove(at: index)
        } else {
            orderedFavoriteIDs.append(streamID)
        }
        persistLocalState()
    }

    public func moveFavorites(from source: IndexSet, to destination: Int) {
        var current = favoriteChannels.map(\.streamID)
        let moving = source.sorted().map { current[$0] }
        let adjustedDest = destination - source.filter { $0 < destination }.count
        for index in source.sorted(by: >) {
            current.remove(at: index)
        }
        current.insert(contentsOf: moving, at: min(max(adjustedDest, 0), current.count))
        let hiddenFavs = orderedFavoriteIDs.filter { !current.contains($0) }
        orderedFavoriteIDs = current + hiddenFavs
        persistLocalState()
    }

    public func markAsWatched(streamID: Int) {
        recentStreamIDs.removeAll { $0 == streamID }
        recentStreamIDs.insert(streamID, at: 0)
        if recentStreamIDs.count > 20 {
            recentStreamIDs = Array(recentStreamIDs.prefix(20))
        }
        persistLocalState()
    }

    /// Devuelve los canales espejo configurados manualmente o sugeridos por similitud de nombre.
    public func backupChannels(for channel: LiveChannel) -> [LiveChannel] {
        if let manualIDs = backupStreamIDsByChannel[channel.streamID], !manualIDs.isEmpty {
            return manualIDs.compactMap { id in
                visibleChannels.first(where: { $0.streamID == id && $0.streamID != channel.streamID })
            }
        }
        return suggestedBackupChannels(for: channel)
    }

    public func setBackupChannels(_ ids: [Int], for streamID: Int) {
        let filtered = ids.filter { $0 != streamID }
        if filtered.isEmpty {
            backupStreamIDsByChannel.removeValue(forKey: streamID)
        } else {
            backupStreamIDsByChannel[streamID] = filtered
        }
        persistLocalState()
    }

    public func suggestedBackupChannels(for channel: LiveChannel) -> [LiveChannel] {
        let baseTokens = normalizedTokens(from: channel.name)
        guard !baseTokens.isEmpty else { return [] }
        return visibleChannels.filter { candidate in
            guard candidate.streamID != channel.streamID else { return false }
            let candidateTokens = normalizedTokens(from: candidate.name)
            return baseTokens.isSubset(of: candidateTokens) || candidateTokens.isSubset(of: baseTokens)
        }
        .prefix(3)
        .map { $0 }
    }

    private func normalizedTokens(from name: String) -> Set<String> {
        let ignored: Set<String> = ["hd", "fhd", "4k", "uhd", "sd", "tv", "1", "2", "3", "4", "5", "6", "backup"]
        let parts = name.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count > 1 && !ignored.contains($0) }
        return Set(parts)
    }

    public func toggleCategoryVisibility(categoryID: String) {
        if hiddenCategoryIDs.contains(categoryID) {
            hiddenCategoryIDs.remove(categoryID)
        } else {
            hiddenCategoryIDs.insert(categoryID)
        }
        persistLocalState()
    }

    public func clearEPGCache() async {
        epgByStreamID = [:]
        await epgCache.clearAll()
    }

    public func resetAllLocalData() async {
        for server in servers {
            try? credentials.deletePassword(forServerID: server.id)
        }
        servers = []
        activeServerID = nil
        categories = []
        channels = []
        epgByStreamID = [:]
        orderedFavoriteIDs = []
        recentStreamIDs = []
        hiddenCategoryIDs = []
        backupStreamIDsByChannel = [:]
        momentBookmarks = []
        accountInfo = nil
        lastError = nil
        await epgCache.clearAll()
        persistLocalState()
    }

    // MARK: - Persistencia

    private var serversFileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("estadio-servers.json")
    }

    private func loadLocalState() {
        isLoadingLocalState = true
        defer { isLoadingLocalState = false }
        if let data = try? Data(contentsOf: serversFileURL),
           let decoded = try? JSONDecoder().decode([XtreamServer].self, from: data) {
            servers = decoded
        } else if let legacyData = defaults.data(forKey: Keys.servers),
                  let decoded = try? JSONDecoder().decode([XtreamServer].self, from: legacyData) {
            servers = decoded
            defaults.removeObject(forKey: Keys.servers)
            persistServersFile()
        }
        if let rawID = defaults.string(forKey: Keys.activeServerID),
           let uuid = UUID(uuidString: rawID) {
            activeServerID = uuid
        }
        if let favArray = defaults.array(forKey: Keys.favorites) as? [Int] {
            orderedFavoriteIDs = favArray
        }
        if let recArray = defaults.array(forKey: Keys.recents) as? [Int] {
            recentStreamIDs = recArray
        }
        if let hiddenArray = defaults.array(forKey: Keys.hiddenCategories) as? [String] {
            hiddenCategoryIDs = Set(hiddenArray)
        }
        if let rawProfile = defaults.string(forKey: Keys.bufferProfile),
           let profile = BufferProfile(rawValue: rawProfile) {
            bufferProfile = profile
        }
        requireAuthForSettings = defaults.bool(forKey: Keys.requireAuthForSettings)
        isAntiSpoilerEnabled = defaults.bool(forKey: Keys.antiSpoiler)
        if let rawBackups = defaults.data(forKey: Keys.backupChannels),
           let decoded = try? JSONDecoder().decode([Int: [Int]].self, from: rawBackups) {
            backupStreamIDsByChannel = decoded
        }
        if let rawMoments = defaults.data(forKey: Keys.moments),
           let decodedMoments = try? JSONDecoder().decode([MomentBookmark].self, from: rawMoments) {
            momentBookmarks = decodedMoments
        }
        syncWidgetSnapshot()
    }

    private func persistServersFile() {
        guard let data = try? JSONEncoder().encode(servers) else { return }
        #if os(iOS) || os(tvOS)
        try? data.write(to: serversFileURL, options: [.atomic, .completeFileProtection])
        #else
        try? data.write(to: serversFileURL, options: [.atomic])
        #endif
        var url = serversFileURL
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }

    private func persistLocalState() {
        guard !isLoadingLocalState else { return }
        persistServersFile()
        defaults.set(activeServerID?.uuidString, forKey: Keys.activeServerID)
        defaults.set(orderedFavoriteIDs, forKey: Keys.favorites)
        defaults.set(recentStreamIDs, forKey: Keys.recents)
        defaults.set(Array(hiddenCategoryIDs), forKey: Keys.hiddenCategories)
        defaults.set(bufferProfile.rawValue, forKey: Keys.bufferProfile)
        defaults.set(requireAuthForSettings, forKey: Keys.requireAuthForSettings)
        defaults.set(isAntiSpoilerEnabled, forKey: Keys.antiSpoiler)
        if let encodedBackups = try? JSONEncoder().encode(backupStreamIDsByChannel) {
            defaults.set(encodedBackups, forKey: Keys.backupChannels)
        }
        if let encodedMoments = try? JSONEncoder().encode(momentBookmarks) {
            defaults.set(encodedMoments, forKey: Keys.moments)
        }
        syncWidgetSnapshot()
    }

    private func syncWidgetSnapshot() {
        let items = favoriteChannels.prefix(4).map { channel in
            let current = currentProgram(for: channel.streamID)
            return WidgetChannelSnapshot(
                streamID: channel.streamID,
                name: channel.name,
                programTitle: current?.title,
                programEnd: current?.end
            )
        }
        WidgetSnapshotStore.save(items)
    }
}
