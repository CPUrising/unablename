import Foundation

enum SpeakingSampleSource: Equatable {
    case bundled(audioName: String, audioExtension: String)
    case custom(audioURL: URL)
}

struct SpeakingSample: Identifiable, Equatable {
    let id: String
    let text: String
    let source: SpeakingSampleSource
    let customID: UUID?
    let fileName: String
    let duration: TimeInterval?
    var origin: SentenceOrigin?
    var defaultTitle: String { origin?.title(file: fileName) ?? fileName }

    init(
        id: String,
        text: String,
        demoAudioName: String,
        demoAudioExtension: String,
        duration: TimeInterval? = nil
    ) {
        self.id = id
        self.text = text
        self.source = .bundled(audioName: demoAudioName, audioExtension: demoAudioExtension)
        self.customID = nil
        self.fileName = "\(demoAudioName).\(demoAudioExtension)"
        self.duration = duration
    }

    static func customKey(_ id: UUID) -> String { "custom-\(id.uuidString)" }

    init(
        customID: UUID,
        text: String,
        audioURL: URL,
        fileName: String,
        duration: TimeInterval? = nil,
        origin: SentenceOrigin? = nil
    ) {
        self.origin = origin
        self.id = Self.customKey(customID)
        self.text = text
        self.source = .custom(audioURL: audioURL)
        self.customID = customID
        self.fileName = fileName
        self.duration = duration
    }

    var isCustom: Bool {
        if case .custom = source { return true }
        return false
    }

    func demoAudioURL(in bundle: Bundle = .main) -> URL? {
        switch source {
        case .bundled(let audioName, let audioExtension):
            bundle.url(forResource: audioName, withExtension: audioExtension)
        case .custom(let audioURL):
            audioURL
        }
    }
}

enum SpeakingSamples {
    static let all: [SpeakingSample] = [
        SpeakingSample(
            id: "speaking-01",
            text: "I usually go to school by bike.",
            demoAudioName: "demo-01",
            demoAudioExtension: "m4a",
            duration: bundledDuration(name: "demo-01", fileExtension: "m4a")
        ),
        SpeakingSample(
            id: "speaking-02",
            text: "The cat is sleeping under the tree.",
            demoAudioName: "demo-02",
            demoAudioExtension: "m4a",
            duration: bundledDuration(name: "demo-02", fileExtension: "m4a")
        ),
        SpeakingSample(
            id: "speaking-03",
            text: "Can you show me the way to the library?",
            demoAudioName: "demo-03",
            demoAudioExtension: "m4a",
            duration: bundledDuration(name: "demo-03", fileExtension: "m4a")
        ),
    ]

    private static func bundledDuration(name: String, fileExtension: String) -> TimeInterval? {
        guard let url = Bundle.main.url(forResource: name, withExtension: fileExtension) else {
            return nil
        }
        return AudioFileValidator.duration(of: url)
    }
}

extension SpeakingSample {
    func resembles(text candidate: String, file: String, seconds: TimeInterval) -> Bool {
        let sentence = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        if !sentence.isEmpty && text.caseInsensitiveCompare(sentence) == .orderedSame { return true }
        guard let duration, !file.isEmpty else { return false }
        return fileName.caseInsensitiveCompare(file) == .orderedSame && abs(duration - seconds) <= 1
    }
}
