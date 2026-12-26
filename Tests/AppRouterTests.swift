import Testing
@testable import EnglishCoach

@MainActor
struct AppRouterTests {
    @Test("AppTab.allCases 按入口顺序返回三个入口")
    func tabOrder() {
        #expect(AppTab.allCases == [.homeworkExplain, .speakingAssessment, .mistakeBook])
        #expect(AppTab.allCases.map(\.title) == ["拍照讲题", "口语跟读", "错题本"])
    }

    @Test("AppRouter 默认选中拍照讲题")
    func defaultSelection() {
        #expect(AppRouter().selectedTab == .homeworkExplain)
    }

    @Test("切换入口后 selectedTab 更新")
    func switchTab() {
        let router = AppRouter()

        router.selectedTab = .speakingAssessment
        #expect(router.selectedTab == .speakingAssessment)

        router.selectedTab = .mistakeBook
        #expect(router.selectedTab == .mistakeBook)
    }
}
