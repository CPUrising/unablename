import AVFoundation
import Foundation

enum AudioFileValidator {
    static func duration(of url: URL) -> TimeInterval? {
        guard let player = try? AVAudioPlayer(contentsOf: url) else {
            return nil
        }
        let duration = player.duration
        guard duration.isFinite, duration > 0 else {
            return nil
        }
        return duration
    }
}
