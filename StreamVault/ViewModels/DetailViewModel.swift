import Foundation
import Combine

@MainActor
final class DetailViewModel: ObservableObject {
    @Published private(set) var anime: Anime
    @Published private(set) var episodes: [Int] = []
    @Published private(set) var streams: [RepositoryStream] = []
    @Published private(set) var warnings: [String] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isLoadingStreams = false
    @Published private(set) var selectedEpisode: Int?

    private let repositories = RepoService.shared
    private var activeStreamRequestID = UUID()

    init(anime: Anime) {
        self.anime = anime
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }

        do {
            switch anime.source {
            case .aniList:
                anime = try await AniListService.shared.details(for: anime)
            case .tmdb:
                if TMDBService.shared.isConfigured {
                    anime = try await TMDBService.shared.details(for: anime)
                }
            }
        } catch {
            warnings = [error.localizedDescription]
        }

        if anime.mediaType == .movie {
            let availableEpisodes = repositories.availableEpisodes(for: anime)
            episodes = availableEpisodes.isEmpty ? [1] : availableEpisodes
        } else if let count = anime.episodeCount, count > 0 {
            episodes = Array(1...count)
        } else {
            let availableEpisodes = repositories.availableEpisodes(for: anime)
            episodes = availableEpisodes.isEmpty && !repositories.sources.isEmpty
                ? [1]
                : availableEpisodes
        }
        if selectedEpisode == nil {
            let lastPlayedEpisode = ProgressStore.shared.progress.values
                .filter { $0.animeID == anime.id }
                .max(by: { $0.updatedAt < $1.updatedAt })?.episode
            let initialEpisode = lastPlayedEpisode.flatMap { episodes.contains($0) ? $0 : nil } ?? episodes.first
            if let initialEpisode {
                await selectEpisode(initialEpisode)
            }
        }
    }

    func selectEpisode(_ episode: Int) async {
        let requestID = UUID()
        activeStreamRequestID = requestID
        selectedEpisode = episode
        streams = []
        warnings = []
        isLoadingStreams = true
        defer {
            if activeStreamRequestID == requestID { isLoadingStreams = false }
        }
        let result = await repositories.streams(for: anime, episode: episode)
        guard activeStreamRequestID == requestID else { return }
        streams = result.streams
        warnings = result.warnings
    }
}
