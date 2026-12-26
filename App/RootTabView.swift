import SwiftUI

struct RootTabView: View {
    @State private var history = LearningHistory(samples: CustomSampleStore())
    @Environment(LearningFolderStore.self) private var folders
    @Bindable var router: AppRouter
    @Environment(MistakeBookStore.self) private var mistakeStore

    var body: some View {
        TabView(selection: $router.selectedTab) {
            HomeworkExplainView(mistakeBook: mistakeStore, history: history)
                .tint(nil)
                .tabItem {
                    Label(AppTab.homeworkExplain.title, systemImage: AppTab.homeworkExplain.systemImage)
                }
                .tag(AppTab.homeworkExplain)

            SpeakingAssessmentView(mistakeBook: mistakeStore, history: history)
                .tint(nil)
                .tabItem {
                    Label(AppTab.speakingAssessment.title, systemImage: AppTab.speakingAssessment.systemImage)
                }
                .tag(AppTab.speakingAssessment)

            MistakeBookView(history: history)
                .tint(nil)
                .tabItem {
                    Label(AppTab.mistakeBook.title, systemImage: AppTab.mistakeBook.systemImage)
                }
                .tag(AppTab.mistakeBook)
        }
        .tint(CoachTheme.accent)
        .onChange(of: history.samples.records.map(\.id), initial: true) { _, _ in
            folders.reconcileAudio(history.samples)
        }
    }
}
