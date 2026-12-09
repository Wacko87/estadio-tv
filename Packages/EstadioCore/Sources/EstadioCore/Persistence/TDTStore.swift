import Foundation
import Observation

@MainActor
@Observable
public final class TDTStore {
    public private(set) var tvChannels: [TDTChannel] = []
    public private(set) var radioChannels: [TDTChannel] = []
    public private(set) var epgByID: [String: [EPGProgram]] = [:]
    public private(set) var isLoading = false
    public var lastError: String?

    private let client: any TDTChannelsServicing

    public init(client: any TDTChannelsServicing = TDTChannelsClient()) {
        self.client = client
    }

    public var tvAmbits: [String] {
        var seen = Set<String>()
        return tvChannels.compactMap { ch in
            seen.insert(ch.ambit).inserted ? ch.ambit : nil
        }
    }

    public var radioAmbits: [String] {
        var seen = Set<String>()
        return radioChannels.compactMap { ch in
            seen.insert(ch.ambit).inserted ? ch.ambit : nil
        }
    }

    public var sportsRadios: [TDTChannel] {
        let keywords = ["marca", "ser", "cope", "onda cero", "rac1", "catalunya", "esradio", "rne"]
        let filtered = radioChannels.filter { ch in
            let lower = ch.name.lowercased()
            return keywords.contains { lower.contains($0) }
        }
        return filtered.isEmpty ? Array(radioChannels.prefix(15)) : filtered
    }

    public func loadIfNeeded(forceRefresh: Bool = false) async {
        isLoading = true
        lastError = nil
        defer { isLoading = false }

        do {
            let payload = try await client.fetchAll(forceRefresh: forceRefresh)
            if tvChannels.isEmpty || payload.updatedFromRemote || forceRefresh {
                tvChannels = payload.tvChannels
                radioChannels = payload.radioChannels
                epgByID = payload.epgByID
            }
        } catch {
            if tvChannels.isEmpty {
                lastError = error.localizedDescription
            }
        }
    }

    public func currentProgram(for channel: TDTChannel, at date: Date = .now) -> EPGProgram? {
        guard let epgID = channel.epgID else { return nil }
        return epgByID[epgID]?.first { $0.isLive(at: date) }
    }
}
