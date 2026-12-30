import Foundation

struct PlaybackProgress: Codable {
    var animeID: String
    var episode: Int
    var seconds: Double
    var updatedAt: Date
}
