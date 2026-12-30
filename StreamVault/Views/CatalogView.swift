import SwiftUI

struct CatalogView: View {
    @StateObject private var viewModel = CatalogViewModel()
    @ObservedObject private var tmdb = TMDBService.shared
    @ObservedObject private var progressStore = ProgressStore.shared
    @State private var showingProfile = false
    @Namespace private var categoryAnimation

    var body: some View {
        GeometryReader { geometry in
            let viewportWidth = geometry.size.width
            let heroWidth = max(0, viewportWidth - 32)

            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        brandHeader
                        categoryPicker

                        if let message = viewModel.message {
                            Text(message)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16)
                        }

                        if !progressStore.continueWatching.isEmpty {
                            continueWatchingRow
                        }

                        if viewModel.isLoading && viewModel.animes.isEmpty {
                            ProgressView("Cargando catálogo…")
                                .frame(maxWidth: .infinity, minHeight: 220)
                        } else if viewModel.animes.isEmpty {
                            ContentUnavailableView(
                                "No hay resultados",
                                systemImage: "magnifyingglass",
                                description: Text("Prueba otra búsqueda o revisa tu conexión.")
                            )
                            .frame(maxWidth: .infinity, minHeight: 240)
                        } else {
                            if let featured = featuredItem, viewModel.query.isEmpty {
                                featuredTitle(featured, width: heroWidth)
                            }
                            catalogRow
                        }
                    }
                    .frame(width: viewportWidth, alignment: .leading)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
                .background(Color.black)
                .navigationTitle("Inicio")
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showingProfile = true
                        } label: {
                            Image(systemName: "person.crop.circle")
                                .font(.title3)
                                .foregroundStyle(.white)
                        }
                        .accessibilityLabel("Perfil")
                    }
                }
                .navigationDestination(for: Anime.self) { anime in
                    AnimeDetailView(anime: anime)
                }
                .searchable(text: $viewModel.query, prompt: "Películas, series y anime")
                .sheet(isPresented: $showingProfile) {
                    ProfileView()
                }
                .onChange(of: viewModel.section) { _, _ in
                    Task { await viewModel.load() }
                }
                .onChange(of: tmdb.isConfigured) { _, _ in
                    Task { await viewModel.load() }
                }
                .onChange(of: tmdb.language) { _, _ in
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

    private var brandHeader: some View {
        HStack(spacing: 12) {
            Text("SV")
                .font(.system(size: 34, weight: .black, design: .rounded))
                .foregroundStyle(Color.red)
            Text("STREAMVAULT")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .tracking(2.5)
                .foregroundStyle(.white)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var featuredItem: Anime? {
        viewModel.animes.first(where: { $0.source == .tmdb }) ?? viewModel.animes.first
    }

    private var categoryPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(CatalogViewModel.Section.allCases) { section in
                    Button {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.8)) {
                            viewModel.section = section
                        }
                    } label: {
                        Text(section.rawValue)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(viewModel.section == section ? .white : .white.opacity(0.82))
                            .padding(.horizontal, 17)
                            .padding(.vertical, 9)
                            .background {
                                if viewModel.section == section {
                                    Capsule()
                                        .fill(.ultraThinMaterial)
                                        .overlay {
                                            Capsule().fill(.pink.opacity(0.2))
                                        }
                                        .matchedGeometryEffect(id: "selected-category", in: categoryAnimation)
                                } else {
                                    Capsule().fill(.ultraThinMaterial)
                                }
                            }
                            .overlay {
                                Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1)
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.8), value: viewModel.section)
    }

    private func featuredTitle(_ anime: Anime, width: CGFloat) -> some View {
        NavigationLink(value: anime) {
            ZStack(alignment: .bottomLeading) {
                AsyncImage(url: anime.bannerURL ?? anime.posterURL) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Rectangle().fill(Color(white: 0.13))
                }
                .frame(width: width, height: 310)
                .clipped()

                LinearGradient(
                    colors: [.clear, .black.opacity(0.25), .black],
                    startPoint: .center,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 12) {
                    Text(anime.displayTitle)
                        .font(.system(size: 32, weight: .heavy))
                        .lineLimit(2)
                    HStack(spacing: 8) {
                        Label("Detalles", systemImage: "play.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay {
                                Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1)
                            }

                        if let year = anime.year {
                            Text(String(year))
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        if let score = anime.score {
                            Text("★ \(score, specifier: "%.1f")")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                }
                .padding(20)
            }
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .frame(width: width)
            .clipped()
            .padding(.horizontal, 16)
        }
        .buttonStyle(.plain)
    }

    private var catalogRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(viewModel.query.isEmpty ? "Descubre \(viewModel.section.rawValue.lowercased())" : "Resultados")
                .font(.title2.bold())
                .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(viewModel.animes) { anime in
                        NavigationLink(value: anime) {
                            TitleCard(anime: anime)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var continueWatchingRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Seguir viendo")
                .font(.title2.bold())
                .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(progressStore.continueWatching) { progress in
                        if let anime = progress.anime {
                            NavigationLink(value: anime) {
                                ContinueWatchingCard(progress: progress, anime: anime)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

private struct TitleCard: View {
    let anime: Anime

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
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
            .frame(width: 142, height: 205)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(.white.opacity(0.13), lineWidth: 1)
            }

            Text(anime.displayTitle)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .frame(width: 142, alignment: .leading)

            HStack(spacing: 5) {
                Text(anime.mediaType == .movie ? "Película" : anime.mediaType == .series ? "Serie" : "Anime")
                if let year = anime.year { Text("· \(year, format: .number.grouping(.never))") }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ContinueWatchingCard: View {
    let progress: PlaybackProgress
    let anime: Anime

    private var progressFraction: Double {
        guard let duration = progress.duration, duration > 0 else { return 0 }
        return min(max(progress.seconds / duration, 0), 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomLeading) {
                AsyncImage(url: anime.posterURL) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Rectangle().fill(Color(white: 0.16))
                }
                .frame(width: 230, height: 118)
                .clipped()

                LinearGradient(
                    colors: [.clear, .black.opacity(0.8)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .frame(height: 68)

                Text(progress.episode > 1 ? "Episodio \(progress.episode)" : "Reanudar")
                    .font(.caption.weight(.semibold))
                    .padding(10)

                GeometryReader { geometry in
                    Rectangle()
                        .fill(.white.opacity(0.32))
                        .overlay(alignment: .leading) {
                            Rectangle()
                                .fill(.pink)
                                .frame(width: geometry.size.width * progressFraction)
                        }
                }
                .frame(height: 3)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))

            Text(anime.displayTitle)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .frame(width: 230, alignment: .leading)
        }
    }
}
