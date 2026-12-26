import AVFoundation
import Foundation
import Speech

struct RecordingOutput: Equatable {
    let url: URL
    let duration: TimeInterval
}

@MainActor
protocol AudioRecording: AnyObject {
    func requestPermissions() async -> Bool
    func start() async throws
    func stop() async -> RecordingOutput?
    func cancel()
}

@MainActor
final class SystemAudioRecorder: AudioRecording {
    private var recorder: AVAudioRecorder?
    private var recordingURL: URL?

    func requestPermissions() async -> Bool {
        let microphoneGranted = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
        guard microphoneGranted else { return false }

        let speechStatus = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        return speechStatus == .authorized
    }

    func start() async throws {
        guard AVAudioApplication.shared.recordPermission == .granted,
              SFSpeechRecognizer.authorizationStatus() == .authorized else {
            throw SpeakingError.permissionDenied
        }

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true)
        } catch {
            throw SpeakingError.recordingFailed(error.localizedDescription)
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("speaking-recording-\(UUID().uuidString).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100.0,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]

        do {
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            guard recorder.prepareToRecord(), recorder.record(forDuration: 60) else {
                try? FileManager.default.removeItem(at: url)
                throw SpeakingError.recordingFailed("无法开始录音")
            }
            self.recorder = recorder
            self.recordingURL = url
        } catch let error as SpeakingError {
            throw error
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw SpeakingError.recordingFailed(error.localizedDescription)
        }
    }

    func stop() async -> RecordingOutput? {
        guard let recorder, let url = recordingURL else { return nil }
        let duration = recorder.currentTime
        recorder.stop()
        self.recorder = nil
        self.recordingURL = nil

        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            // 会话停用失败不影响本次录音结果
        }
        return RecordingOutput(url: url, duration: duration)
    }

    func cancel() {
        recorder?.stop()
        recorder = nil
        if let recordingURL {
            try? FileManager.default.removeItem(at: recordingURL)
        }
        recordingURL = nil
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            // 忽略会话停用失败
        }
    }
}
