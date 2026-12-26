# Design：speaking-practice 口语孩子自执行练习模式

## Context

见 `proposal.md`（Why）。当前口语跟读（已归档 `speaking-assessment`、`speaking-honest-feedback`）在结果页展示等级、"已确认 X/Y 词"、逐词状态与建议；`DemonstrationPlayer` 只能以正常速度播放整句示范或回退 TTS；`SpeakingSample` 只有整句示范音频（`demo-01..03.m4a`），没有词或语块级音频。用户已确认本 change 的范围边界：**入口只在口语评测结果页**；**分块与词卡只引导听读，不录音识别、不判对错**；最后可选"整句再测一次"复用现有评测。

既有约束：iOS 17.0+、SwiftUI + `@Observable` MVVM、XcodeGen、无第三方依赖、不新增权限键、回复与文档用中文。

## Goals / Non-Goals

**Goals:**

- 把一次评测结果转成孩子可独立照做的练习步骤（分块 → 词卡/整句），无需家长确认
- 纯函数生成练习计划与流程状态机，规则与文案集中常量、可单测
- 慢速循环示范与词卡发音可靠停止（下一步/离开/后台/互斥）
- 未确认词延续诚实口径：只标"没听清（本次未评）"，在话术中绝不说成读错
- 入口与"整句再测"复用现有评测，不改既有评分/建议/收敛语义

**Non-Goals:**

- 分块/词卡录音识别、对错判定、音素/重音/语调评测
- 大模型话术生成、难度自适应、积分与持久化练习记录
- 错题本入口或数据结构变化、预录词/语块音频资源

## Decisions

1. **练习计划纯函数（`Core/Practice/`）**

   - `PracticeWordCard`：`word: String`、`kind: .weak / .unclear`（颜色与文案区分）、`note: String`（`weak` → "读错或漏读的词"；`unclear` → "没听清（本次未评）"）。
   - `PracticeChunk`：`index: Int`、`text: String`。
   - `PracticePlan`：`sentence: String`、`chunks: [PracticeChunk]`、`wordCards: [PracticeWordCard]`。
   - `PracticePlanBuilder.makePlan(sentence:result:)`：
     - 词卡按 `result.words` 顺序取 `.substituted/.missing` 为 `.weak`、`.unclear` 为 `.unclear`，同词（小写）去重保留首次出现；`.correct` 丢弃。
     - 分块调用 `SentenceChunker.chunk(sentence:)`。
   - 备选：在 View 内即时计算——难测且与文案耦合，故拆分。

2. **分块规则（`SentenceChunker`，启发式常量）**

   - 常量：`singleChunkWordCount = 8`、`minChunkWords = 4`、`maxChunkWords = 8`、`maxChunkCount = 3`、连接词/介词集合（and、but、because、so、or、to、in、on、at、with、under、by、for、of、from、near、into）。
   - 规则：按空白分词；词数 ≤ 8 直接整句一个块；否则 `chunkCount = min(3, max(2, ceil(count / 8)))`，在 `round(i * count / chunkCount)` 附近 ±2 个位置优先选择"上一词以逗号/句读结尾或下一词为连接词/介词"的位置，否则用等分点；切出的块非空且保持原词序与原有大小写。
   - 备选：NLP/语义意群切分——无第三方且超出本次范围；固定等分——会把 `to school` 拆开，连接词优先更自然。

3. **练习流程状态机（`PracticeFlow`，纯 struct）**

   - `Step: .wordCard(index) / .chunk(index) / .finished`；初始化：有词卡从 `.wordCard(0)` 开始，否则 `.chunk(0)`。
   - 操作：`completeCurrent()`、`skipCurrent()`（都前进到下一步，只有 `complete` 计入已练数）、`moveToChunk(_:)`、`moveToCard(_:)`、`backToPreviousChunk()`；同时维护 `completedCardIndices`、`completedChunkIndices`、`visited` 语义。
   - 词卡全部完成后进入 `.chunk(0)`；语块可任意跳转与回听；最后一步完成/跳过后进入 `.finished`。
   - `PracticeSummary`：`practicedCardCount`、`totalCardCount`、`practicedChunkCount`、`totalChunkCount`。

4. **话术模板（`PracticeScriptBuilder`，纯函数）**

   - 每一步产出 `childTask`（面向孩子的一句话）与 `parentScript`（可折叠的家长话术模板）。
   - 语块：孩子任务"听一遍慢速示范，再自己读一遍"；家长话术提示先听后读、可分段再读。
   - 词卡：薄弱词话术"这个词上次读得不够准确，可以放慢速度再读一遍"；未确认词话术"这个词上次系统没听清（本次未评），不是读错；靠近一点、在安静环境再读一遍就好"。
   - 常量保证不出现"读错"用在未确认词上、不出现"家长确认后才能继续"；不调用大模型（本地模板，符合无网络回退原则）。

