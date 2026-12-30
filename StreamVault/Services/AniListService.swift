import Foundation

@MainActor
final class AniListService {
    static let shared = AniListService()

    private let endpoint = URL(string: "https://graphql.anilist.co")!
    private var responseCache: [String: Data] = [:]
    private let cacheDuration: TimeInterval = 15 * 60
    private var cacheDates: [String: Date] = [:]

    private init() {}

    func trending() async throws -> [Anime] {
        try await fetchList(
            key: "trending",
            query: Self.listQuery,
            variables: ["sort": ["TRENDING_DESC"]]
        )
    }

    func popular() async throws -> [Anime] {
        try await fetchList(
            key: "popular",
            query: Self.listQuery,
            variables: ["sort": ["POPULARITY_DESC"]]
        )
    }

    func search(_ term: String) async throws -> [Anime] {
        try await fetchList(
            key: "search:\(term.lowercased())",
            query: Self.searchQuery,
            variables: ["search": term, "sort": ["SEARCH_MATCH"]]
        )
    }

    func details(for anime: Anime) async throws -> Anime {
        guard anime.source == .aniList else { return anime }
        let key = "details:\(anime.sourceID)"
        if let cached = cachedData(for: key) {
            return try decode(AniListDetailResponse.self, from: cached).data.media.anime
        }

        let data = try await request(query: Self.detailQuery, variables: ["id": anime.sourceID])
        store(data, for: key)
        return try decode(AniListDetailResponse.self, from: data).data.media.anime
    }

    private func fetchList(
        key: String,
        query: String,
        variables: [String: Any]
    ) async throws -> [Anime] {
        if let cached = cachedData(for: key) {
            return try decode(AniListListResponse.self, from: cached).data.page.media.map(\.anime)
        }
        let data = try await request(query: query, variables: variables)
        store(data, for: key)
        return try decode(AniListListResponse.self, from: data).data.page.media.map(\.anime)
    }

    private func request(query: String, variables: [String: Any]) async throws -> Data {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "query": query,
            "variables": variables
        ])
        return try await HTTPClient.shared.data(for: request)
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try JSONDecoder().decode(type, from: data)
    }

    private func cachedData(for key: String) -> Data? {
        guard let date = cacheDates[key],
              Date().timeIntervalSince(date) < cacheDuration else {
            responseCache.removeValue(forKey: key)
            cacheDates.removeValue(forKey: key)
            return nil
        }
        return responseCache[key]
    }

    private func store(_ data: Data, for key: String) {
        responseCache[key] = data
        cacheDates[key] = Date()
    }

    private static let listQuery = """
    query ($sort: [MediaSort]) {
      Page(page: 1, perPage: 24) {
        media(type: ANIME, sort: $sort, isAdult: false) {
          id
          title { romaji english native }
          coverImage { large }
          bannerImage
          description(asHtml: false)
          episodes
          averageScore
          seasonYear
          genres
        }
      }
    }
    """

    private static let searchQuery = """
    query ($search: String, $sort: [MediaSort]) {
      Page(page: 1, perPage: 24) {
        media(type: ANIME, search: $search, sort: $sort, isAdult: false) {
          id
          title { romaji english native }
          coverImage { large }
          bannerImage
          description(asHtml: false)
          episodes
          averageScore
          seasonYear
          genres
        }
      }
    }
    """

    private static let detailQuery = """
    query ($id: Int) {
      Media(id: $id, type: ANIME) {
        id
        title { romaji english native }
        coverImage { large }
        bannerImage
        description(asHtml: false)
        episodes
        averageScore
        seasonYear
        genres
        externalLinks { site url }
      }
    }
    """
}

private struct AniListListResponse: Decodable {
    var data: DataContainer

    struct DataContainer: Decodable {
        var page: Page
        enum CodingKeys: String, CodingKey { case page = "Page" }
    }

    struct Page: Decodable { var media: [AniListMedia] }
}

private struct AniListDetailResponse: Decodable {
    var data: DataContainer

    struct DataContainer: Decodable {
        var media: AniListMedia
        enum CodingKeys: String, CodingKey { case media = "Media" }
    }
}

private struct AniListMedia: Decodable {
    var id: Int
    var title: Title
    var coverImage: CoverImage?
    var bannerImage: String?
    var description: String?
    var episodes: Int?
    var averageScore: Double?
    var seasonYear: Int?
    var genres: [String]?
    var externalLinks: [ExternalLink]?

    var anime: Anime {
        Anime(
            source: .aniList,
            sourceID: id,
            stremioID: stremioID,
            title: title.english ?? title.romaji ?? title.native ?? "",
            originalTitle: title.native ?? title.romaji,
            synopsis: description,
            posterURL: coverImage?.large.flatMap(URL.init(string:)),
            bannerURL: bannerImage.flatMap(URL.init(string:)),
            episodeCount: episodes,
            score: averageScore.map { $0 / 10 },
            year: seasonYear,
            genres: genres ?? []
        )
    }

    private var stremioID: String? {
        for link in externalLinks ?? [] {
            guard let url = URL(string: link.url) else { continue }
            if link.site.localizedCaseInsensitiveContains("imdb"),
               let identifier = url.path.split(separator: "/").first(where: { $0.hasPrefix("tt") }) {
                return String(identifier)
            }
        }
        for link in externalLinks ?? [] where link.site.localizedCaseInsensitiveContains("kitsu") {
            guard let url = URL(string: link.url),
                  let identifier = url.path.split(separator: "/").last,
                  Int(identifier) != nil else { continue }
            return "kitsu:\(identifier)"
        }
        return nil
    }

    struct Title: Decodable {
        var romaji: String?
        var english: String?
        var native: String?
    }

    struct CoverImage: Decodable { var large: String? }

    struct ExternalLink: Decodable {
        var site: String
        var url: String
    }
}
