import Foundation
import Combine

@MainActor
final class TMDBService: ObservableObject {
    static let shared = TMDBService()

    @Published var apiKey: String {
        didSet { UserDefaults.standard.set(apiKey, forKey: Self.apiKeyStorageKey) }
    }
    @Published var language: TMDBLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: Self.languageStorageKey) }
    }

    private let apiRoot = URL(string: "https://api.themoviedb.org/3")!
    private let imageRoot = "https://image.tmdb.org/t/p"
    private var responseCache: [String: (date: Date, data: Data)] = [:]
    private let cacheDuration: TimeInterval = 15 * 60
    private static let apiKeyStorageKey = "streamvault.tmdb.api-key"
    private static let languageStorageKey = "streamvault.tmdb.language"

    private init() {
        apiKey = UserDefaults.standard.string(forKey: Self.apiKeyStorageKey) ?? ""
        language = TMDBLanguage(
            rawValue: UserDefaults.standard.string(forKey: Self.languageStorageKey) ?? TMDBLanguage.mexico.rawValue
        ) ?? .mexico
    }

    var isConfigured: Bool { !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func trendingAnime() async throws -> [Anime] {
        let items = try await fetchItems(
            path: "trending/tv/week",
            parameters: ["language": language.rawValue],
            cacheKey: "trending"
        )
        return items.filter { $0.genres.contains("Animación") }.map { item in
            var anime = item
            anime.mediaType = .anime
            return anime
        }
    }

    func popularAnime() async throws -> [Anime] {
        let items = try await fetchItems(
            path: "discover/tv",
            parameters: [
                "language": language.rawValue,
                "with_genres": "16",
                "with_original_language": "ja",
                "sort_by": "popularity.desc"
            ],
            cacheKey: "popular"
        )
        return items.map { item in
            var anime = item
            anime.mediaType = .anime
            return anime
        }
    }

    func searchAnime(_ term: String) async throws -> [Anime] {
        let items = try await fetchItems(
            path: "search/tv",
            parameters: ["language": language.rawValue, "query": term, "include_adult": "false"],
            cacheKey: "search:\(term.lowercased())"
        )
        return items.filter { $0.genres.contains("Animación") }.map { item in
            var anime = item
            anime.mediaType = .anime
            return anime
        }
    }

    func trending() async throws -> [Anime] {
        try await fetchItems(
            path: "trending/all/week",
            parameters: ["language": language.rawValue],
            cacheKey: "all-trending"
        )
    }

    func popularMovies() async throws -> [Anime] {
        try await fetchItems(
            path: "movie/popular",
            parameters: ["language": language.rawValue, "region": language.region],
            cacheKey: "movies"
        )
    }

    func popularSeries() async throws -> [Anime] {
        try await fetchItems(
            path: "tv/popular",
            parameters: ["language": language.rawValue],
            cacheKey: "series"
        )
    }

    func search(_ term: String) async throws -> [Anime] {
        let movies = try await fetchItems(
            path: "search/movie",
            parameters: ["language": language.rawValue, "query": term, "include_adult": "false"],
            cacheKey: "movie-search:\(term.lowercased())"
        )
        let series = try await fetchItems(
            path: "search/tv",
            parameters: ["language": language.rawValue, "query": term, "include_adult": "false"],
            cacheKey: "series-search:\(term.lowercased())"
        )
        return movies + series
    }

    func details(for anime: Anime) async throws -> Anime {
        guard anime.source == .tmdb else { return anime }
        let path = anime.mediaType == .movie
            ? "movie/\(anime.sourceID)"
            : "tv/\(anime.sourceID)"
        let data = try await request(
            path: path,
            parameters: ["language": language.rawValue],
            cacheKey: "details:\(anime.mediaType.rawValue):\(anime.sourceID)"
        )
        let item = try JSONDecoder().decode(TMDBShow.self, from: data)
        return item.anime(imageRoot: imageRoot, mediaType: anime.mediaType)
    }

    func imdbID(for anime: Anime) async throws -> String? {
        guard anime.source == .tmdb else { return nil }
        let category = anime.mediaType == .movie ? "movie" : "tv"
        let data = try await request(
            path: "\(category)/\(anime.sourceID)/external_ids",
            parameters: [:],
            cacheKey: "external-ids:\(category):\(anime.sourceID)"
        )
        return try JSONDecoder().decode(TMDBExternalIDs.self, from: data).imdb_id
    }

    private func fetchItems(
        path: String,
        parameters: [String: String],
        cacheKey: String
    ) async throws -> [Anime] {
        let data = try await request(path: path, parameters: parameters, cacheKey: cacheKey)
        let response = try JSONDecoder().decode(TMDBListResponse.self, from: data)
        return response.results.compactMap { item in
            let mediaType: AnimeMediaType
            if path.hasPrefix("movie/") || path == "search/movie" {
                mediaType = .movie
            } else if path == "trending/all/week" {
                guard let type = item.media_type else { return nil }
                switch type {
                case "movie":
                    mediaType = .movie
                case "tv":
                    mediaType = .series
                default:
                    return nil
                }
            } else {
                mediaType = .series
            }
            let result = item.anime(imageRoot: imageRoot, mediaType: mediaType)
            return result.title.isEmpty ? nil : result
        }
    }

    private func request(
        path: String,
        parameters: [String: String],
        cacheKey: String
    ) async throws -> Data {
        guard isConfigured else { throw TMDBError.missingAPIKey }
        let key = "\(path):\(cacheKey):\(language.rawValue):\(apiKey)"
        if let cached = responseCache[key],
           Date().timeIntervalSince(cached.date) < cacheDuration {
            return cached.data
        }

        var components = URLComponents(
            url: apiRoot.appending(path: path),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = (parameters.merging(["api_key": apiKey]) { _, new in new })
            .map { URLQueryItem(name: $0.key, value: $0.value) }
            .sorted { $0.name < $1.name }
        guard let url = components?.url else { throw HTTPClientError.invalidResponse }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await HTTPClient.shared.data(for: request)
        responseCache[key] = (Date(), data)
        return data
    }
}

enum TMDBError: LocalizedError {
    case missingAPIKey

    var errorDescription: String? {
        "Añade tu clave API de TMDB en Ajustes para activar ese catálogo."
    }
}

enum TMDBLanguage: String, Hashable, CaseIterable, Identifiable {
    case mexico = "es-MX"
    case spain = "es-ES"

    var id: String { rawValue }
    var label: String { self == .mexico ? "Español (México)" : "Español (España)" }
    var region: String { self == .mexico ? "MX" : "ES" }
}

private struct TMDBListResponse: Decodable {
    var results: [TMDBShow]
}

private struct TMDBExternalIDs: Decodable {
    var imdb_id: String?
}

private struct TMDBShow: Decodable {
    var id: Int
    var name: String?
    var original_name: String?
    var title: String?
    var original_title: String?
    var media_type: String?
    var overview: String?
    var poster_path: String?
    var backdrop_path: String?
    var number_of_episodes: Int?
    var vote_average: Double?
    var first_air_date: String?
    var release_date: String?
    var genre_ids: [Int]?

    func anime(imageRoot: String, mediaType: AnimeMediaType) -> Anime {
        let date = mediaType == .movie ? release_date : first_air_date
        let year = date.flatMap { Int($0.prefix(4)) }
        let poster = poster_path.flatMap { URL(string: "\(imageRoot)/w500\($0)") }
        let banner = backdrop_path.flatMap { URL(string: "\(imageRoot)/w1280\($0)") }
        return Anime(
            source: .tmdb,
            sourceID: id,
            mediaType: mediaType,
            title: title ?? name ?? original_title ?? original_name ?? "",
            originalTitle: original_title ?? original_name,
            synopsis: overview,
            posterURL: poster,
            bannerURL: banner,
            episodeCount: mediaType == .movie ? nil : number_of_episodes,
            score: vote_average,
            year: year,
            genres: (genre_ids ?? []).contains(16) ? ["Animación"] : []
        )
    }
}
