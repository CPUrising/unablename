import SwiftUI

struct MistakeBookPlaceholderView: View {
    var body: some View {
        ContentUnavailableView(
            "错题本",
            systemImage: "book",
            description: Text("功能开发中：整理孩子的英语错题，并生成学习报告。")
        )
    }
}
