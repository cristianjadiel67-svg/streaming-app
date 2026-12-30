import Foundation

enum RepositoryKind: String, Codable, CaseIterable, Identifiable {
    case manifest
    case stremio

    var id: String { rawValue }

    var label: String {
        switch self {
        case .manifest: "repo.json"
        case .stremio: "Stremio"
        }
    }
}

struct RepositoryStream: Codable, Hashable, Identifiable {
    var title: String
    var url: URL
    var quality: String?
    var language: String?
    var subtitleURL: URL?

    var id: String { url.absoluteString }
    var displayLabel: String {
        [title, quality, language].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct RepositoryEpisode: Codable, Hashable {
    var animeID: String
    var episode: Int
    var streams: [RepositoryStream]
}

struct RepositoryManifest: Codable {
    var streams: [RepositoryEpisode]
}

struct RepositorySource: Codable, Identifiable {
    var id: UUID
    var name: String
    var kind: RepositoryKind
    var url: URL?
    var manifest: RepositoryManifest?
    var season: Int?

    init(
        id: UUID = UUID(),
        name: String,
        kind: RepositoryKind,
        url: URL? = nil,
        manifest: RepositoryManifest? = nil,
        season: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.url = url
        self.manifest = manifest
        self.season = season
    }
}

struct StremioStreamResponse: Decodable {
    var streams: [StremioStream]
}

struct RepositoryLookupResult {
    var streams: [RepositoryStream]
    var warnings: [String]
}

struct StremioStream: Decodable {
    var name: String?
    var title: String?
    var url: URL?
    var description: String?

    var repositoryStream: RepositoryStream? {
        guard let url else { return nil }
        let label = title ?? name ?? "Servidor Stremio"
        let details = description ?? ""
        return RepositoryStream(
            title: label,
            url: url,
            quality: details.isEmpty ? nil : details,
            language: nil
        )
    }
}
