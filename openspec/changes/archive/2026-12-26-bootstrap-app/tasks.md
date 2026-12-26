# Tasks：bootstrap-app 工程骨架与三功能入口

## 1. 工程描述与生成

- [x] 1.1 确认或安装 XcodeGen（`which xcodegen` 不存在则 `brew install xcodegen`），验证 `xcodegen --version` 正常输出版本号。
- [x] 1.2 编写 `project.yml`（App target `EnglishCoach`、测试 target `EnglishCoachTests`、部署目标 iOS 17.0、Swift 5 语言模式、`INFOPLIST_FILE = Resources/Info.plist`、关闭 `GENERATE_INFOPLIST_FILE`），验证 `xcodegen generate` 成功生成 `EnglishCoach.xcodeproj`。
- [x] 1.3 新增 `.gitignore`（忽略 `*.xcodeproj`、`DerivedData/`、`Config/Secrets.xcconfig`、`.DS_Store`），验证文件内容包含以上四项。

## 2. 权限文案与占位视图

- [x] 2.1 创建 `Resources/Info.plist`（基础 Bundle 键 + `NSCameraUsageDescription`、`NSMicrophoneUsageDescription`、`NSSpeechRecognitionUsageDescription` 三条中文用途文案），验证 `plutil -lint Resources/Info.plist` 通过且 `plutil -p` 可看到三个键。
- [x] 2.2 新增 `App/AppTab.swift`：定义 `homeworkExplain`、`speakingAssessment`、`mistakeBook` 三个 case（含入口标题与 SF Symbol）并给出 `allCases` 顺序，验证工程可编译。
- [x] 2.3 新增 `App/AppRouter.swift`：`@MainActor @Observable final class AppRouter`，`selectedTab` 默认值为 `.homeworkExplain`，验证工程可编译。
- [x] 2.4 新增三个占位视图 `Features/HomeworkExplain/HomeworkExplainPlaceholderView.swift`、`Features/SpeakingAssessment/SpeakingAssessmentPlaceholderView.swift`、`Features/MistakeBook/MistakeBookPlaceholderView.swift`，使用 `ContentUnavailableView` 且文案说明"功能开发中"、不含按钮，验证工程可编译。
- [x] 2.5 新增 `App/RootTabView.swift`（`TabView(selection:)` 绑定 `AppRouter.selectedTab`，渲染三个入口与对应占位视图）与 `App/EnglishCoachApp.swift`（`@main`，用 `@State` 持有 `AppRouter`），验证 iOS 模拟器构建通过：`xcodebuild -project EnglishCoach.xcodeproj -scheme EnglishCoach -destination 'platform=iOS Simulator,name=iPhone 16' build`。

## 3. 单元测试

- [x] 3.1 新增 `Tests/AppRouterTests.swift`（Swift Testing），覆盖：`AppTab.allCases` 为三个入口且顺序为拍照讲题、口语跟读、错题本；`AppRouter().selectedTab` 默认为 `.homeworkExplain`；切换后 `selectedTab` 更新，验证 `xcodebuild test` 全部通过。
- [x] 3.2 确认测试 target 的 Scheme 包含在 `project.yml` 中并可被 `xcodebuild test -scheme EnglishCoach` 自动执行，验证测试输出包含通过的用例数。

## 4. 构建产物与真机验证

- [x] 4.1 对模拟器构建产物执行 `plutil -p <EnglishCoach.app>/Info.plist`，验证三项权限键存在且值为中文非空文案。
- [x] 4.2 在 iOS 模拟器或真机安装启动应用，验证首屏默认选中"拍照讲题"、底部有三个入口、依次点击可切换到"口语跟读"与"错题本"且主内容区显示对应占位说明。

## Workflow follow-up

- 4.2 由用户在真机确认后，再执行归档（`/opsx-archive bootstrap-app`）把增量规范合并进 `openspec/specs/app-shell/spec.md`。
