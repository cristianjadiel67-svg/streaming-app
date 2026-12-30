import AVFoundation
import Foundation
import Combine

struct SubtitleCue: Identifiable {
    let id: Int
    let start: TimeInterval
    let end: TimeInterval
    let text: String
}

@MainActor
final class PlayerViewModel: ObservableObject {
    @Published private(set) var player: AVPlayer
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var subtitleText: String?
    @Published var subtitleURLText = ""
    @Published private(set) var message: String?
    @Published private(set) var isLoadingSubtitles = false
    @Published private(set) var availableStreams: [RepositoryStream]
    @Published private(set) var selectedStream: RepositoryStream

    private let anime: Anime
    private let episode: Int
    private let progressStore: ProgressStore
    private var stream: RepositoryStream
    private var cues: [SubtitleCue] = []
    private var timeObserver: Any?
    private var lastSavedSecond = -1

    init(
        anime: Anime,
        episode: Int,
        stream: RepositoryStream,
        progressStore: ProgressStore? = nil
    ) {
        self.anime = anime
        self.episode = episode
        self.stream = stream
        selectedStream = stream
        availableStreams = [stream]
        self.progressStore = progressStore ?? ProgressStore.shared
        player = AVPlayer(playerItem: Self.playerItem(for: stream))
        let savedSeconds = self.progressStore.seconds(animeID: anime.id, episode: episode)
        if savedSeconds > 0 {
            player.seek(to: CMTime(seconds: savedSeconds, preferredTimescale: 600))
        }
        addTimeObserver()
        if let subtitleURL = stream.subtitleURL {
            subtitleURLText = subtitleURL.absoluteString
            Task { await loadSubtitles(from: subtitleURL) }
        }
    }

    func select(_ stream: RepositoryStream) {
        let resumeTime = player.currentTime().seconds
        let wasPlaying = player.rate > 0
        self.stream = stream
        selectedStream = stream
        player.replaceCurrentItem(with: Self.playerItem(for: stream))
        if resumeTime.isFinite, resumeTime > 0 {
            currentTime = resumeTime
            player.seek(to: CMTime(seconds: resumeTime, preferredTimescale: 600)) { [weak player] _ in
                if wasPlaying { player?.play() }
            }
        } else {
            currentTime = 0
        }
        subtitleText = nil
        if let subtitleURL = stream.subtitleURL {
            subtitleURLText = subtitleURL.absoluteString
            Task { await loadSubtitles(from: subtitleURL) }
        } else {
            subtitleURLText = ""
            cues = []
            subtitleText = nil
            message = nil
        }
    }

    func setAvailableStreams(_ streams: [RepositoryStream]) {
        availableStreams = streams
        if !streams.contains(where: { $0.id == selectedStream.id }) {
            select(streams.first ?? selectedStream)
        }
    }

    func loadSubtitles() async {
        guard let url = URL(string: subtitleURLText.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            message = "Escribe una URL válida de subtítulos .vtt."
            return
        }
        await loadSubtitles(from: url)
    }

    func pause() {
        player.pause()
        saveProgress(at: player.currentTime().seconds)
    }

    private func loadSubtitles(from url: URL) async {
        guard url.pathExtension.lowercased() == "vtt" else {
            message = "Los subtítulos deben tener formato .vtt."
            return
        }
        isLoadingSubtitles = true
        defer { isLoadingSubtitles = false }
        do {
            var request = URLRequest(url: url)
            request.setValue("text/vtt, text/plain, */*", forHTTPHeaderField: "Accept")
            let data = try await HTTPClient.shared.data(for: request)
            guard let contents = String(data: data, encoding: .utf8) else {
                throw SubtitleError.invalidEncoding
            }
            cues = try Self.parseWebVTT(contents)
            message = cues.isEmpty ? "El archivo VTT no contiene subtítulos." : nil
        } catch {
            message = "No se pudieron cargar los subtítulos: \(error.localizedDescription)"
        }
    }

    private func addTimeObserver() {
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor in
                guard let self, time.seconds.isFinite else { return }
                self.currentTime = time.seconds
                self.subtitleText = self.cues.first {
                    time.seconds >= $0.start && time.seconds < $0.end
                }?.text

                let wholeSecond = Int(time.seconds)
                if wholeSecond >= 0, wholeSecond != self.lastSavedSecond, wholeSecond % 5 == 0 {
                    self.lastSavedSecond = wholeSecond
                    self.saveProgress(at: time.seconds)
                }
            }
        }
    }

    private func saveProgress(at seconds: TimeInterval) {
        let duration = player.currentItem?.duration.seconds
        progressStore.save(seconds: seconds, anime: anime, episode: episode, duration: duration)
    }

    private static func playerItem(for stream: RepositoryStream) -> AVPlayerItem {
        guard let headers = stream.headers, !headers.isEmpty else {
            return AVPlayerItem(url: stream.url)
        }
        let asset = AVURLAsset(url: stream.url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        return AVPlayerItem(asset: asset)
    }

    private static func parseWebVTT(_ contents: String) throws -> [SubtitleCue] {
        let lines = contents.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n")
        var result: [SubtitleCue] = []
        var index = 0

        while index < lines.count {
            guard lines[index].contains("-->") else {
                index += 1
                continue
            }
            let times = lines[index].components(separatedBy: "-->")
            guard times.count == 2,
                  let start = parseTimestamp(times[0].trimmingCharacters(in: .whitespaces)),
                  let end = parseTimestamp(times[1].trimmingCharacters(in: .whitespaces).components(separatedBy: .whitespaces).first ?? ""),
                  end > start else {
                throw SubtitleError.invalidCue
            }
            index += 1
            var textLines: [String] = []
            while index < lines.count, !lines[index].trimmingCharacters(in: .whitespaces).isEmpty {
                textLines.append(lines[index])
                index += 1
            }
            let text = textLines.joined(separator: "\n")
                .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            if !text.isEmpty {
                result.append(SubtitleCue(id: result.count, start: start, end: end, text: text))
            }
        }
        return result
    }

    private static func parseTimestamp(_ value: String) -> TimeInterval? {
        let parts = value.replacingOccurrences(of: ",", with: ".").split(separator: ":")
        guard let secondsPart = parts.last, let seconds = Double(secondsPart) else { return nil }
        if parts.count == 2, let minutes = Double(parts[0]) {
            return minutes * 60 + seconds
        }
        if parts.count == 3, let hours = Double(parts[0]), let minutes = Double(parts[1]) {
            return hours * 3600 + minutes * 60 + seconds
        }
        return nil
    }
}

private enum SubtitleError: LocalizedError {
    case invalidEncoding
    case invalidCue

    var errorDescription: String? {
        switch self {
        case .invalidEncoding: "El archivo no es texto UTF-8 válido."
        case .invalidCue: "El archivo contiene una marca de tiempo WebVTT inválida."
        }
    }
}
