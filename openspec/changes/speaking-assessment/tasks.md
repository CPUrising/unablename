# Tasks：speaking-assessment 口语跟读评测

## 1. 目标句资源与示范播放

- [x] 1.1 新增 `Features/SpeakingAssessment/SpeakingSample.swift`（≥ 3 条英文目标句与示范音频名）并用 macOS `say` 生成 `Resources/Samples/Speaking/` 下 ≥ 3 条示范音频，新增 `Tests/SpeakingSampleTests.swift` 验证清单与音频可从 bundle 加载并通过。
- [x] 1.2 新增 `Core/Speech/DemonstrationPlayer.swift`（`DemonstrationPlaying` 协议与 `AVAudioPlayer` 播放/停止实现，音频缺失时回退 `AVSpeechSynthesizer`），验证工程可编译通过。

## 2. 评分算法（纯函数）

- [x] 2.1 新增 `Core/Speaking/WordAligner.swift`（文本归一 + 词级 Levenshtein 对齐，输出 match/substitute/delete/insert 操作），新增 `Tests/WordAlignerTests.swift` 覆盖大小写标点归一、匹配、漏读、替换、多读与确定性并通过。
- [x] 2.2 新增 `Core/Speaking/SpeakingScorer.swift`（完整度/准确度/流利度/总分与逐词结果），新增 `Tests/SpeakingScorerTests.swift` 覆盖满分、漏读、替换、多读、空识别、慢速与停顿扣分并通过。
- [x] 2.3 新增 `Core/Speaking/LocalAdviceBuilder.swift` 按漏读/读错/多读/流利度生成中文建议，新增 `Tests/LocalAdviceBuilderTests.swift` 覆盖各类差异与表现良好场景并通过。

## 3. 录音、语音识别与 AI 建议

- [x] 3.1 新增 `Core/Recording/AudioRecording.swift`（`AudioRecording` 协议与 `AVAudioRecorder` 实现：临时 m4a、60 秒上限、麦克风与语音识别权限检查、停止返回 url 与时长、清理临时文件），验证工程可编译通过。
- [x] 3.2 新增 `Core/Speech/SpeechRecognizing.swift`（协议与 `SpeechTranscript`）和 `SpeechFrameworkRecognizer.swift`（英文 `SFSpeechRecognizer`、`SFSpeechURLRecognitionRequest`、离线优先、提取平均停顿、错误映射），验证工程可编译通过。
- [x] 3.3 在 `Core/LLM/LLMClient.swift` 抽出通用 `streamChat(messages:)` 并让 `streamExplanation` 复用之，在 `Tests/LLMClientTests.swift` 新增通用流式请求与错误映射用例并验证原有用例一并通过。
- [x] 3.4 新增 `Core/Speaking/SpeakingFeedbackPrompt.swift` 与 `SpeakingAdvising.swift`（OpenAI 兼容建议流实现），新增 `Tests/SpeakingFeedbackPromptTests.swift` 验证提示词包含目标句、识别文本、分数与逐词差异并通过。
- [x] 3.5 在 `Core/LLM/LLMClient.swift` 增加模拟器构建默认会话配置（`connectionProxyDictionary = [:]` 禁用系统代理）并让 `OpenAICompatibleLLMClient` 与 `OpenAICompatibleSpeakingAdvisor` 默认使用该会话，补充 `Tests/LLMClientTests.swift` 用例并在模拟器验证 AI 建议不再回退。

## 4. 状态机与页面接入

- [x] 4.1 新增 `Features/SpeakingAssessment/SpeakingAssessmentViewModel.swift`（`@MainActor @Observable`，注入录音/识别/示范播放/建议提供者，管理选句、示范、录音、识别评分、AI 建议流、本地回退与取消），新增 `Tests/SpeakingAssessmentViewModelTests.swift` 覆盖录音→识别→评分→建议、权限拒绝、识别失败、AI 失败回退、重新录音与取消并通过。
- [x] 4.2 新增 `Features/SpeakingAssessment/SpeakingAssessmentView.swift` 展示目标句选择、示范播放、录音与计时、总分与三项分数、逐词标注、建议与错误/权限提示，并替换 `RootTabView` 中占位视图、删除 `SpeakingAssessmentPlaceholderView.swift`，验证 `xcodegen generate` 后模拟器构建通过。
- [x] 4.3 新增 `Core/Recording/AudioFileValidator.swift` 校验音频可读并读取时长，在 `SpeechRecognizing` 增加语音识别授权请求方法，并在 `SpeakingAssessmentViewModel` 增加 `importAudioFile(from:)`（不请求麦克风权限，复制临时文件复用识别/评分/建议并支持取消清理），新增/补充单元测试覆盖有效文件、无效文件、拒绝授权并通过。
- [x] 4.4 在 `SpeakingAssessmentView` 增加"选择录音文件"入口（`fileImporter`，`allowedContentTypes: [.audio]`）与导入失败提示，验证 `xcodegen generate` 后模拟器构建通过。
- [x] 4.5 新增 `Core/Recording/UserAudioPlayer.swift`（`UserAudioPlaying` 协议与 `AVAudioPlayer` 播放/停止/自动结束）并在 `SpeakingAssessmentViewModel` 保存 `userAudioURL`、提供 `toggleUserAudioPlayback()`、与示范朗读互斥及新尝试/离开时清理，补充单元测试覆盖播放/停止、互斥与清理并通过。
- [x] 4.6 在 `SpeakingAssessmentView` 增加"播放我的音频/停止播放我的音频"入口，验证 `xcodegen generate` 与模拟器构建通过。

## 5. 集成验证

- [x] 5.1 在 iPhone 16 模拟器安装启动，验证"口语跟读"页展示 ≥ 3 条目标句、示范播放按钮与录音入口，切换目标句与离开页面会停止播放并取消进行中的任务。
- [x] 5.2 用临时 UI 测试或注入替身验证评分结果页（总分、三项分数、逐词标注、建议或本地回退）与"重新录音"回到可录音态，真机语音识别链路由用户确认。
- [x] 5.3 运行 `xcodebuild -project EnglishCoach.xcodeproj -scheme EnglishCoach -destination 'platform=iOS Simulator,name=iPhone 16,OS=18.0' test` 全部通过，并检查产物 Info.plist 含麦克风/语音识别权限文案与 LLM 配置键、工作区不含真实密钥。
- [x] 5.4 在模拟器安装启动验证"选择录音文件"入口可见且点击可打开文件选择器，并通过单元测试/临时替身验证有效音频文件进入评分结果与无效文件提示路径。
- [x] 5.5 在模拟器选择 `audio-test` 真实音频进入结果页后，验证"播放我的音频/停止播放我的音频"可切换，且重新录音或离开页面后播放入口消失并清理临时音频。

## Workflow follow-up

- 用户在真机确认目标句示范 → 录音 → 识别评分 → AI/本地建议闭环后，执行 `/opsx-archive speaking-assessment` 把增量规范合并进 `openspec/specs/`。
- 归档后更新 `docs/课程任务对齐.md` 状态列（口语跟读已实现、传感器要求 c 满足）。
