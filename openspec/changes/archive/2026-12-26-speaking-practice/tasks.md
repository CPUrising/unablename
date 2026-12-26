# Tasks：speaking-practice 口语孩子自执行练习模式

## 1. 练习计划与纯函数（Core/Practice）

- [x] 1.1 新建 `Core/Practice/PracticePlan.swift`（`PracticeChunk`、`PracticeWordCard`、`PracticePlan`、`PracticeSummary`）与 `Core/Practice/SentenceChunker.swift`（阈值常量、连接词/介词优先切分）；新增 `Tests/SentenceChunkerTests.swift` 覆盖短句整句、长句 2–3 块、连接词优先、无空块与大小写保持并通过。
- [x] 1.2 新建 `Core/Practice/PracticePlanBuilder.swift`：按 `result.words` 顺序生成薄弱词/未确认词卡（小写去重、文案区分"读错或漏读的词"与"没听清（本次未评）"），空目标句返回 nil；新增 `Tests/PracticePlanBuilderTests.swift` 覆盖混合状态、全对无词卡、空句与去重并通过。
- [x] 1.3 新建 `Core/Practice/PracticeFlow.swift`：步骤状态机（有/无词卡起点、完成/跳过推进、任意跳转、上一块、进入完成态与摘要计数）；新增 `Tests/PracticeFlowTests.swift` 覆盖各路径并通过。
- [x] 1.4 新建 `Core/Practice/PracticeScriptBuilder.swift`：孩子任务与家长话术本地模板（未确认词不表述为读错、不出现家长确认后才能继续的措辞）；新增 `Tests/PracticeScriptBuilderTests.swift` 覆盖语块、薄弱词卡、未确认词卡与禁用措辞检查并通过。

## 2. 练习音频播放（Core/Speech）

- [x] 2.1 新增 `Core/Speech/PracticeAudioPlayer.swift`：定义 `PracticeAudioPlaying` 协议并实现 `PracticeAudioPlayer`（整句音频 0.75x 慢速循环、加载失败回退慢速 TTS、语块/单词慢速 TTS、循环停止防重播、播放互斥先停再播）；新增 `Tests/PracticeAudioPlayerTests.swift` 覆盖 `stop()` 后 `isPlaying == false` 且重复播放/停止不崩溃并通过。
- [x] 2.2 确认 `PracticeAudioPlayer` 提供整句（含 demoURL）、语块文本与单词三种播放入口且缺音频走 TTS；运行 `xcodegen generate` 后模拟器构建通过。

## 3. 练习 ViewModel（Features/SpeakingPractice）

- [x] 3.1 新建 `Features/SpeakingPractice/PracticeViewModel.swift`：持有 plan/flow/audioPlayer/demoAudioURL/isParentScriptExpanded，实现播放、停止、完成、跳过、任意跳转、上一块、话术折叠与 `cancelAll`，切步骤前先停止播放；新增 `Tests/PracticeViewModelTests.swift`（Mock 音频播放器）覆盖词卡与语块的播放参数、切步骤停止、话术折叠复位、任意跳转与完成摘要并通过。
- [x] 3.2 在 `PracticeViewModelTests` 补充"全对无词卡直接进入语块""完成页整句示范带 demoAudioURL、语块示范走慢速循环 TTS"与"练习过程不依赖录音/语音识别"断言并通过。

## 4. 练习页 UI 与入口接线

- [x] 4.1 新建 `Features/SpeakingPractice/PracticeView.swift`：进度、孩子任务大字卡、主操作区（听示范/停止、我再读/下一块/跳过、语块选择与上一块）、可折叠家长话术、完成页（摘要、整句再测一次、返回口语跟读）；`scenePhase` 非 active 与 `onDisappear` 停止播放；验证模拟器构建通过。
- [x] 4.2 为 `SpeakingAssessmentViewModel` 增加 `isPracticePresented`、`practicePlan`、`startPractice()`、`prepareRetake()`、`finishPractice()`，无结果或空目标句时不生成计划；更新 `Tests/SpeakingAssessmentViewModelTests.swift` 覆盖进入练习的计划内容、再测重置与返回保留结果并通过。
- [x] 4.3 在 `SpeakingAssessmentView` 结果区增加"开始练习"按钮与 `navigationDestination` 推入 `PracticeView`，接线"整句再测一次"到 `prepareRetake()`、"返回"保留结果；验证 `xcodegen generate` 后模拟器构建通过并跑通既有口语相关测试。

## 5. 集成验证

- [x] 5.1 运行 `xcodebuild -project EnglishCoach.xcodeproj -scheme EnglishCoach -destination 'platform=iOS Simulator,name=iPhone 16,OS=18.0' test` 全部通过，并确认 `project.yml`/Info.plist 未新增权限键与第三方依赖。
- [ ] 5.2 模拟器端到端验证（涉及屏幕操作的部分交给人执行；如需自动化须用临时副本、不改仓库测试）：从口语结果进入练习、词卡与语块切换/跳过、慢速循环播放与停止、完成页再测与返回保留结果；记录实测结果。
- [x] 5.3 运行 `openspec validate speaking-practice --strict` 通过。

## Workflow follow-up

- 归档 `speaking-practice`：新建 `speaking-practice` 主规范；不改动 `speaking-assessment` 与 `app-shell` 既有需求。
- 归档后更新 `docs/课程任务对齐.md` 演示脚本与功能状态（补充孩子自执行练习模式说明）。

## 6. 屏测修正

- [x] 6.1 修复无标点长句拆开主谓和书名的问题，用屏测样本及其他代词场景回归。

屏测记录：用户截图确认可从结果进入练习并切换语块。分块问题已修复并通过自动回归。按用户指示归档，5.2 其余操作、试听及修复后屏测未收到逐项结论，保留未勾选。
