import SwiftUI

struct RootTabView: View {
    @Bindable var router: AppRouter
    @Environment(MistakeBookStore.self) private var mistakeStore

    var body: some View {
        TabView(selection: $router.selectedTab) {
            HomeworkExplainView(mistakeBook: mistakeStore)
                .tabItem {
                    Label(AppTab.homeworkExplain.title, systemImage: AppTab.homeworkExplain.systemImage)
                }
                .tag(AppTab.homeworkExplain)

            SpeakingAssessmentView(mistakeBook: mistakeStore)
                .tabItem {
                    Label(AppTab.speakingAssessment.title, systemImage: AppTab.speakingAssessment.systemImage)
                }
                .tag(AppTab.speakingAssessment)

            MistakeBookView()
                .tabItem {
                    Label(AppTab.mistakeBook.title, systemImage: AppTab.mistakeBook.systemImage)
                }
                .tag(AppTab.mistakeBook)
        }
    }
}
