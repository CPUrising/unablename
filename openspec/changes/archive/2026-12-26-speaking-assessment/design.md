# Design：speaking-assessment 口语跟读评测

## Context

见 `proposal.md`。`bootstrap-app` 已提供三入口外壳与麦克风/语音识别权限文案；`homework-explain` 已归档并建立 `Core/` 分层：`Core/LLM` 有 `LLMConfiguration`、`HomeworkPrompt`、`SSEDecoder`、`OpenAICompatibleLLMClient`（`URLSession.bytes(for:)` + SSE），`Core/Speech` 有 `ExplanationSpeaker`。当前 `Features/SpeakingAssessment/` 仅有占位视图，`openspec/specs/` 有 `app-shell` 与 `homework-explain`。

本机环境：macOS 27.0、Xcode 26.3、`xcodegen 2.49.1`；配置的 OpenAI 兼容接口可用；模拟器不具备可靠语音识别能力，真机演示为准。

## Goals / Non-Goals

**Goals:**

- 完成"选目标句 → 听示范 → 录音 → 英文识别 → 对齐评分 → 逐词标注 → 纠正建议"的端到端闭环
- 评分算法（文本归一、词级对齐、三项分数、本地建议）纯函数化、可单测、不依赖 `SFTranscriptionSegment.confidence`
- 录音、识别、示范播放、AI 建议均为可注入协议，状态机可单测；AI 失败有本地建议兜底
- 复用已有 LLM 传输与配置，不重复造网络栈；权限、异常、取消均有明确中文提示

**Non-Goals:**

- 不做逐音素/音标级发音评估、模型训练或发音打分服务
- 不做流式实时字幕、长录音（>60s）与录音文件长期保存
- 不做错题本保存/历史报告（后续 `mistake-book`）
- 不引入第三方音频/识别 SDK，不改部署目标与工程生成方式

## Decisions

1. **目录与职责划分**

   ```
   Core/Speaking/
     SpeakingSample.swift          # 目标句清单与示范音频名（或放 Features）
     WordAligner.swift             # 文本归一 + 词级 Levenshtein 对齐（纯函数）
     SpeakingScorer.swift          # 完整度/准确度/流利度/总分 + 逐词结果（纯函数）
     LocalAdviceBuilder.swift      # 本地规则纠正建议（纯函数）
     SpeakingFeedbackPrompt.swift  # 纠错建议提示词构造（纯函数）
     SpeakingAdvising.swift        # 协议 + OpenAI 兼容建议实现
   Core/Recording/
     AudioRecording.swift          # 协议 + AVAudioRecorder 封装
   Core/Speech/
     SpeechRecognizing.swift       # 协议 + SFSpeechRecognizer 封装
     DemonstrationPlayer.swift     # 示范音频播放（AVAudioPlayer，缺失回退 TTS）
   Features/SpeakingAssessment/
     SpeakingAssessmentViewModel.swift
     SpeakingAssessmentView.swift
     SpeakingSamplePicker.swift 等子视图（按需）
   Resources/Samples/Speaking/     # ≥ 3 条示范音频
   ```

   ViewModel 只依赖协议与纯函数；系统框架实现集中在 `Core/`，测试注入替身。

2. **目标句与示范音频**

   - `SpeakingSample` 静态清单提供 ≥ 3 条小学 3–6 年级难度英文句（如 "I usually go to school by bike." / "The cat is sleeping under the tree." / "Can you show me the way to the library?"），每条含 id、文本、示范音频资源名。
   - 示范音频在实现阶段用 macOS `say` 合成（例如 `say -v Samantha -o Resources/Samples/Speaking/demo-01.m4a --data-format=aac ...`）后入 `Resources`；`DemonstrationPlayer` 用 `AVAudioPlayer` 播放。
   - 文件缺失或播放失败时回退 `AVSpeechSynthesizer` 朗读目标句（沿用已有 `Core/Speech` 能力），保证示范功能始终可用。

3. **录音：AVAudioRecorder + 权限**

   - `AudioRecording` 协议：`start() async throws`、`stop() async -> RecordingOutput?`（`url` 与 `duration`）、`cancel()`，并将权限检查封装在实现内。
   - 实现 `SystemAudioRecorder`：`AVAudioSession.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])` 并 `setActive(true)`；`AVAudioRecorder` 输出 AAC `.m4a` 到 `FileManager.default.temporaryDirectory`；录音上限 60 秒（`record(forDuration: 60)` 触发自动停止）。
   - 麦克风权限用 `AVAudioApplication.requestRecordPermission`（iOS 17 API），语音识别权限用 `SFSpeechRecognizer.requestAuthorization`；两者任一拒绝时映射为 `SpeakingError.permissionDenied`，ViewModel 展示权限提示与"去设置"，不进入录音态。
   - 录音开始前停止示范播放；每次新录音或离开页面删除上一次临时文件。录音不持久化、不上传原始音频（仅文本交给 LLM）。

