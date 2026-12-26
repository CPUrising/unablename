import UIKit

struct HomeworkSample: Identifiable, Equatable {
    let id: String
    let title: String
    let imageName: String
}

enum HomeworkSamples {
    static let all: [HomeworkSample] = [
        HomeworkSample(id: "sample-01", title: "一般现在时填空", imageName: "sample-01"),
        HomeworkSample(id: "sample-02", title: "阅读理解", imageName: "sample-02"),
        HomeworkSample(id: "sample-03", title: "连词成句", imageName: "sample-03"),
    ]

    static func image(for sample: HomeworkSample) -> UIImage? {
        UIImage(named: sample.imageName)
    }
}
