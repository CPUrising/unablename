import SwiftUI

struct RootTabView: View {
    @Bindable var router: AppRouter

    var body: some View {
        TabView(selection: $router.selectedTab) {
            HomeworkExplainPlaceholderView()
                .tabItem {
                    Label(AppTab.homeworkExplain.title, systemImage: AppTab.homeworkExplain.systemImage)
                }
                .tag(AppTab.homeworkExplain)

            SpeakingAssessmentPlaceholderView()
                .tabItem {
                    Label(AppTab.speakingAssessment.title, systemImage: AppTab.speakingAssessment.systemImage)
                }
                .tag(AppTab.speakingAssessment)

            MistakeBookPlaceholderView()
                .tabItem {
                    Label(AppTab.mistakeBook.title, systemImage: AppTab.mistakeBook.systemImage)
                }
                .tag(AppTab.mistakeBook)
        }
    }
}
