# Design：bootstrap-app 工程骨架

## Context

见 `proposal.md`。当前仓库只有文档与 OpenSpec 规范，没有任何 Swift 代码与工程文件。
本机环境：Xcode 26.3，可用的 iOS 模拟器（iOS 17.2 / 18.0）；`xcodegen` 尚未安装。

## Goals / Non-Goals

**Goals:**

- 用一份 `project.yml` 生成可编译、可安装到真机的 `EnglishCoach.xcodeproj`
- 建立"三功能入口"导航壳与占位视图，为后续 3 个功能 change 提供挂载点
- 提前写入三项隐私权限用途文案，避免后续功能临时改工程配置

**Non-Goals:**

- 不实现任何拍照、录音、识别、AI 调用、持久化逻辑
- 不引入第三方依赖（SPM 暂为空）
- 不定稿视觉样式（颜色、图标、启动页可后续调整）

## Decisions

1. **工程生成方式：XcodeGen + 显式 Info.plist**
   - `project.yml` 定义 App target `EnglishCoach` 与测试 target `EnglishCoachTests`（Swift Testing）。
   - 关闭 `GENERATE_INFOPLIST_FILE`，改为显式 `Resources/Info.plist`（`INFOPLIST_FILE`），便于审阅与断言三项权限键。
   - 备选：手改 `project.pbxproj`（易损坏、违反 AGENTS 约定，放弃）；纯 Swift Package（不便真机签名与演示，放弃）。
2. **部署目标与语言模式**：`IPHONEOS_DEPLOYMENT_TARGET = 17.0`，`SWIFT_VERSION = 5.0`（Swift 5 语言模式，避免在骨架阶段引入严格并发标注成本，后续可升级）。
3. **导航结构**：`AppTab` 枚举（`homeworkExplain` / `speakingAssessment` / `mistakeBook`）+ `@MainActor @Observable final class AppRouter`（`selectedTab` 默认 `homeworkExplain`）+ `RootTabView` 使用 `TabView(selection:)`。
   - 根视图用 `@State private var router = AppRouter()` 持有状态，符合"视图依赖状态"约定。
   - 备选：`NavigationStack` 多级页面（MVP 入口少，底部 Tab 更直接，后续功能内部各自用 `NavigationStack`）。
4. **占位视图**：每个功能一个 `XxxPlaceholderView`，内容用系统 `ContentUnavailableView`（标题 + 一句话"功能开发中"说明），不放任何按钮，满足"无可点击但无响应的控件"。
5. **目录落点**：
   - `App/`：`EnglishCoachApp.swift`、`RootTabView.swift`、`AppRouter.swift`、`AppTab.swift`
   - `Features/HomeworkExplain/`、`Features/SpeakingAssessment/`、`Features/MistakeBook/`：各放一个占位视图
   - `Resources/Info.plist`、`Tests/`：测试
   - `Core/` 暂不创建，等共享代码（网络、音频）出现时再建，避免空目录。

### 涉及的系统框架与权限（Info.plist 项）

- 框架：本 change 仅使用 **SwiftUI**（含 `TabView`、`ContentUnavailableView`）。后续 change 预计涉及 AVFoundation、Vision、Speech、PhotosUI、SwiftData。
- Info.plist 权限键（本 change 写入）：
  - `NSCameraUsageDescription`：用于拍摄孩子英语作业题目以便讲解
  - `NSMicrophoneUsageDescription`：用于录制孩子跟读英语的发音并给出评测
  - `NSSpeechRecognitionUsageDescription`：用于把孩子的英语朗读转成文字以进行跟读评测

### 并发模型与失败兜底

- UI 与路由：`AppRouter` 标注 `@MainActor`，使用 Observation（`@Observable`）。
- 本 change 无异步任务、无网络请求、无文件写入，因此不存在失败路径；后续功能 change 需各自说明 `Task` 取消与降级策略（如本地识别不可用时回退网络识别）。

### Assumptions

- **A1**：`xcodegen` 未安装，apply 阶段先执行 `brew install xcodegen`（如网络受限则改用 `mint run yonaskolb/XcodeGen`），再 `xcodegen generate`。实际执行时本机旧版 Homebrew 不支持 macOS 27.0，先改用 GitHub Release 官方二进制 `xcodegen 2.49.1`；随后 Homebrew 已修复并通过 `brew install xcodegen` 安装 2.49.1，`xcodegen` 现已在 PATH 中。
- **A2**：Bundle ID 暂用 `com.example.englishcoach`，可在正式交付前统一修改（只改 `project.yml`）。
- **A3**：真机运行时由用户在 Xcode 中选择签名 Team，`DEVELOPMENT_TEAM` 不写入仓库。
- **A4**：产品名与正式文案待定，本 change 使用"拍照讲题 / 口语跟读 / 错题本"作为入口名。

## Risks / Trade-offs

- [本机缺少 xcodegen] → apply 阶段第一步安装并验证 `xcodegen generate` 成功
- [手写 Info.plist 漏键或格式错误] → 用 `plutil -lint` 与构建后 `plutil -p` 断言三个键存在
- [占位页被误认为成品] → 占位文案明确写"功能开发中"
- [Swift 5 语言模式后续切 Swift 6 有迁移成本] → 代码保持简单、状态类集中标注 `@MainActor`，便于将来切换
