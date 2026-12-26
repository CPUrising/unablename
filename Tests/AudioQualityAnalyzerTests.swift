import AVFoundation
import Foundation
import Testing
@testable import EnglishCoach

struct AudioQualityAnalyzerTests {
    private let sampleRate: Double = 16_000

    private func writeSyntheticAudio(
        name: String,
        segments: [(duration: TimeInterval, amplitude: Float)]
    ) throws -> URL {
        let format = try #require(
            AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false)
        )
        let totalFrames = segments.reduce(0) { $0 + Int(($1.duration * sampleRate).rounded()) }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("audio-quality-\(name)-\(UUID().uuidString).caf")
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        let buffer = try #require(
            AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(totalFrames))
        )
        buffer.frameLength = AVAudioFrameCount(totalFrames)
        let channel = try #require(buffer.floatChannelData?[0])

        var frame = 0
        for segment in segments {
            let frames = Int((segment.duration * sampleRate).rounded())
            for index in 0..<frames {
                let phase = 2 * Double.pi * 400 * Double(index) / sampleRate
                channel[frame] = segment.amplitude * Float(sin(phase))
                frame += 1
            }
        }
        try file.write(from: buffer)
        return url
    }

    @Test("时长与音量正常判定为合格")
    func acceptableAudio() throws {
        let url = try writeSyntheticAudio(name: "ok", segments: [(1.0, 0.1)])
        defer { try? FileManager.default.removeItem(at: url) }

        let metrics = try #require(AudioQualityAnalyzer.measure(url: url))
        #expect(abs(metrics.duration - 1.0) < 0.01)
        #expect(metrics.rmsDBFS > AudioQualityAnalyzer.quietRMSDBFS)
        #expect(metrics.silenceRatio == 0)
        #expect(AudioQualityAnalyzer.analyze(url: url) == .acceptable)
    }

    @Test("时长过短判定为过短")
    func tooShortAudio() throws {
        let url = try writeSyntheticAudio(name: "short", segments: [(0.2, 0.1)])
        defer { try? FileManager.default.removeItem(at: url) }

        let metrics = try #require(AudioQualityAnalyzer.measure(url: url))
        #expect(metrics.duration < AudioQualityAnalyzer.minDuration)
        #expect(AudioQualityAnalyzer.analyze(url: url) == .tooShort)
    }

    @Test("整体音量偏低判定为音量过低")
    func tooQuietAudio() throws {
        let url = try writeSyntheticAudio(name: "quiet", segments: [(0.3, 0.012), (0.7, 0.0015)])
        defer { try? FileManager.default.removeItem(at: url) }

        let metrics = try #require(AudioQualityAnalyzer.measure(url: url))
        #expect(abs(metrics.silenceRatio - 0.7) < 0.001)
        #expect(metrics.rmsDBFS < AudioQualityAnalyzer.quietRMSDBFS)
        #expect(AudioQualityAnalyzer.analyze(url: url) == .tooQuiet)
    }

    @Test("大部分时间静音判定为大段静音")
    func mostlySilentAudio() throws {
        let url = try writeSyntheticAudio(name: "silent", segments: [(0.9, 0), (0.1, 0.1)])
        defer { try? FileManager.default.removeItem(at: url) }

        let metrics = try #require(AudioQualityAnalyzer.measure(url: url))
        #expect(metrics.silenceRatio > AudioQualityAnalyzer.maxSilenceRatio)
        #expect(AudioQualityAnalyzer.analyze(url: url) == .mostlySilent)
    }

    @Test("阈值边界按常量判定")
    func classifyBoundaries() {
        #expect(
            AudioQualityAnalyzer.classify(.init(duration: 0.5, rmsDBFS: -45, silenceRatio: 0.7)) == .acceptable
        )
        #expect(
            AudioQualityAnalyzer.classify(.init(duration: 0.49, rmsDBFS: 0, silenceRatio: 0)) == .tooShort
        )
        #expect(
            AudioQualityAnalyzer.classify(.init(duration: 1.0, rmsDBFS: -40, silenceRatio: 0.71)) == .mostlySilent
        )
        #expect(
            AudioQualityAnalyzer.classify(.init(duration: 1.0, rmsDBFS: -45.1, silenceRatio: 0.2)) == .tooQuiet
        )
    }
}
