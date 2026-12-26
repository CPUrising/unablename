import SwiftUI

struct HomeworkExplainPlaceholderView: View {
    var body: some View {
        ContentUnavailableView(
            "拍照讲题",
            systemImage: "camera.viewfinder",
            description: Text("功能开发中：拍照识别英语作业题目，并逐步讲解解题思路。")
        )
    }
}
