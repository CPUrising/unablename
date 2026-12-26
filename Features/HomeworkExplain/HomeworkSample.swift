import UIKit

struct HomeworkSample: Identifiable, Equatable {
    let id: String
    let title: String
    let imageName: String
    var preview: String = ""
}

enum HomeworkSamples {
    static let all: [HomeworkSample] = [
        HomeworkSample(id: "sample-01", title: "一般现在时填空", imageName: "sample-01", preview: "She ____ (go) to school by bike every day."),
        HomeworkSample(id: "sample-02", title: "阅读理解", imageName: "sample-02", preview: "When does Tom go to school?"),
        HomeworkSample(id: "sample-03", title: "连词成句", imageName: "sample-03", preview: "is / this / my / new / book / ."),
    ]

    static func image(for sample: HomeworkSample) -> UIImage? {
        UIImage(named: sample.imageName)
    }
}
