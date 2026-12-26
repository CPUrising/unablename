import SwiftUI

struct SpeakingAssessmentPlaceholderView: View {
    var body: some View {
        ContentUnavailableView(
            "口语跟读",
            systemImage: "waveform",
            description: Text("功能开发中：录制孩子跟读英语的发音，并给出流利度评分与纠正建议。")
        )
    }
}
