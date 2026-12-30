import SwiftUI

struct CatalogView: View {
    @StateObject private var viewModel = CatalogViewModel()
    @ObservedObject private var tmdb = TMDBService.shared

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("Catálogo", selection: $viewModel.section) {
                        ForEach(CatalogViewModel.Section.allCases) { section in
                            Text(section.rawValue).tag(section)
                        }
                    }
                    .pickerStyle(.segmented)

                    if let message = viewModel.message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if viewModel.isLoading && viewModel.animes.isEmpty {
                        ProgressView("Cargando catálogo…")
                            .frame(maxWidth: .infinity, minHeight: 180)
                    } else if viewModel.animes.isEmpty {
                        ContentUnavailableView(
                            "No hay resultados",
                            systemImage: "magnifyingglass",
                            description: Text("Prueba otra búsqueda o revisa tu conexión.")
                        )
                        .frame(maxWidth: .infinity, minHeight: 240)
                    } else {
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(viewModel.animes) { anime in
                                NavigationLink(value: anime) {
                                    AnimeCard(anime: anime)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("StreamVault")
            .navigationDestination(for: Anime.self) { anime in
                AnimeDetailView(anime: anime)
            }
            .searchable(text: $viewModel.query, prompt: "Buscar anime")
            .onChange(of: viewModel.section) { _, _ in
                Task { await viewModel.load() }
            }
            .onChange(of: tmdb.isConfigured) { _, _ in
                Task { await viewModel.load() }
            }
            .task(id: viewModel.query) {
                if !viewModel.query.isEmpty {
                    try? await Task.sleep(nanoseconds: 350_000_000)
                }
                guard !Task.isCancelled else { return }
                await viewModel.load()
            }
            .refreshable {
                await viewModel.load()
            }
        }
    }
}

private struct AnimeCard: View {
    let anime: Anime

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            AsyncImage(url: anime.posterURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Rectangle()
                    .fill(.quaternary)
                    .overlay {
                        Image(systemName: "play.rectangle")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                    }
            }
            .frame(height: 230)
            .frame(maxWidth: .infinity)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 12))

            Text(anime.displayTitle)
                .font(.headline)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 6) {
                Text(anime.source == .aniList ? "AniList" : "TMDB")
                if let year = anime.year {
                    Text("· \(year)")
                }
                if let score = anime.score {
                    Text("· \(score, specifier: "%.1f")")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}
