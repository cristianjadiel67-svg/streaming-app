import Foundation

struct PlaybackProgress: Codable, Identifiable {
    var animeID: String
    var episode: Int
    var seconds: Double
    var updatedAt: Date
    var duration: Double?
    var anime: Anime?

    var id: String { "\(animeID):\(episode)" }
    var playbackPosition: Double { seconds }
}

struct UserProgressSnapshot: Codable {
    var playback: [PlaybackProgress]
    var favorites: [Anime]
    var watchedEpisodeIDs: Set<String>
    var preferredAudioLanguage: AudioLanguage
    var updatedAt: Date
}