3b. **音频文件导入（模拟器/无麦克风兜底）**

   - `SpeakingAssessmentView` 增加"选择录音文件"入口，使用 SwiftUI `fileImporter`（`allowedContentTypes: [.audio]`，需 `UniformTypeIdentifiers`）。
   - 导入流程不请求麦克风权限，仅请求语音识别权限（`SpeechRecognizing.requestAuthorization()`）；把所选文件复制到临时目录（处理 security-scoped URL），用 `AudioFileValidator`（`AVAudioPlayer`）校验可读并读取时长，然后复用与录音相同的识别、评分、建议与取消/清理流程。
   - 无效文件提示"无法读取音频文件"并允许重选或录音，不展示虚构分数；处理中切换目标句/离开页面取消任务并删除临时副本。

3c. **我的音频回放**

   - 新增 `Core/Recording/UserAudioPlayer.swift`（`UserAudioPlaying` 协议 + `AVAudioPlayer` 实现：`play(url:)`、`stop()`、`isPlaying`，播放结束回调复位）。
   - ViewModel 保存最近一次录音或导入音频的临时 URL（`userAudioURL`）直至新尝试、切换目标句或离开页面时清理；暴露 `hasUserAudio`、`isPlayingUserAudio`、`toggleUserAudioPlayback()`。
   - 播放我的音频前停止示范朗读，播放示范朗读或开始录音前停止我的音频；播放结束自动回到未播放状态。

4. **语音识别：Speech 框架 + 离线优先**

   - `SpeechRecognizing` 协议：`func transcribe(audioURL: URL) async throws -> SpeechTranscript`；`SpeechTranscript` 含 `text`、`averagePauseDuration: TimeInterval?`（来自 `SFSpeechRecognitionResult.speechRecognitionMetadata?.averagePauseDuration`）。
   - 实现 `SpeechFrameworkRecognizer`：`SFSpeechRecognizer(locale: Locale(identifier: "en-US"))`，检查 `isAvailable`；`SFSpeechURLRecognitionRequest`，`shouldReportPartialResults = false`，`requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition`（设备支持时离线识别，否则自动使用系统在线识别）。
   - 回调/代理桥接为 `async` continuation（注意只 resume 一次）；错误映射：无可用识别器、识别失败、无语音 → 中文 `SpeakingError`。模拟器/真机能力差异导致失败时提示重试或真机再试，不生成假分数。
   - 备选：实时 `AVAudioEngine` 流式识别（与录音同时进行复杂、与 AVAudioRecorder 争用音频会话，放弃）。

5. **评分算法（纯函数，可解释）**

   - **归一化**：转小写、统一弯引号、保留下划线与连字符替换为空格后的字母数字词与词内撇号；按空白切词；参考句与识别文本同样处理。
   - **词级对齐**：对参考词序列与识别词序列做 Levenshtein DP 并回溯，操作类型：match / substitute / delete（漏读）/ insert（多读）。回溯的平局优先级固定（match > substitute > delete > insert），保证确定性可测。
   - **结果**：
     - `N` = 参考词数；`deletions/substitutions/insertions` 为对齐统计。
     - 完整度 `completeness = (N - deletions) / N`（N=0 时为 0）。
     - 准确度 `accuracy = max(0, 1 - (substitutions + deletions + insertions) / N)`（等价 1 − WER，低于 0 截断）。
     - 流利度：`wordsPerMinute = 识别词数 / max(时长秒, 0.5) * 60`；`rateScore` 在 80–140 wpm 为 1，低于 80 线性降至 0（`wpm/80`），高于 140 线性降至 0（`1 - (wpm-140)/160`）；有 `averagePauseDuration` 时 `pauseScore = max(0, 1 - 平均停顿 / 2.0)`，`fluency = 0.7*rateScore + 0.3*pauseScore`，无停顿数据时 `fluency = rateScore`。
     - 总分 `totalScore = round((0.4*completeness + 0.4*accuracy + 0.2*fluency) * 100)`，范围 0–100。
   - **逐词标注**：按参考词顺序输出 `WordAssessment`（`correct` / `substituted(heard)` / `missing`）并附 `extraWords`；`WordAlignment` 为纯数据结构供 UI 渲染与单测断言。
   - 备选：使用 `SFTranscriptionSegment.confidence`（项目 Non-Goal 明确不可靠，放弃）；音素级对齐（超出范围，放弃）。
   - 阈值（80–140 wpm、60 秒上限、2 秒停顿）为启发式默认值，集中在 `SpeakingScorer` 常量，后续可校准。

