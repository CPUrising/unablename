import Foundation

enum AppTab: String, CaseIterable, Identifiable {
    case homeworkExplain
    case speakingAssessment
    case mistakeBook

    var id: String { rawValue }

    var title: String {
        switch self {
        case .homeworkExplain:
            "拍照讲题"
        case .speakingAssessment:
            "口语跟读"
        case .mistakeBook:
            "错题本"
        }
    }

    var systemImage: String {
        switch self {
        case .homeworkExplain:
            "camera.viewfinder"
        case .speakingAssessment:
            "waveform"
        case .mistakeBook:
            "book"
        }
    }
}