5. **慢速循环示范与词卡发音（`Core/Speech/PracticeAudioPlayer.swift`）**

   - 新增 `@MainActor protocol PracticeAudioPlaying`：`isPlaying`、`playSentence(audioURL:text:slow:loop:)`、`playWord(_:)`、`stop()`；由 `PracticeAudioPlayer`（`AVAudioPlayer` + `AVSpeechSynthesizer`）实现，不改动既有 `DemonstrationPlayer` 以免影响口语评测页与其测试。
   - 整句/带音频段：`AVAudioPlayer.enableRate = true`、`rate = slowRate (0.75)`、`numberOfLoops = loop ? -1 : 0`；加载失败回退 TTS。
   - 语块（无独立音频）：慢速 TTS（`utterance.rate = ttsSlowRate (0.35)`）；`loop` 为真时在 `didFinish` 回调中重新播报，直到 `stop()`（用 `loopEnabled` 标记防止停止后重播）。
   - 词卡：慢速 TTS 读单词（`rate = 0.35`），不循环。
   - 每次 `play*` 先 `stop()` 保证同一时刻只播放一个音频；`AVAudioSession` 沿用 `.playback`，配置失败时仍尝试播放。

6. **`PracticeViewModel`（`@MainActor @Observable`）与 `PracticeView`**

   - ViewModel 持有 `plan: PracticePlan`、`flow: PracticeFlow`、`audioPlayer: PracticeAudioPlaying`、`demoAudioURL: URL?`、`isParentScriptExpanded`（切步骤时复位为 false）。
   - 动作：`playCurrentDemonstration()`（语块/整句：`playSentence(text:slow:loop:)`；整句完成页可播放整句示范并传 `demoAudioURL`；词卡：`playWord`）、`stopDemonstration()`、`completeCurrentStep()`、`skipCurrentStep()`、`goToChunk(_:)`、`goToPreviousChunk()`、`goToCard(_:)`、`toggleParentScript()`、`cancelAll()`；除播放类动作外，切步骤前先 `stop()`。
   - 视图：`Features/SpeakingPractice/PracticeView`（不另套 `NavigationStack`，由口语跟读页 push）。内容：顶部进度（词卡 i/n 或语块 i/n）→ 孩子任务大字卡 → 主操作区（听/我再读/下一块/跳过；语块可点选任意块与上一块）→ 可折叠 `DisclosureGroup`"家长话术" → 完成页（摘要 + "整句再测一次" + "返回口语跟读"）。
   - 监听 `scenePhase`：非 `.active` 时调用 `stopDemonstration()`；`onDisappear` 调用 `cancelAll()`。
   - 不注入录音/语音识别依赖，从类型层面保证分块与词卡不请求麦克风/识别权限。

7. **入口与整句再测集成**

   - `SpeakingAssessmentViewModel` 新增 `var isPracticePresented`、`private(set) var practicePlan: PracticePlan?`、`func startPractice()`（要求 `assessment != nil`，用当前目标句文本 `selectedSample.text` + 当前结果构建计划并置 `isPracticePresented = true`）、`func prepareRetake()`（调用现有 `retryRecording()` 重置为可录音状态）与 `func finishPractice()`（关闭练习，不清结果）。
   - `SpeakingAssessmentView` 结果区新增"开始练习"按钮（仅 `assessment != nil` 且 `practicePlan` 可生成时显示；放在"加入错题本"按钮下方）；`.navigationDestination(isPresented: $viewModel.isPracticePresented)` 推入 `PracticeView(plan:demoAudioURL:onRetake:)`，其中 `demoAudioURL` 取当前目标句的 `selectedSample.demoAudioURL()`（内置或自定义句上传音频）：
     - 完成页"整句再测一次"→ 关闭练习并 `prepareRetake()`，回到现有录音/选文件评测流程（质量前置、重录收敛、等级口径不变）。
     - "返回口语跟读"或导航返回 → 关闭练习，结果保留。
   - 练习过程不写错题本，不改 `MistakeBookStore`。

## 涉及的系统框架与权限（Info.plist 项）

