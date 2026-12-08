import Foundation

public struct CachedEPGEntry: Codable, Sendable {
    public let programs: [EPGProgram]
    public let fetchedAt: Date

    public init(programs: [EPGProgram], fetchedAt: Date = .now) {
        self.programs = programs
        self.fetchedAt = fetchedAt
    }

    public func isExpired(ttl: TimeInterval, relativeTo now: Date = .now) -> Bool {
        now.timeIntervalSince(fetchedAt) >= ttl
    }
}

public protocol EPGCaching: Sendable {
    func loadEntry(for streamID: Int) async -> CachedEPGEntry?
    func saveEntry(_ entry: CachedEPGEntry, for streamID: Int) async
    func clearAll() async
}

public actor DiskEPGCache: EPGCaching {
    private let fileURL: URL
    private var memoryCache: [Int: CachedEPGEntry] = [:]
    private var isLoaded = false

    public init(directory: URL? = nil) {
        let baseDir = directory ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.fileURL = baseDir.appendingPathComponent("estadio-epg-cache.json")
    }

    public func loadEntry(for streamID: Int) async -> CachedEPGEntry? {
        loadFromDiskIfNeeded()
        return memoryCache[streamID]
    }

    public func saveEntry(_ entry: CachedEPGEntry, for streamID: Int) async {
        loadFromDiskIfNeeded()
        memoryCache[streamID] = entry
        persistToDisk()
    }

    public func clearAll() async {
        memoryCache = [:]
        isLoaded = true
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func loadFromDiskIfNeeded() {
        guard !isLoaded else { return }
        isLoaded = true
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([Int: CachedEPGEntry].self, from: data) else {
            return
        }
        memoryCache = decoded
    }

    private func persistToDisk() {
        guard let data = try? JSONEncoder().encode(memoryCache) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
