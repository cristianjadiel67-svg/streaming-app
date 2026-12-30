import Foundation
import Combine

@MainActor
final class TMDBService: ObservableObject {
    static let shared = TMDBService()

    @Published var apiKey: String {
        didSet { UserDefaults.standard.set(apiKey, forKey: Self.apiKeyStorageKey) }
    }

    private let apiRoot = URL(string: "https://api.themoviedb.org/3")!
    private let imageRoot = "https://image.tmdb.org/t/p"
    private var responseCache: [String: (date: Date, data: Data)] = [:]
    private let cacheDuration: TimeInterval = 15 * 60
    private static let apiKeyStorageKey = "streamvault.tmdb.api-key"

    private init() {
        apiKey = UserDefaults.standard.string(forKey: Self.apiKeyStorageKey) ?? ""
    }

    var isConfigured: Bool { !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func trendingAnime() async throws -> [Anime] {
        let items = try await fetchAnime(
            path: "trending/tv/week",
            parameters: ["language": "es-MX"],
            cacheKey: "trending"
        )
        return items.filter { $0.genres.contains("Animación") }
    }

    func popularAnime() async throws -> [Anime] {
        try await fetchAnime(
            path: "discover/tv",
            parameters: [
                "language": "es-MX",
                "with_genres": "16",
                "with_original_language": "ja",
                "sort_by": "popularity.desc"
            ],
            cacheKey: "popular"
        )
    }

    func searchAnime(_ term: String) async throws -> [Anime] {
        let items = try await fetchAnime(
            path: "search/tv",
            parameters: ["language": "es-MX", "query": term, "include_adult": "false"],
            cacheKey: "search:\(term.lowercased())"
        )
        return items.filter { $0.genres.contains("Animación") }
    }

    func details(for anime: Anime) async throws -> Anime {
        guard anime.source == .tmdb else { return anime }
        let data = try await request(
            path: "tv/\(anime.sourceID)",
            parameters: ["language": "es-MX"],
            cacheKey: "details:\(anime.sourceID)"
        )
        let item = try JSONDecoder().decode(TMDBShow.self, from: data)
        return item.anime(imageRoot: imageRoot)
    }

    private func fetchAnime(
        path: String,
        parameters: [String: String],
        cacheKey: String
    ) async throws -> [Anime] {
        let data = try await request(path: path, parameters: parameters, cacheKey: cacheKey)
        let response = try JSONDecoder().decode(TMDBListResponse.self, from: data)
        return response.results.map { $0.anime(imageRoot: imageRoot) }
    }

    private func request(
        path: String,
        parameters: [String: String],
        cacheKey: String
    ) async throws -> Data {
        guard isConfigured else { throw TMDBError.missingAPIKey }
        let key = "\(path):\(cacheKey):\(apiKey)"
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

private struct TMDBListResponse: Decodable {
    var results: [TMDBShow]
}

private struct TMDBShow: Decodable {
    var id: Int
    var name: String?
    var original_name: String?
    var overview: String?
    var poster_path: String?
    var backdrop_path: String?
    var number_of_episodes: Int?
    var vote_average: Double?
    var first_air_date: String?
    var genre_ids: [Int]?

    func anime(imageRoot: String) -> Anime {
        let year = first_air_date.flatMap { Int($0.prefix(4)) }
        let poster = poster_path.flatMap { URL(string: "\(imageRoot)/w500\($0)") }
        let banner = backdrop_path.flatMap { URL(string: "\(imageRoot)/w1280\($0)") }
        return Anime(
            source: .tmdb,
            sourceID: id,
            title: name ?? original_name ?? "",
            originalTitle: original_name,
            synopsis: overview,
            posterURL: poster,
            bannerURL: banner,
            episodeCount: number_of_episodes,
            score: vote_average,
            year: year,
            genres: (genre_ids ?? []).contains(16) ? ["Animación"] : []
        )
    }
}
