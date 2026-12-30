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
    }

    func addRemoteSource(
        name: String,
        url: URL,
        kind: RepositoryKind,
        season: Int? = nil
    ) throws {
        guard ["https", "http"].contains(url.scheme?.lowercased() ?? "") else {
            throw RepositoryError.invalidURL
        }
        guard kind != .stremio || (season.map { $0 > 0 } ?? true) else {
            throw RepositoryError.invalidSeason
        }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = RepositorySource(
            name: trimmedName.isEmpty ? url.host ?? kind.label : trimmedName,
            kind: kind,
            url: url,
            season: season
        )
        sources.append(source)
        persist()
    }

    func importManifest(data: Data, name: String) throws {
        let manifest = try JSONDecoder().decode(RepositoryManifest.self, from: data)
        try validate(manifest)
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
            .filter { matches($0.animeID, anime: anime) }
        return Array(Set(entries.map(\.episode))).sorted()
    }

    func streams(for anime: Anime, episode: Int) async -> RepositoryLookupResult {
        var streams: [RepositoryStream] = []
        var warnings: [String] = []

        for source in sources {
            do {
                switch source.kind {
                case .manifest:
                    let manifest: RepositoryManifest
                    if let embedded = source.manifest {
                        manifest = embedded
                    } else if let url = source.url {
                        let data = try await fetch(url)
                        manifest = try JSONDecoder().decode(RepositoryManifest.self, from: data)
                        try validate(manifest)
                    } else {
                        throw RepositoryError.missingSourceURL
                    }
                    streams += manifest.streams
                        .filter { matches($0.animeID, anime: anime) && $0.episode == episode }
                        .flatMap(\.streams)
                case .stremio:
                    guard let baseURL = source.url else { throw RepositoryError.missingSourceURL }
                    let data = try await fetch(stremioURL(
                        baseURL: baseURL,
                        anime: anime,
                        season: source.season ?? 1,
                        episode: episode
                    ))
                    let response = try JSONDecoder().decode(StremioStreamResponse.self, from: data)
                    streams += response.streams.compactMap(\.repositoryStream)
                }
            } catch {
                warnings.append("\(source.name): \(error.localizedDescription)")
            }
        }

        let preferredLanguage = ProgressStore.shared.preferredAudioLanguage
        let uniqueStreams = Dictionary(streams.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            .values
            .sorted {
                let firstLanguageRank = Self.languageRank($0.language, preferred: preferredLanguage)
                let secondLanguageRank = Self.languageRank($1.language, preferred: preferredLanguage)
                if firstLanguageRank != secondLanguageRank { return firstLanguageRank < secondLanguageRank }
                let firstQuality = Self.qualityValue($0.quality)
                let secondQuality = Self.qualityValue($1.quality)
                if firstQuality != secondQuality { return firstQuality > secondQuality }
                return $0.displayLabel.localizedCaseInsensitiveCompare($1.displayLabel) == .orderedAscending
            }
        return RepositoryLookupResult(streams: Array(uniqueStreams), warnings: warnings)
    }

    private static func languageRank(_ language: String?, preferred: AudioLanguage) -> Int {
        guard let language = language?.lowercased() else { return 3 }
        switch preferred {
        case .latinAmericanSpanish:
            if ["es-419", "es-mx", "latam", "latino"].contains(where: { language.contains($0) }) { return 0 }
            if ["es-es", "castellano"].contains(where: { language.contains($0) }) { return 1 }
        case .spanish:
            if ["es-es", "castellano"].contains(where: { language.contains($0) }) { return 0 }
            if ["es-419", "es-mx", "latam", "latino"].contains(where: { language.contains($0) }) { return 1 }
        case .subtitled:
            if ["sub", "subtit", "vost"].contains(where: { language.contains($0) }) { return 0 }
        }
        return 2
    }

    private static func qualityValue(_ quality: String?) -> Int {
        guard let quality else { return 0 }
        let digits = quality.filter(\.isNumber)
        return Int(digits) ?? 0
    }

    private func matches(_ repositoryID: String, anime: Anime) -> Bool {
        repositoryID == anime.repositoryID
            || repositoryID == anime.id
            || repositoryID == "\(anime.source.rawValue):\(anime.sourceID)"
    }

    private func stremioURL(
        baseURL: URL,
        anime: Anime,
        season: Int,
        episode: Int
    ) throws -> URL {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw RepositoryError.invalidURL
        }
        let basePath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let prefix = basePath.isEmpty ? "" : "/\(basePath)"
        let streamPath: String
        if anime.mediaType == .movie {
            streamPath = "movie/\(anime.repositoryID)"
        } else {
            streamPath = "series/\(anime.repositoryID):\(season):\(episode)"
        }
        components.path = "\(prefix)/stream/\(streamPath).json"
        guard let url = components.url else { throw RepositoryError.invalidURL }
        return url
    }

    private func fetch(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return try await HTTPClient.shared.data(for: request)
    }

    private func validate(_ manifest: RepositoryManifest) throws {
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
