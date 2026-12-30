import Foundation

enum AnimeSource: String, Codable, Hashable, Sendable {
    case aniList
    case tmdb
}

enum AnimeMediaType: String, Codable, Hashable, Sendable {
    case anime
    case movie
    case series
}

struct Anime: Identifiable, Codable, Hashable, Sendable {
    let source: AnimeSource
    let sourceID: Int
    var mediaType: AnimeMediaType = .anime
    var stremioID: String? = nil
    var title: String
    var originalTitle: String?
    var synopsis: String?
    var posterURL: URL?
    var bannerURL: URL?
    var episodeCount: Int?
    var score: Double?
    var year: Int?
    var genres: [String]

    var id: String { "\(source.rawValue):\(mediaType.rawValue):\(sourceID)" }
    var repositoryID: String { String(sourceID) }

    var displayTitle: String {
        let localizedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !localizedTitle.isEmpty { return localizedTitle }
        let fallbackTitle = originalTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return fallbackTitle.isEmpty ? "Título no disponible" : fallbackTitle
    }
}