6. **纠正建议：AI 流式 + 本地回退**

   - 在 `Core/LLM/LLMClient.swift` 为 `OpenAICompatibleLLMClient` 抽通用 `streamChat(messages: [LLMMessage])`（把现有请求/SSE/错误处理逻辑下沉），现有 `streamExplanation(for:)` 改为调用 `streamChat`，保持 `LLMStreaming` 与已有测试不变。
   - `SpeakingAdvising` 协议：`streamAdvice(for: SpeakingAssessmentResult) -> AsyncThrowingStream<String, Error>`；实现 `OpenAICompatibleSpeakingAdvisor` 用 `LLMConfiguration.loadFromBundle()` 构造客户端 + `SpeakingFeedbackPrompt.makeMessages(result:)`（system：小学英语口语老师，针对漏读/读错/多读/语速停顿给出 2–4 条简短中文建议；user：目标句、识别文本、三项分数、逐词差异摘要）。
   - `LocalAdviceBuilder.build(from:)` 纯函数按顺序生成建议：漏读词 → 读错词 → 多读词 → 语速/停顿（流利度低时）→ 表现良好时的肯定与下一步建议；总能给出非空建议。
   - ViewModel 优先请求 AI 建议并流式展示；配置缺失（`LLMError.missingConfiguration`）或请求失败时改用 `LocalAdviceBuilder` 内容并设置提示"AI 建议暂不可用，已展示本地建议"。AI 提示词只含文本与分数，不含录音文件。

6b. **大模型请求：模拟器固定直连（禁用系统代理）**

   - 现象：本机开启系统代理（如 `127.0.0.1:12450`）时，模拟器内 `URLSession` 遵循系统代理，请求经代理出口到达网关被判定为非校内网络，返回 `403 {"error":{"code":403,"message":"当前网络环境不支持"}}`；终端 `curl` 默认不走系统代理故正常。这会触发 AI 建议回退本地建议，并提示"AI 建议暂不可用"。
   - 处理：`OpenAICompatibleLLMClient.makeDefaultConfiguration()` 在 `#if targetEnvironment(simulator)` 下设置 `connectionProxyDictionary = [:]`；`OpenAICompatibleLLMClient` 与 `OpenAICompatibleSpeakingAdvisor` 的默认会话改用 `makeDefaultSession()`。真实设备保持系统默认网络设置。
   - 验证：同一请求 `URLSessionConfiguration.default` 返回 403、`connectionProxyDictionary = [:]` 返回 200；`Tests/LLMClientTests.swift` 断言模拟器默认配置禁用代理（空字典）；模拟器导入 `audio-test` 音频后 AI 建议正常流式展示。

7. **状态机与并发**

   - `SpeakingAssessmentViewModel`：`@MainActor @Observable final class`；依赖 `audioRecorder: AudioRecording`、`speechRecognizer: SpeechRecognizing`、`demonstrationPlayer: DemonstrationPlaying`（协议）、`advisorProvider: () throws -> SpeakingAdvising`；`selectedSample`、`phase`（`.ready` / `.recording` / `.processing` / `.result`）、`recordingDuration`、`transcript`、`assessment: SpeakingAssessmentResult?`、`advice`、`adviceIsFallback`、`errorMessage`、`isPlayingDemo`。
   - 录音：点击开始 → 先停示范、请求权限 → 进入 `.recording` 并启动计时 Task（0.1s 更新 `recordingDuration`，达 60s 自动触发停止）；点击停止 → 取 `RecordingOutput` → `.processing` → 识别 → 评分 → `.result` → 触发建议流。所有状态更新回到 MainActor。
   - 任务句柄：`processingTask`、`adviceTask`、`timerTask`；切换目标句、重新录音、离开页面（`.onDisappear`）调用 `cancelAll()`：停止录音/示范、取消任务、清空建议流；重新录音清除上次结果后回到 `.ready`。
   - 失败兜底：
     - 权限拒绝 → 提示并引导设置，保持 `.ready`，不进入录音
     - 录音失败 → 中文错误 + 可重试
     - 识别不可用/为空/失败 → 中文提示 + 允许重录，不展示分数
     - AI 建议失败 → 本地建议 + 提示
     - 示范音频缺失 → TTS 朗读回退
     - 模拟器无识别能力 → 明确错误，不阻塞 UI

8. **页面与根导航**

   - `SpeakingAssessmentView`（`@State private var viewModel`）：
     - 目标句选择区（≥3 条可切换，当前句高亮）与示范播放/停止按钮
     - 目标句文本卡片 + 录音按钮（录音中显示计时与"停止录音"）
     - 结果区：总分大号展示、完整度/准确度/流利度进度条与百分比、逐词标注（绿色正确/橙色读错并显示听到的词/红色漏读）、多读词提示
     - 建议区：AI 流式文本或本地建议 + 回退提示
     - "重新录音"按钮与错误提示、权限被拒弹窗（"去设置"/"取消"）
   - `RootTabView` 中"口语跟读"tab 由 `SpeakingAssessmentPlaceholderView` 改为 `SpeakingAssessmentView`，删除占位视图；"错题本"仍为占位。同步 `app-shell` 增量规范：切换"口语跟读"展示功能页面，占位场景仅剩"错题本"。

