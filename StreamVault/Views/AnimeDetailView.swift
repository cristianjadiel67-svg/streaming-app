import SwiftUI

struct AnimeDetailView: View {
    @StateObject private var viewModel: DetailViewModel
    @State private var playingStream: RepositoryStream?

    init(anime: Anime) {
        _viewModel = StateObject(wrappedValue: DetailViewModel(anime: anime))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let bannerURL = viewModel.anime.bannerURL {
                    AsyncImage(url: bannerURL) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Rectangle().fill(.quaternary)
                    }
                    .frame(height: 190)
                    .frame(maxWidth: .infinity)
                    .clipped()
                }

                Text(viewModel.anime.displayTitle)
                    .font(.largeTitle.bold())

                HStack(spacing: 10) {
                    if let year = viewModel.anime.year { Text(String(year)) }
                    if viewModel.anime.mediaType == .movie {
                        Text("Película")
                    } else if let count = viewModel.anime.episodeCount {
                        Text("\(count) episodios")
                    }
                    if let score = viewModel.anime.score { Text("★ \(score, specifier: "%.1f")") }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)

                if !viewModel.anime.genres.isEmpty {
                    Text(viewModel.anime.genres.joined(separator: " · "))
                        .font(.subheadline)
                }

                if let synopsis = viewModel.anime.synopsis, !synopsis.isEmpty {
                    Text(synopsis.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression))
                        .font(.body)
                        .foregroundStyle(.secondary)
                }

                if !viewModel.warnings.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(viewModel.warnings, id: \.self) { warning in
                            Text(warning)
                                .font(.footnote)
                                .foregroundStyle(.orange)
                        }
                    }
                }

                HStack {
                    Text(viewModel.anime.mediaType == .movie ? "Reproducir película" : "Episodios")
                        .font(.title2.bold())
                    Spacer()
                    if viewModel.isLoading || viewModel.isLoadingStreams { ProgressView() }
                }

                if viewModel.episodes.isEmpty {
                    Text(viewModel.anime.mediaType == .movie
                         ? "No hay streams disponibles. Configura un repositorio para reproducir esta película."
                         : "No hay episodios disponibles. Configura un repositorio o comprueba el catálogo.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(viewModel.episodes, id: \.self) { episode in
                        Button {
                            Task { await viewModel.selectEpisode(episode) }
                        } label: {
                            HStack {
                                Image(systemName: viewModel.selectedEpisode == episode
                                      ? "play.circle.fill"
                                      : "play.circle")
                                Text(viewModel.anime.mediaType == .movie ? "Ver película" : "Episodio \(episode)")
                                Spacer()
                                if viewModel.selectedEpisode == episode {
                                    Text("\(viewModel.streams.count) streams")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if viewModel.selectedEpisode != nil,
                   !viewModel.isLoadingStreams,
                   viewModel.streams.isEmpty,
                   viewModel.warnings.isEmpty {
                    Text(viewModel.anime.mediaType == .movie
                         ? "No hay streams configurados para esta película."
                         : "No hay streams configurados para este episodio.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if !viewModel.streams.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Servidores y calidad")
                            .font(.title3.bold())
                        ForEach(viewModel.streams) { stream in
                            Button {
                                playingStream = stream
                            } label: {
                                HStack {
                                    Image(systemName: "play.fill")
                                    Text(stream.displayLabel)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                }
                                .padding()
                                .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle("Detalles")
        .navigationBarTitleDisplayMode(.inline)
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
}
