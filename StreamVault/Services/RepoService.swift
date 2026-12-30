import Foundation
import Combine

@MainActor
final class RepoService: ObservableObject {
    static let shared = RepoService()

    @Published private(set) var sources: [RepositorySource] = []

    private let storageKey = "streamvault.repositories"

    private init() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([RepositorySource].self, from: data) {
            sources = decoded
        }

        if !sources.contains(where: {
            $0.kind == .stremio && Self.normalizedBaseURL($0.url) == Self.defaultWebStreamrURL
        }) {
            sources.append(RepositorySource(
                name: "WebStreamr",
                kind: .stremio,
                url: Self.defaultWebStreamrURL,
                supportsStreams: nil
            ))
            persist()
        }
    }

    func addRemoteSource(
        name: String,
        url: URL,
        kind: RepositoryKind,
        season: Int? = nil
    ) async throws {
        guard ["https", "http"].contains(url.scheme?.lowercased() ?? "") else {
            throw RepositoryError.invalidURL
        }
        guard kind != .stremio || (season.map { $0 > 0 } ?? true) else {
            throw RepositoryError.invalidSeason
        }

        guard let normalizedURL = Self.normalizedBaseURL(url) else {
            throw RepositoryError.invalidURL
        }
        var supportsStreams: Bool?
        var manifestName: String?
        if kind == .stremio {
            let manifest = try await Self.fetchAddonManifest(at: normalizedURL)
            supportsStreams = manifest.resources?.contains { $0.name == "stream" } ?? false
            manifestName = manifest.name
        }

        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = RepositorySource(
            name: trimmedName.isEmpty
                ? (manifestName.flatMap { $0.isEmpty ? nil : $0 } ?? normalizedURL.host ?? kind.label)
                : trimmedName,
            kind: kind,
            url: kind == .stremio ? normalizedURL : url,
            season: season,
            supportsStreams: supportsStreams
        )
        sources.append(source)
        persist()
    }

    func importManifest(data: Data, name: String) throws {
        let manifest = try JSONDecoder().decode(RepositoryManifest.self, from: data)
        try Self.validate(manifest)
        sources.append(RepositorySource(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Repositorio local"
                : name,
            kind: .manifest,
            manifest: manifest
        ))
        persist()
    }

    func remove(_ source: RepositorySource) {
        sources.removeAll { $0.id == source.id }
        persist()
    }

    func availableEpisodes(for anime: Anime) -> [Int] {
        let entries = sources
            .filter { $0.kind == .manifest }
            .compactMap(\.manifest)
            .flatMap(\.streams)
            .filter { Self.matches($0.animeID, anime: anime) }
        return Array(Set(entries.map(\.episode))).sorted()
    }

    func streams(for anime: Anime, episode: Int) async -> RepositoryLookupResult {
        var requestedStremioID: String?
        var couldNotResolveStremioID = false
        if sources.contains(where: { $0.kind == .stremio && $0.supportsStreams != false }) {
            switch anime.source {
            case .tmdb:
                requestedStremioID = try? await TMDBService.shared.imdbID(for: anime)
            case .aniList:
                requestedStremioID = anime.stremioID
            }
            couldNotResolveStremioID = requestedStremioID == nil
        }

        var streams: [RepositoryStream] = []
        var warnings = couldNotResolveStremioID ? ["Sin enlaces disponibles en este servidor"] : []
        let sourceSnapshot = sources
        let lookupID = requestedStremioID

        await withTaskGroup(of: SourceLookup.self) { group in
            for source in sourceSnapshot {
                group.addTask {
                    await Self.lookup(
                        source: source,
                        anime: anime,
                        episode: episode,
                        stremioID: lookupID
                    )
                }
            }

            for await result in group {
                streams += result.streams
                if result.couldNotDecodeResponse {
                    warnings.append("Sin enlaces disponibles en este servidor")
                }
                if let supportsStreams = result.supportsStreams,
                   let index = sources.firstIndex(where: { $0.id == result.sourceID }) {
                    sources[index].supportsStreams = supportsStreams
                    persist()
                }
            }
        }

        let uniqueStreams = Dictionary(streams.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            .values
            .sorted {
                let firstPreferred = Self.isLatinAmericanSpanish($0.language)
                let secondPreferred = Self.isLatinAmericanSpanish($1.language)
                if firstPreferred != secondPreferred { return firstPreferred }
                return $0.displayLabel.localizedCaseInsensitiveCompare($1.displayLabel) == .orderedAscending
            }
        return RepositoryLookupResult(streams: Array(uniqueStreams), warnings: Array(Set(warnings)))
    }

    private static let defaultWebStreamrURL = URL(string: "https://hayd.uk")!

    private nonisolated static func isLatinAmericanSpanish(_ language: String?) -> Bool {
        guard let language = language?.lowercased() else { return false }
        return ["es-419", "es-mx", "latam", "latino"].contains { language.contains($0) }
    }

    private nonisolated static func matches(_ repositoryID: String, anime: Anime) -> Bool {
        repositoryID == anime.repositoryID
            || repositoryID == anime.id
            || repositoryID == "\(anime.source.rawValue):\(anime.sourceID)"
    }

    private nonisolated static func lookup(
        source: RepositorySource,
        anime: Anime,
        episode: Int,
        stremioID: String?
    ) async -> SourceLookup {
        switch source.kind {
        case .manifest:
            do {
                let manifest: RepositoryManifest
                if let embedded = source.manifest {
                    manifest = embedded
                } else if let url = source.url {
                    let data = try await fetch(url)
                    manifest = try JSONDecoder().decode(RepositoryManifest.self, from: data)
                    try validate(manifest)
                } else {
                    return SourceLookup(sourceID: source.id)
                }
                let streams = manifest.streams
                    .filter { matches($0.animeID, anime: anime) && $0.episode == episode }
                    .flatMap(\.streams)
                return SourceLookup(sourceID: source.id, streams: streams)
            } catch {
                return SourceLookup(sourceID: source.id)
            }
        case .stremio:
            guard source.supportsStreams != false, let baseURL = source.url, let stremioID else {
                return SourceLookup(sourceID: source.id)
            }
            do {
                var supportsStreams = source.supportsStreams
                if supportsStreams == nil {
                    let manifest = try await fetchAddonManifest(at: baseURL)
                    supportsStreams = manifest.resources?.contains { $0.name == "stream" } ?? false
                    guard supportsStreams == true else {
                        return SourceLookup(sourceID: source.id, supportsStreams: false)
                    }
                }

                let url = try stremioURL(
                    baseURL: baseURL,
                    anime: anime,
                    stremioID: stremioID,
                    season: source.season ?? 1,
                    episode: episode
                )
                let data = try await fetch(url)
                do {
                    let response = try JSONDecoder().decode(StremioStreamResponse.self, from: data)
                    return SourceLookup(
                        sourceID: source.id,
                        streams: (response.streams ?? []).compactMap(\.repositoryStream),
                        supportsStreams: supportsStreams
                    )
                } catch {
                    return SourceLookup(
                        sourceID: source.id,
                        supportsStreams: supportsStreams,
                        couldNotDecodeResponse: true
                    )
                }
            } catch {
                return SourceLookup(sourceID: source.id)
            }
        }
    }

    private nonisolated static func stremioURL(
        baseURL: URL,
        anime: Anime,
        stremioID: String,
        season: Int,
        episode: Int
    ) throws -> URL {
        guard let normalizedURL = normalizedBaseURL(baseURL),
              var components = URLComponents(url: normalizedURL, resolvingAgainstBaseURL: false) else {
            throw RepositoryError.invalidURL
        }
        let basePath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let prefix = basePath.isEmpty ? "" : "/\(basePath)"
        let streamPath = anime.mediaType == .movie
            ? "movie/\(stremioID)"
            : "series/\(stremioID):\(season):\(episode)"
        components.path = "\(prefix)/stream/\(streamPath).json"
        guard let url = components.url else { throw RepositoryError.invalidURL }
        return url
    }

    private nonisolated static func normalizedBaseURL(_ url: URL?) -> URL? {
        guard let url, var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        var path = components.path
        while path.count > 1, path.hasSuffix("/") {
            path.removeLast()
        }
        if path.lowercased().hasSuffix("/manifest.json") {
            path.removeLast("/manifest.json".count)
        } else if path.lowercased().hasSuffix("manifest.json") {
            path.removeLast("manifest.json".count)
        }
        while path.count > 1, path.hasSuffix("/") {
            path.removeLast()
        }
        components.path = path
        return components.url
    }

    private nonisolated static func fetchAddonManifest(at baseURL: URL) async throws -> StremioAddonManifest {
        guard let normalizedURL = normalizedBaseURL(baseURL),
              var components = URLComponents(url: normalizedURL, resolvingAgainstBaseURL: false) else {
            throw RepositoryError.invalidURL
        }
        let basePath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        components.path = basePath.isEmpty ? "/manifest.json" : "/\(basePath)/manifest.json"
        guard let url = components.url else { throw RepositoryError.invalidURL }
        let data = try await fetch(url)
        return try JSONDecoder().decode(StremioAddonManifest.self, from: data)
    }

    private nonisolated static func fetch(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 35
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        return try await HTTPClient.shared.data(for: request)
    }

    private nonisolated static func validate(_ manifest: RepositoryManifest) throws {
        guard !manifest.streams.isEmpty else { throw RepositoryError.emptyManifest }
        for episode in manifest.streams {
            guard !episode.animeID.isEmpty, episode.episode > 0 else {
                throw RepositoryError.invalidManifestEntry
            }
            for stream in episode.streams {
                guard ["http", "https"].contains(stream.url.scheme?.lowercased() ?? ""),
                      ["m3u8", "mp4"].contains(stream.url.pathExtension.lowercased()) else {
                    throw RepositoryError.unsupportedStreamURL(stream.url.absoluteString)
                }
            }
        }
    }

    private func persist() {
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(sources), forKey: storageKey)
        } catch {
            assertionFailure("No se pudieron guardar los repositorios: \(error.localizedDescription)")
        }
    }
}

private struct SourceLookup: Sendable {
    var sourceID: UUID
    var streams: [RepositoryStream] = []
    var supportsStreams: Bool?
    var couldNotDecodeResponse = false
}

enum RepositoryError: LocalizedError {
    case invalidURL
    case missingSourceURL
    case emptyManifest
    case invalidManifestEntry
    case invalidSeason
    case unsupportedStreamURL(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            "La URL debe usar HTTP o HTTPS."
        case .missingSourceURL:
            "El repositorio no tiene una URL configurada."
        case .emptyManifest:
            "El archivo no contiene episodios."
        case .invalidManifestEntry:
            "Cada episodio necesita un id de anime y un número mayor que cero."
        case .invalidSeason:
            "La temporada debe ser un número mayor que cero."
        case let .unsupportedStreamURL(url):
            "El stream debe ser HTTP/HTTPS y terminar en .m3u8 o .mp4: \(url)"
        }
    }
}
