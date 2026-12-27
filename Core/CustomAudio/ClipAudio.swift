import AVFoundation

enum ClipAudio {
    static func pauses(in url: URL) async throws -> [Double] {
        let levels = try await energy(in: url)
        return SentenceSplit.pauses(levels: levels, step: 0.01)
    }

    static func energy(in url: URL) async throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let size = AVAudioFrameCount(ceil(format.sampleRate / 100))
        guard size > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: size) else {
            throw SpeakingError.invalidAudioFile
        }
        var levels: [Float] = []
        while file.framePosition < file.length {
            try Task.checkCancellation()
            let next = Int64((Double(levels.count + 1) * format.sampleRate / 100).rounded())
            try file.read(into: buffer, frameCount: min(size, AVAudioFrameCount(max(1, next - file.framePosition))))
            let count = Int(buffer.frameLength)
            guard count > 0, let channels = buffer.floatChannelData else { break }
            var sum: Float = 0
            for c in 0..<Int(format.channelCount) {
                for j in 0..<count { sum += channels[c][j] * channels[c][j] }
            }
            levels.append(sqrt(sum / Float(count * Int(format.channelCount))))
        }
        return levels
    }

    static func export(_ clip: SentenceClip, from source: URL, to url: URL) async throws {
        try Task.checkCancellation()
        let input = try AVAudioFile(forReading: source)
        let format = input.processingFormat
        let rate = format.sampleRate
        guard clip.start >= 0, clip.end <= 300, clip.duration > 0, clip.duration <= 60,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192) else {
            throw SpeakingError.invalidAudioFile
        }
        let start = AVAudioFramePosition((clip.start * rate).rounded())
        let end = min(input.length, AVAudioFramePosition((clip.end * rate).rounded()))
        guard end > start else { throw SpeakingError.invalidAudioFile }
        input.framePosition = start
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate,
            AVNumberOfChannelsKey: Int(format.channelCount), AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]
        do {
            let output = try AVAudioFile(forWriting: url, settings: settings)
            var remaining = end - start
            while remaining > 0 {
                try Task.checkCancellation()
                try input.read(into: buffer, frameCount: AVAudioFrameCount(min(remaining, 8192)))
                guard buffer.frameLength > 0 else { break }
                try output.write(from: buffer)
                remaining -= Int64(buffer.frameLength)
            }
        }
        let check = try AVAudioPlayer(contentsOf: url)
        guard check.duration > 0, abs(check.duration - clip.duration) < 0.12 else {
            throw SpeakingError.invalidAudioFile
        }
    }
}
