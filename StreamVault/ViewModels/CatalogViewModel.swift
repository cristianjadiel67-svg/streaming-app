import Foundation
import Combine

@MainActor
final class CatalogViewModel: ObservableObject {
    enum Section: String, CaseIterable, Identifiable {
        case trending = "Tendencias"
        case popular = "Populares"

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
            if searchTerm.isEmpty {
                if section == .trending {
                    results += try await aniList.trending()
                } else {
                    results += try await aniList.popular()
                }
            } else {
                results += try await aniList.search(searchTerm)
            }
        } catch {
            failures.append("AniList: \(error.localizedDescription)")
        }

        if tmdb.isConfigured {
            do {
                if searchTerm.isEmpty {
                    if section == .trending {
                        results += try await tmdb.trendingAnime()
                    } else {
                        results += try await tmdb.popularAnime()
                    }
                } else {
                    results += try await tmdb.searchAnime(searchTerm)
                }
            } catch {
                failures.append("TMDB: \(error.localizedDescription)")
            }
        } else {
            failures.append("TMDB: añade la clave API en la pestaña Repositorios.")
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
