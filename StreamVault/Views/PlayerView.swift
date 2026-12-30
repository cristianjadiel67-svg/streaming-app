import AVKit
import SwiftUI

struct PlayerView: View {
    let anime: Anime
    let episode: Int
    let availableStreams: [RepositoryStream]

    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel: PlayerViewModel

    init(
        anime: Anime,
        episode: Int,
        stream: RepositoryStream,
        availableStreams: [RepositoryStream]
    ) {
        self.anime = anime
        self.episode = episode
        self.availableStreams = availableStreams
        _viewModel = StateObject(wrappedValue: PlayerViewModel(
            anime: anime,
            episode: episode,
            stream: stream
        ))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            PlayerController(player: viewModel.player)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(anime.displayTitle)
                            .font(.headline)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(anime.mediaType == .movie ? "Película" : "Episodio \(episode)")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    Spacer()
                    Button {
                        viewModel.pause()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .padding(10)
                            .background(.black.opacity(0.55), in: Circle())
                    }
                    .accessibilityLabel("Cerrar reproductor")
                }
                .padding()
                .background(.linearGradient(
                    colors: [.black.opacity(0.75), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                ))

                Spacer()

                if let subtitle = viewModel.subtitleText {
                    Text(subtitle)
                        .font(.title3.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                        .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 8))
                        .padding(.bottom, 120)
                }

                VStack(spacing: 10) {
                    Menu {
                        ForEach(viewModel.availableStreams) { stream in
                            Button {
                                viewModel.select(stream)
                            } label: {
                                if stream.id == viewModel.selectedStream.id {
                                    Label(stream.displayLabel, systemImage: "checkmark")
                                } else {
                                    Text(stream.displayLabel)
                                }
                            }
                        }
                    } label: {
                        Label(viewModel.selectedStream.displayLabel, systemImage: "4k.tv")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    HStack(spacing: 8) {
                        TextField("URL de subtítulos .vtt", text: $viewModel.subtitleURLText)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .textFieldStyle(.roundedBorder)
                        Button {
                            Task { await viewModel.loadSubtitles() }
                        } label: {
                            if viewModel.isLoadingSubtitles {
                                ProgressView()
                            } else {
                                Image(systemName: "captions.bubble")
                            }
                        }
                        .disabled(viewModel.isLoadingSubtitles)
                    }
                    if let message = viewModel.message, !viewModel.isLoadingSubtitles {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding()
                .background(.linearGradient(
                    colors: [.clear, .black.opacity(0.8)],
                    startPoint: .top,
                    endPoint: .bottom
                ))
            }
        }
        .statusBarHidden()
        .task {
            viewModel.setAvailableStreams(availableStreams)
        }
        .onAppear { viewModel.player.play() }
        .onDisappear { viewModel.pause() }
    }
}

private struct PlayerController: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.showsPlaybackControls = true
        controller.videoGravity = .resizeAspect
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player {
            controller.player = player
        }
    }
}