- 框架：AVFoundation（`AVAudioPlayer` 变速/循环、`AVAudioSession`、`AVSpeechSynthesizer` 慢速播报）、SwiftUI、Observation、Foundation；沿用既有 Speech/麦克风仅在"整句再测"回到口语评测时使用。无第三方依赖。
- Info.plist：不新增权限键（沿用 `NSSpeechRecognitionUsageDescription`、`NSMicrophoneUsageDescription`、`NSCameraUsageDescription`）。
- `project.yml`：无需修改（`Core`、`Features` 源目录已覆盖新文件）。

## 并发模型与失败兜底

- `PracticeAudioPlayer`、`PracticeViewModel`、`SpeakingAssessmentViewModel` 均为 `@MainActor`；音频播放与 UI 状态在主线程驱动，无后台写入。
- 播放生命周期：开始新播放前 `stop()`；进入下一步/上一块/任意跳转前 `stop()`；`onDisappear` 与 `scenePhase != .active` 停止；避免后台继续循环。
- 失败兜底：
  - 示范音频无法加载 → 回退慢速 TTS；
  - TTS 循环中用户停止 → `loopEnabled = false`，回调不再重播；
  - 无词卡（全对）→ 直接从语块开始，不展示词卡区；
  - 空目标句 → 不显示"开始练习"入口（`practicePlan` 生成失败）；
  - 没有评测结果 → 入口不渲染，`startPractice()` guard 拒绝；
  - 中途离开 → 仅停止播放并关闭练习页，当前评测结果与建议保留。

## Assumptions

- **A1**：分块规则为启发式（单块 ≤8 词、最多 3 块、连接词/介词优先），不是语义级意群分析；常量集中可调。
- **A2**：语块与单词没有预录音频，示范用慢速 TTS；整句使用当前目标句的示范音频（内置 `demo-XX.m4a` 或自定义目标句的上传音频）变速循环（0.75x），缺音频回退慢速 TTS；不新增内置音频资源。
- **A3**：分块与词卡不录音、不判对错（已与用户确认）；"整句再测"复用现有口语评测；练习不写入错题本。
- **A4**：家长话术与孩子任务全部为本地模板，不调用大模型，不要求家长在场或确认。
- **A5**：练习入口仅放在口语跟读结果页；错题本维持现状不加跳转。
- **A6**：练习进度与摘要只在会话内展示，不持久化；中途退出回到结果页且结果保留。
- **A7**：目标句使用当前选中的目标句（内置 `SpeakingSample` 或用户上传并确认的自定义目标句，来自先行的 `speaking-custom-audio` change）：分块与词卡按该句文本 `selectedSample.text` 生成，整句示范音频取 `selectedSample.demoAudioURL()`（内置 `demo-XX.m4a` 或上传音频），不新增内置样本数据。

## Risks / Trade-offs

- [分块启发式不够自然（如把短语拆开）] → 连接词/介词优先 + 单块阈值，常量可调并单测覆盖短句/长句边界；练习不评分，所以拆得不理想不影响正确性。
- [系统 TTS 发音质量因设备而异] → 仅用于练习示范、不用于评测；整句优先使用现有示范音频；后续可预录词音频扩展。
- [不录音导致孩子走过场] → 完成摘要只呈现已练数量不造假；孩子可回听/任意跳转；最后可"整句再测"得到真实反馈。
- [现有示范播放器被改动引发回归] → 新建 `PracticeAudioPlayer`，不动既有 `DemonstrationPlayer` 与其测试。
- [循环播放未停止造成困扰或耗电] → 所有步骤切换/离开/后台路径统一 `stop()`，ViewModel 单测覆盖停止调用。
- [练习页新增入口影响口语结果区布局] → 以最小行内按钮放在保存按钮下方，不改既有结果展示与管理逻辑。

## Migration Plan

- 无持久化数据与外部接口迁移。
- 主要影响文件：新增 `Core/Practice/`（`PracticePlan`、`SentenceChunker`、`PracticePlanBuilder`、`PracticeFlow`、`PracticeScriptBuilder`）、`Core/Speech/PracticeAudioPlayer.swift`、`Features/SpeakingPractice/`（`PracticeViewModel`、`PracticeView`）；修改 `Features/SpeakingAssessment/SpeakingAssessmentView.swift`、`Features/SpeakingAssessment/SpeakingAssessmentViewModel.swift`；`Tests/` 新增/更新。
- 回滚：移除"开始练习"入口与 `Features/SpeakingPractice/`、`Core/Practice/` 与 `PracticeAudioPlayer`；既有口语评测路径不受影响。

## P0-02 屏测修正

等分点附近优先按标点、主语代词、命名短语起点、连词和介词切分。避免把主语、冠词、介词留在块尾。8 词为目标长度，允许在平均长度附近浮动两词以保留意群。仍最多三块，不修改原文。
