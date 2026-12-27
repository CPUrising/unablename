import AVFoundation
import Speech

enum LocalImportRetry {
    // 只供示范音频本机识别使用，失败不触发网络转写。
    static func recognize(_ url: URL, transcribe: (URL) async throws -> SpeechTranscript) async throws -> SpeechTranscript {
        try Task.checkCancellation()
        do {
            let first = try await transcribe(url)
            if !first.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return first }
        } catch SpeakingError.emptyTranscript { }
        try Task.checkCancellation()
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        guard Double(file.length) / format.sampleRate <= 60, format.channelCount <= 2 else {
            throw SpeakingError.emptyTranscript
        }
        let channels: [Int?] = format.channelCount == 2 ? [nil, 1, 0] : [nil]
        for channel in channels {
            try Task.checkCancellation()
            let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
            defer { try? FileManager.default.removeItem(at: temp) }
            try convert(file, channel: channel, to: temp)
            try Task.checkCancellation()
            do {
                let result = try await transcribe(temp)
                try Task.checkCancellation()
                if !result.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return result }
            } catch SpeakingError.emptyTranscript { continue }
        }
        throw SpeakingError.emptyTranscript
    }

    // 按原时间轴对每个输出采样区间求均值，不裁剪首尾。
    private static func convert(_ input: AVAudioFile, channel: Int?, to url: URL) throws {
        let format = input.processingFormat
        let rate = format.sampleRate
        guard rate >= 8000, rate <= 192000, input.length > 0 else { throw SpeakingError.invalidAudioFile }
        input.framePosition = 0
        let output = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000.0,
            AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false])
        guard let source = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8160),
              let target = AVAudioPCMBuffer(pcmFormat: output.processingFormat, frameCapacity: 16386),
              let data = source.floatChannelData, let out = target.floatChannelData?[0] else {
            throw SpeakingError.invalidAudioFile
        }
        var sample = 0
        let ratio = rate / 16000
        while input.framePosition < input.length {
            try Task.checkCancellation()
            let offset = Int(input.framePosition)
            try input.read(into: source, frameCount: 8160)
            guard source.frameLength > 0 else { break }
            let count = Int(source.frameLength)
            var written = 0
            while Int(Double(sample) * ratio) < offset + count {
                let start = max(0, Int(Double(sample) * ratio) - offset)
                let end = min(count, max(start + 1, Int(Double(sample + 1) * ratio) - offset))
                var sum: Float = 0
                for i in start..<end {
                    if let channel { sum += data[channel][i] }
                    else if format.channelCount == 2 { sum += (data[0][i] + data[1][i]) / 2 }
                    else { sum += data[0][i] }
                }
                out[written] = sum / Float(end - start)
                written += 1
                sample += 1
            }
            target.frameLength = AVAudioFrameCount(written)
            try output.write(from: target)
        }
    }
}

extension SpeechFrameworkRecognizer {
    func localDemonstration(_ url: URL) async throws -> SpeechTranscript {
        guard SFSpeechRecognizer(locale: Locale(identifier: "en-US"))?.supportsOnDeviceRecognition == true else {
            throw SpeakingError.speechRecognitionUnavailable
        }
        return try await LocalImportRetry.recognize(url) { file in
            try await self.transcribe(audioURL: file, targetSentence: "", localOnly: true)
        }
    }
}
