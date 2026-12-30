import SwiftUI

struct AnimeDetailView: View {
    @StateObject private var viewModel: DetailViewModel
    @ObservedObject private var repositories = RepoService.shared
    @ObservedObject private var progressStore = ProgressStore.shared
    @State private var playingStream: RepositoryStream?
    @State private var showingAllEpisodes = false

    init(anime: Anime) {
        _viewModel = StateObject(wrappedValue: DetailViewModel(anime: anime))
    }

    var body: some View {
        GeometryReader { geometry in
            let contentWidth = min(max(geometry.size.width - 32, 0), 720)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    hero(width: contentWidth)
                    metadata
                    favoriteButton
                    synopsis
                    playbackSection
                }
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .background(Color.black)
        }
        .navigationTitle("Detalles")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .task { await viewModel.load() }
        .fullScreenCover(item: $playingStream) { stream in
            PlayerView(
                anime: viewModel.anime,
                episode: viewModel.selectedEpisode ?? 1,
                stream: stream,
                availableStreams: viewModel.streams
            )
        }
    }

    private func hero(width: CGFloat) -> some View {
        let height = min(width * 0.68, 330)
        let imageURL = viewModel.anime.bannerURL ?? viewModel.anime.posterURL

        return ZStack(alignment: .bottomLeading) {
            if let imageURL {
                AsyncImage(url: imageURL) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    heroPlaceholder
                }
                .frame(width: width, height: height)
                .clipped()
            } else {
                heroPlaceholder
                    .frame(width: width, height: height)
            }

            LinearGradient(
                colors: [.clear, .black.opacity(0.35), .black.opacity(0.92)],
                startPoint: .center,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 10) {
                Text(viewModel.anime.displayTitle)
                    .font(.largeTitle.bold())
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    Label(viewModel.anime.mediaType.label, systemImage: "play.rectangle")
                    if let year = viewModel.anime.year {
                        Text("· \(year)")
                    }
                    if let score = viewModel.anime.score {
                        Text("· ★ \(score, specifier: "%.1f")")
                    }
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.88))
                .lineLimit(2)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(.white.opacity(0.18), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.28), radius: 18, y: 8)
    }

    private var heroPlaceholder: some View {
        LinearGradient(
            colors: [Color(red: 0.30, green: 0.12, blue: 0.30), Color(red: 0.06, green: 0.12, blue: 0.22)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay {
            Image(systemName: "film.stack")
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(.white.opacity(0.55))
        }
    }

    private var metadata: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if let count = viewModel.anime.episodeCount, viewModel.anime.mediaType != .movie {
                    metadataPill("\(count) episodios")
                }
                ForEach(viewModel.anime.genres.prefix(3), id: \.self) { genre in
                    metadataPill(genre)
                }
            }
            .padding(.vertical, 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var favoriteButton: some View {
        Button {
            progressStore.toggleFavorite(viewModel.anime)
        } label: {
            Label(
                progressStore.containsFavorite(viewModel.anime) ? "En Mi Lista" : "Añadir a Mi Lista",
                systemImage: progressStore.containsFavorite(viewModel.anime) ? "checkmark" : "plus"
            )
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .glassPanel(cornerRadius: 16)
        }
        .buttonStyle(.plain)
    }

    private func metadataPill(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay {
                Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 1)
            }
    }

    @ViewBuilder
    private var synopsis: some View {
        if let synopsis = viewModel.anime.synopsis, !synopsis.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Sinopsis")
                    .font(.title3.bold())
                Text(cleanSynopsis(synopsis))
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(.white.opacity(0.12), lineWidth: 1)
            }
        }
    }

    private var playbackSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(viewModel.anime.mediaType == .movie ? "Película" : "Episodios")
                    .font(.title2.bold())
                Spacer()
                if viewModel.isLoading || viewModel.isLoadingStreams {
                    ProgressView()
                }
            }

            if viewModel.episodes.isEmpty {
                playbackNotice
            } else {
                if viewModel.streams.isEmpty && !viewModel.isLoadingStreams {
                    playbackNotice
                }

                LazyVStack(spacing: 8) {
                    ForEach(visibleEpisodes, id: \.self) { episode in
                        episodeRow(episode)
                    }
                }

                if viewModel.episodes.count > 12 {
                    Button(showingAllEpisodes ? "Mostrar menos" : "Ver todos (\(viewModel.episodes.count))") {
                        showingAllEpisodes.toggle()
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.pink)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 8)
                }
            }

            if !viewModel.warnings.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(viewModel.warnings, id: \.self) { warning in
                        Label(warning, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if !viewModel.streams.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Fuentes disponibles")
                        .font(.headline)
                    ForEach(viewModel.streams) { stream in
                        Button {
                            playingStream = stream
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "play.fill")
                                    .foregroundStyle(.pink)
                                Text(stream.displayLabel)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(14)
                            .glassPanel(cornerRadius: 16)
                            .contentShape(RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var visibleEpisodes: [Int] {
        showingAllEpisodes ? viewModel.episodes : Array(viewModel.episodes.prefix(12))
    }

    private var playbackNotice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("No hay video disponible", systemImage: "info.circle")
                .font(.headline)
            Text(repositories.sources.isEmpty
                 ? "AniList y TMDB muestran fichas y carátulas, pero no incluyen video. Para reproducir necesitas una fuente de streams autorizada en la pestaña Repositorios."
                 : "Tus fuentes no tienen un stream para este título. AniList y TMDB no entregan video; la app solo reproduce enlaces que incluya una fuente autorizada.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: 20)
    }

    private func episodeRow(_ episode: Int) -> some View {
        Button {
            Task { await viewModel.selectEpisode(episode) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: viewModel.selectedEpisode == episode
                      ? "play.circle.fill"
                      : "play.circle")
                    .font(.title3)
                    .foregroundStyle(.pink)
                Text(viewModel.anime.mediaType == .movie ? "Reproducir película" : "Episodio \(episode)")
                    .font(.subheadline.weight(.medium))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if viewModel.selectedEpisode == episode, !viewModel.streams.isEmpty {
                    Text("\(viewModel.streams.count) fuentes")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassPanel(cornerRadius: 16)
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private func cleanSynopsis(_ synopsis: String) -> String {
        synopsis
            .replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private extension AnimeMediaType {
    var label: String {
        switch self {
        case .anime: "Anime"
        case .movie: "Película"
        case .series: "Serie"
        }
    }
}

private extension View {
    func glassPanel(cornerRadius: CGFloat) -> some View {
        background(
            .ultraThinMaterial,
            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.13), lineWidth: 1)
        }
    }
}