### 涉及的系统框架与权限（Info.plist 项）

- 框架：SwiftUI、UIKit、UniformTypeIdentifiers（`UTType.audio`）、AVFoundation（`AVAudioRecorder`、`AVAudioPlayer`、`AVAudioSession`、`AVSpeechSynthesizer`）、Speech（`SFSpeechRecognizer`、`SFSpeechURLRecognitionRequest`）、Foundation（`URLSession`）、Observation。
- Info.plist：
  - 沿用已有 `NSMicrophoneUsageDescription`（录音）与 `NSSpeechRecognitionUsageDescription`（语音识别）中文用途文案，不新增权限键；文件导入只触发语音识别授权，不请求麦克风权限。
  - 沿用 `LLMBaseURL` / `LLMModel` / `LLMAPIKey` 配置键；真实密钥仍只在本地 `Config/Secrets.xcconfig`。
  - 权限弹窗由系统在首次请求时触发，文案已就位。

### 并发模型与失败兜底

- UI/状态：`@MainActor @Observable`；状态写入与 UI 操作均在主线程。
- 异步：录音/识别用 `async/await` 与 continuation 桥接；识别与评分在后台/非阻塞执行；AI 建议用 `Task` + `AsyncThrowingStream` 流式追加；所有长任务通过 `cancelAll` 统一取消。
- 失败兜底见上述决策 7；核心原则：不展示虚构分数与虚构 AI 建议，失败可重试，权限问题给设置入口。

### Assumptions

- **A1**：示范音频由 macOS `say` 合成并打包 3 条到 `Resources/Samples/Speaking/`；缺失时回退系统 TTS。
- **A2**：评分是面向小学跟读反馈的启发式算法（文本对齐 + 语速/停顿），不宣称等同专业音标级评测。
- **A3**：语音识别使用系统 Speech 框架，优先离线可用识别，否则使用系统在线识别；模拟器识别不可靠，完整闭环以真机验证为准。
- **A4**：纠正建议复用现有 OpenAI 兼容大模型配置；未配置或失败时回退本地规则建议。
- **A5**：录音与导入音频只写入临时目录，保留用于结果页回放，在新录音/重新导入/切换目标句/离开页面时清理，不持久化、不上传原始音频；发往大模型的只有文本与分数。
- **A6**：阈值（60 秒上限、80–140 wpm、2 秒停顿）为默认值，集中在评分模块常量，不改变外部评分口径的前提下可微调。
- **A7**：模拟器麦克风/语音识别不可靠，提供从系统文件选择器导入音频文件作为替代输入；导入的音频同样走系统 Speech 识别与评分流程，不请求麦克风权限。
- **A8**：网关 `agi.tongji.edu.cn` 为校内网关，经本机系统代理出口会被拒绝（403）；模拟器构建固定直连，真实设备不改系统网络行为。

## Risks / Trade-offs

- [系统 Speech 对儿童发音、环境噪音识别偏差大] → 允许重录、逐词标注定位问题；明确反馈基于识别文本与时长，不等于专业发音评估；失败时不展示分数。
- [模拟器或部分设备不支持离线/在线识别] → 识别前检查 `isAvailable` 与 `supportsOnDeviceRecognition`，失败给出中文提示与重试；完整验证依赖真机。
- [AVAudioSession 在播放示范与录音间切换冲突] → 开始录音前强制停止示范，录音/播放各自激活/释放会话；离开页面统一停止。
- [录音权限/语音识别权限分别请求导致流程中断] → 开始录音前统一检查两种权限，拒绝时展示含"去设置"的弹窗且不进入录音态；已授权状态缓存于系统。
- [AI 建议请求慢或失败阻塞体验] → 评分结果先展示，AI 建议异步流式加载；失败即切换本地建议并提示，不阻塞重录。
- [本机系统代理导致模拟器请求被网关 403 拒绝] → 模拟器构建禁用系统代理直连；真实设备保持系统默认，如演示机开启代理需关闭或为该域名加直连规则。
- [评分可能被极短/重复朗读刷分] → 完整度约束漏读、准确度计惩罚多读、流利度计语速与停顿；单元测试覆盖空识别/多读/慢速等边界。
- [临时录音文件残留] → 每次新录音与 `cancelAll` 清理旧临时文件；使用固定临时目录前缀便于识别。

## Migration Plan

无持久化数据与外部接口迁移。回滚时删除新增 `Core/Speaking`、`Core/Recording`、语音识别与播放文件及页面，恢复 `SpeakingAssessmentPlaceholderView` 与 `app-shell` 主规范即可。
