import Foundation

enum AnimeSource: String, Codable, Hashable {
    case aniList
    case tmdb
}

struct Anime: Identifiable, Codable, Hashable {
    let source: AnimeSource
    let sourceID: Int
    var title: String
    var originalTitle: String?
    var synopsis: String?
    var posterURL: URL?
    var bannerURL: URL?
    var episodeCount: Int?
    var score: Double?
    var year: Int?
    var genres: [String]

    var id: String { "\(source.rawValue):\(sourceID)" }
    var repositoryID: String { String(sourceID) }

    var displayTitle: String {
        title.isEmpty ? (originalTitle ?? "Anime sin título") : title
    }
}
