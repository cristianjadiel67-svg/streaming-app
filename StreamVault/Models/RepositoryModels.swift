import Foundation

enum RepositoryKind: String, Codable, CaseIterable, Identifiable, Sendable {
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

struct RepositoryStream: Codable, Hashable, Identifiable, Sendable {
    var title: String
    var url: URL
    var quality: String?
    var language: String?
    var subtitleURL: URL?
    var headers: [String: String]? = nil

    var id: String { url.absoluteString }
    var displayLabel: String {
        [title, quality, language].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct RepositoryEpisode: Codable, Hashable, Sendable {
    var animeID: String
    var episode: Int
    var streams: [RepositoryStream]
}

struct RepositoryManifest: Codable, Sendable {
    var streams: [RepositoryEpisode]
}

struct RepositorySource: Codable, Identifiable, Sendable {
    var id: UUID
    var name: String
    var kind: RepositoryKind
    var url: URL?
    var manifest: RepositoryManifest?
    var season: Int?
    var supportsStreams: Bool?

    init(
        id: UUID = UUID(),
        name: String,
        kind: RepositoryKind,
        url: URL? = nil,
        manifest: RepositoryManifest? = nil,
        season: Int? = nil,
        supportsStreams: Bool? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.url = url
        self.manifest = manifest
        self.season = season
        self.supportsStreams = supportsStreams
    }
}

struct StremioStreamResponse: Decodable {
    var streams: [StremioStream]?
}

struct RepositoryLookupResult {
    var streams: [RepositoryStream]
    var warnings: [String]
}

struct StremioStream: Decodable {
    var name: String?
    var title: String?
    var description: String?
    var url: String?
    var externalUrl: String?
    var infoHash: String?
    var behaviorHints: StremioBehaviorHints?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try? container.decode(String.self, forKey: .name)
        title = try? container.decode(String.self, forKey: .title)
        description = try? container.decode(String.self, forKey: .description)
        url = try? container.decode(String.self, forKey: .url)
        externalUrl = try? container.decode(String.self, forKey: .externalUrl)
        infoHash = try? container.decode(String.self, forKey: .infoHash)
        behaviorHints = try? container.decode(StremioBehaviorHints.self, forKey: .behaviorHints)
    }

    var repositoryStream: RepositoryStream? {
        let candidate = [url, externalUrl]
            .compactMap { $0 }
            .compactMap(URL.init(string:))
            .first { ["http", "https"].contains($0.scheme?.lowercased() ?? "") }
        guard let url = candidate else { return nil }
        let label = title ?? name ?? "Servidor Stremio"
        let details = description ?? ""
        return RepositoryStream(
            title: label,
            url: url,
            quality: details.isEmpty ? nil : details,
            language: nil,
            headers: behaviorHints?.proxyHeaders?.request
        )
    }

    private enum CodingKeys: String, CodingKey {
        case name
        case title
        case description
        case url
        case externalUrl
        case infoHash
        case behaviorHints
    }
}

struct StremioBehaviorHints: Decodable {
    var proxyHeaders: StremioProxyHeaders?
}

struct StremioProxyHeaders: Decodable {
    var request: [String: String]?
}

struct StremioAddonManifest: Decodable {
    var name: String?
    var resources: [StremioResource]?
}

struct StremioResource: Decodable {
    var name: String

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let string = try? value.decode(String.self) {
            name = string
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
    }

    private enum CodingKeys: String, CodingKey {
        case name
    }
}
