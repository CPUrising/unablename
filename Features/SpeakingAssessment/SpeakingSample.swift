import Foundation

struct SpeakingSample: Identifiable, Equatable {
    let id: String
    let text: String
    let demoAudioName: String
    let demoAudioExtension: String

    func demoAudioURL(in bundle: Bundle = .main) -> URL? {
        bundle.url(forResource: demoAudioName, withExtension: demoAudioExtension)
    }
}

enum SpeakingSamples {
    static let all: [SpeakingSample] = [
        SpeakingSample(
            id: "speaking-01",
            text: "I usually go to school by bike.",
            demoAudioName: "demo-01",
            demoAudioExtension: "m4a"
        ),
        SpeakingSample(
            id: "speaking-02",
            text: "The cat is sleeping under the tree.",
            demoAudioName: "demo-02",
            demoAudioExtension: "m4a"
        ),
        SpeakingSample(
            id: "speaking-03",
            text: "Can you show me the way to the library?",
            demoAudioName: "demo-03",
            demoAudioExtension: "m4a"
        ),
    ]
}
