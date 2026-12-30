import Foundation
import Combine

@MainActor
final class ProgressStore: ObservableObject {
    static let shared = ProgressStore()

    private let storageKey = "streamvault.playback-progress"
    private var progress: [String: PlaybackProgress] = [:]

    private init() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([String: PlaybackProgress].self, from: data) {
            progress = decoded
        }
    }

    func seconds(animeID: String, episode: Int) -> Double {
        progress[key(animeID: animeID, episode: episode)]?.seconds ?? 0
    }

    func save(seconds: Double, animeID: String, episode: Int) {
        guard seconds.isFinite, seconds >= 0 else { return }
        progress[key(animeID: animeID, episode: episode)] = PlaybackProgress(
            animeID: animeID,
            episode: episode,
            seconds: seconds,
            updatedAt: Date()
        )
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(progress), forKey: storageKey)
        } catch {
            assertionFailure("No se pudo guardar el progreso: \(error.localizedDescription)")
        }
    }

    private func key(animeID: String, episode: Int) -> String {
        "\(animeID):\(episode)"
    }
}
