import Foundation
import Combine

@MainActor
final class CatalogViewModel: ObservableObject {
    enum Section: String, CaseIterable, Identifiable {
        case trending = "Inicio"
        case movies = "Películas"
        case series = "Series"
        case anime = "Anime"

        var id: String { rawValue }
    }

    @Published var section: Section = .trending
    @Published var query = ""
    @Published private(set) var animes: [Anime] = []
    @Published private(set) var isLoading = false
    @Published private(set) var message: String?

    private let aniList = AniListService.shared
    private let tmdb = TMDBService.shared
    private var activeRequestID = UUID()

    func load() async {
        let requestID = UUID()
        activeRequestID = requestID
        isLoading = true
        message = nil
        defer {
            if activeRequestID == requestID { isLoading = false }
        }

        let searchTerm = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var results: [Anime] = []
        var failures: [String] = []

        do {
            if section == .anime {
                if searchTerm.isEmpty {
                    results += try await aniList.trending()
                } else {
                    results += try await aniList.search(searchTerm)
                }
            } else if section == .trending, searchTerm.isEmpty {
                results += try await aniList.trending()
            }
        } catch {
            failures.append("AniList: \(error.localizedDescription)")
        }

        if tmdb.isConfigured {
            do {
                if !searchTerm.isEmpty {
                    if section == .anime {
                        results += try await tmdb.searchAnime(searchTerm)
                    } else {
                        results += try await tmdb.search(searchTerm)
                    }
                } else {
                    switch section {
                    case .trending:
                        results += try await tmdb.trending()
                    case .movies:
                        results += try await tmdb.popularMovies()
                    case .series:
                        results += try await tmdb.popularSeries()
                    case .anime:
                        results += try await tmdb.popularAnime()
                    }
                }
            } catch {
                failures.append("TMDB: \(error.localizedDescription)")
            }
        } else {
            failures.append("TMDB: configura una clave API en Repositorios para ver películas y series.")
        }

        guard activeRequestID == requestID else { return }
        animes = results
        message = failures.isEmpty ? nil : failures.joined(separator: "\n")
    }

    func updateSearch(_ value: String) async {
        query = value
        await load()
    }
}
