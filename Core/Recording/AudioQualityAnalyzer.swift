import AVFoundation
import Foundation

enum AudioQualityResult: String, Equatable, Codable, Sendable {
    case acceptable
    case tooShort
    case tooQuiet
    case mostlySilent
}

struct AudioQualityMetrics: Equatable, Codable, Sendable {
    let duration: TimeInterval
    let rmsDBFS: Double
    let silenceRatio: Double
}

/// 评分前的录音质量前置检查：时长、整体 RMS 与静音窗口占比。
/// 只用于拦下明显无法评分的音频，阈值集中在常量并可用样本校准。
enum AudioQualityAnalyzer {
    static let minDuration: TimeInterval = 0.5
    static let quietRMSDBFS: Double = -45
    static let silenceThresholdDBFS: Double = -50
    static let maxSilenceRatio: Double = 0.7
    static let windowDuration: TimeInterval = 0.02

    static func classify(_ metrics: AudioQualityMetrics) -> AudioQualityResult {
        if metrics.duration < minDuration {
            return .tooShort
        }
        if metrics.silenceRatio > maxSilenceRatio {
            return .mostlySilent
        }
        if metrics.rmsDBFS < quietRMSDBFS {
            return .tooQuiet
        }
        return .acceptable
    }

    static func analyze(url: URL) -> AudioQualityResult {
        guard let metrics = measure(url: url) else {
            return .acceptable
        }
        return classify(metrics)
    }

    static func measure(url: URL) -> AudioQualityMetrics? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let format = file.processingFormat
        let sampleRate = format.sampleRate
        guard sampleRate > 0, file.length > 0 else { return nil }
        let duration = Double(file.length) / sampleRate

        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else { return nil }

        let channelCount = max(1, Int(format.channelCount))
        let windowSamples = max(1, Int(sampleRate * windowDuration))
        let silentAmplitude = pow(10.0, silenceThresholdDBFS / 20.0)

        var totalSumSquares = 0.0
        var totalSamples = 0
        var windowSumSquares = 0.0
        var windowSampleCount = 0
        var windowCount = 0
        var silentWindowCount = 0

        func closeWindow() {
            guard windowSampleCount > 0 else { return }
            let rms = (windowSumSquares / Double(windowSampleCount)).squareRoot()
            windowCount += 1
            if rms < silentAmplitude {
                silentWindowCount += 1
            }
            windowSumSquares = 0
            windowSampleCount = 0
        }

        while true {
            do {
                try file.read(into: buffer, frameCount: buffer.frameCapacity)
            } catch {
                break
            }
            let frames = Int(buffer.frameLength)
            guard frames > 0, let channelData = buffer.floatChannelData else { break }

            for frame in 0..<frames {
                var mono: Float = 0
                for channel in 0..<channelCount {
                    mono += channelData[channel][frame]
                }
                mono /= Float(channelCount)
                let square = Double(mono) * Double(mono)
                totalSumSquares += square
                totalSamples += 1
                windowSumSquares += square
                windowSampleCount += 1
                if windowSampleCount >= windowSamples {
                    closeWindow()
                }
            }
        }
        closeWindow()

        guard totalSamples > 0, windowCount > 0 else { return nil }
        let rms = (totalSumSquares / Double(totalSamples)).squareRoot()
        let rmsDBFS = rms > 0 ? 20 * log10(rms) : -120
        let silenceRatio = Double(silentWindowCount) / Double(windowCount)
        return AudioQualityMetrics(
            duration: duration,
            rmsDBFS: rmsDBFS,
            silenceRatio: silenceRatio
        )
    }
}
