import Foundation
import Combine

@MainActor
final class UserProgressManager: ObservableObject {
    static let shared = UserProgressManager()

    private static let storageKey = "streamvault.playback-progress"
    private static let favoritesKey = "streamvault.favorites"
    private static let favoriteItemsKey = "streamvault.favorite-items"
    private static let watchedEpisodesKey = "streamvault.watched-episodes"
    private static let languageKey = "streamvault.audio-language"
    @Published private(set) var progress: [String: PlaybackProgress] = [:]
    @Published private(set) var favoriteIDs: Set<String> = []
    @Published private(set) var favoriteItems: [Anime] = []
    @Published private(set) var watchedEpisodes: Set<String> = []
    @Published var preferredAudioLanguage: AudioLanguage = .latinAmericanSpanish {
        didSet { UserDefaults.standard.set(preferredAudioLanguage.rawValue, forKey: Self.languageKey) }
    }

    private init(defaults: UserDefaults = .standard) {
        if let data = UserDefaults.standard.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode([String: PlaybackProgress].self, from: data) {
            progress = decoded
        }
        favoriteIDs = Set(defaults.stringArray(forKey: Self.favoritesKey) ?? [])
        if let favoriteData = defaults.data(forKey: Self.favoriteItemsKey),
           let decodedFavorites = try? JSONDecoder().decode([Anime].self, from: favoriteData) {
            favoriteItems = decodedFavorites
            favoriteIDs.formUnion(decodedFavorites.map(\.id))
        }
        watchedEpisodes = Set(defaults.stringArray(forKey: Self.watchedEpisodesKey) ?? [])
        let savedLanguage = defaults.string(forKey: Self.languageKey)
        preferredAudioLanguage = AudioLanguage(
            rawValue: savedLanguage ?? AudioLanguage.latinAmericanSpanish.rawValue
        ) ?? .latinAmericanSpanish
    }

    var continueWatching: [PlaybackProgress] {
        progress.values
            .filter { item in
                guard item.seconds > 15, item.anime != nil,
                      !watchedEpisodes.contains(item.id) else { return false }
                return item.duration.map { item.seconds < $0 * 0.95 } ?? true
            }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    func seconds(animeID: String, episode: Int) -> Double {
        progress[key(animeID: animeID, episode: episode)]?.seconds ?? 0
    }

    func save(seconds: Double, anime: Anime, episode: Int, duration: Double?) {
        guard seconds.isFinite, seconds >= 0 else { return }
        let validDuration = duration.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        let progressKey = key(animeID: anime.id, episode: episode)
        progress[progressKey] = PlaybackProgress(
            animeID: anime.id,
            episode: episode,
            seconds: seconds,
            updatedAt: Date(),
            duration: validDuration,
            anime: anime
        )
        if let validDuration, seconds / validDuration >= 0.9 {
            watchedEpisodes.insert(progressKey)
            UserDefaults.standard.set(Array(watchedEpisodes), forKey: Self.watchedEpisodesKey)
        }
        persist()
    }

    func containsFavorite(_ anime: Anime) -> Bool {
        favoriteIDs.contains(anime.id)
    }

    func toggleFavorite(_ anime: Anime) {
        if !favoriteIDs.insert(anime.id).inserted {
            favoriteIDs.remove(anime.id)
            favoriteItems.removeAll { $0.id == anime.id }
        } else {
            favoriteItems.append(anime)
        }
        persistFavorites()
    }

    func makeSnapshot() -> UserProgressSnapshot {
        UserProgressSnapshot(
            playback: Array(progress.values),
            favorites: favoriteItems,
            watchedEpisodeIDs: watchedEpisodes,
            preferredAudioLanguage: preferredAudioLanguage,
            updatedAt: Date()
        )
    }

    func merge(_ snapshot: UserProgressSnapshot) {
        for remoteProgress in snapshot.playback {
            let progressKey = key(animeID: remoteProgress.animeID, episode: remoteProgress.episode)
            if progress[progressKey].map({ $0.updatedAt < remoteProgress.updatedAt }) ?? true {
                progress[progressKey] = remoteProgress
            }
        }
        var mergedFavorites = Dictionary(favoriteItems.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        for favorite in snapshot.favorites {
            mergedFavorites[favorite.id] = favorite
        }
        favoriteItems = Array(mergedFavorites.values).sorted {
            $0.displayTitle.localizedCaseInsensitiveCompare($1.displayTitle) == .orderedAscending
        }
        favoriteIDs = Set(favoriteItems.map(\.id))
        watchedEpisodes.formUnion(snapshot.watchedEpisodeIDs)
        preferredAudioLanguage = snapshot.preferredAudioLanguage
        persist()
        persistFavorites()
        UserDefaults.standard.set(Array(watchedEpisodes), forKey: Self.watchedEpisodesKey)
    }

    private func persist() {
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(progress), forKey: Self.storageKey)
        } catch {
            assertionFailure("No se pudo guardar el progreso: \(error.localizedDescription)")
        }
    }

    private func persistFavorites() {
        do {
            UserDefaults.standard.set(Array(favoriteIDs), forKey: Self.favoritesKey)
            UserDefaults.standard.set(try JSONEncoder().encode(favoriteItems), forKey: Self.favoriteItemsKey)
        } catch {
            assertionFailure("No se pudo guardar Mi Lista: \(error.localizedDescription)")
        }
    }

    private func key(animeID: String, episode: Int) -> String {
        "\(animeID):\(episode)"
    }
}

typealias ProgressStore = UserProgressManager

enum AudioLanguage: String, Codable, Hashable, CaseIterable, Identifiable {
    case latinAmericanSpanish
    case spanish
    case subtitled

    var id: String { rawValue }
    var label: String {
        switch self {
        case .latinAmericanSpanish: "Español latino"
        case .spanish: "Castellano"
        case .subtitled: "Subtitulado"
        }
    }
}
