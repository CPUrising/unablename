# Design：speaking-custom-audio 上传示范音频作为目标句来源

## Context

见 `proposal.md`（Why）。现状基线（提交 `a4f789e`）：口语跟读目标句固定为 `SpeakingSamples.all` 三条内置句，示范音频来自 App bundle（`SpeakingSample.demoAudioURL(in:)`）；`SpeakingAssessmentViewModel` 以 `selectedSample.text` 作识别上下文（`contextualStrings`）与评分参考句，`DemonstrationPlayer` 播放 `selectedSample.demoAudioURL()` 并在缺失时回退 TTS；"选择录音文件"把用户音频当作**孩子朗读输入**去评分；`AudioFileValidator`/`AudioQualityAnalyzer` 已有可读性与质量前置；大模型仅走 `POST {baseURL}/chat/completions` 流式文本。

既有约束（`AGENTS.md`、`openspec/config.yaml`）：iOS 17.0+、Swift/SwiftUI/@Observable MVVM、XcodeGen、无第三方依赖、不新增权限键、Key 不入库、测试覆盖评分算法与状态逻辑、API 失败要有中文回退。

用户已确认的范围决定：
1. 新建独立 change `speaking-custom-audio`，**先于**未实现的 `speaking-practice` 实现与归档。
2. 本机识别按"≤60 秒且 ≤30 词"；超出或本机不可用时允许调用大模型音频转写 API（OpenAI 兼容 `/audio/transcriptions`）。
3. 自定义目标句、音频分析记录与评测历史都要持久化（用户撤回"仅会话临时"的初版建议）。
4. 落盘方式选 JSON manifest + 沙盒音频目录（不新增 SwiftData 模型）。
5. 识别结果必须展示给用户并可编辑后确认。

## Goals / Non-Goals

**Goals:**

- 上传音频 → 校验/质量前置 → 本机优先识别（大模型 / 手动兜底）→ 可编辑确认 → 持久化为"我的音频"→ 作为当前目标句参与既有评测与示范
- 自定义句持久化音频、确认文本、原始识别/质量分析记录与评测历史；删除、重启、缺文件、索引损坏都有确定行为
- 不改既有评分/等级/收敛/改判/建议口径，不改错题本写入规则
- 纯数据/状态逻辑可单测；音频与网络依赖可注入 mock；保留 `speaking-practice` 兼容的目标句抽象

**Non-Goals:**

- 自动切句/自动分段对齐、多句自动拆分
- 大模型改写信噪、音素级评测、云端音频存储/同步、账号
- 已保存自定义句的二次文本编辑（仅确认前可编辑）
- 在口语跟读页实现练习模式（留给 `speaking-practice`）

## Decisions

1. **目标句来源抽象：扩展 `SpeakingSample`（`Features/SpeakingAssessment/SpeakingSample.swift`）**

   - 新增来源枚举：
     - `SpeakingSampleSource: Equatable`：`.bundled(audioName: String, audioExtension: String)` / `.custom(audioURL: URL)`。
     - 展示属性：`fileName: String`（预置为 `"<demoAudioName>.<demoAudioExtension>"`，如 `demo-01.m4a`；自定义为记录中的 `originalFileName`，缺失时回退 `"未命名音频"`）与 `duration: TimeInterval?`（自定义取记录时长；预置从 bundle 音频读取，读取失败为 nil）。
     - 保留原 `init(id:text:demoAudioName:demoAudioExtension:)` 生成 `.bundled`（内置 3 条与既有测试零改动；`duration` 由 `SpeakingSamples.all` 读取 bundle 音频填入）。
     - 新增 `init(customID:text:audioURL:fileName:duration:)` 生成 `.custom`；`var isCustom: Bool`；`customID: UUID?`。
     - `demoAudioURL(in:)`：`.custom` 直接返回 `audioURL`（不校验存在，由 `DemonstrationPlayer`/`AVAudioPlayer` 失败后回退 TTS；若想更早回退，可在 VM 构建样本时用文件存在性过滤）。
   - 备选：新建 `TargetSentence` 协议/独立类型——影响 `SpeakingAssessmentViewModel/View/Tests` 全部签名，收益仅是更"纯"；对当前项目过度改造。
   - 自定义句 id = `"custom-\(record.id.uuidString)"`，`text` = `record.confirmedText`。同名文本不合并（按 id 去重）。

2. **持久化模型与存储（`Core/CustomAudio/`，JSON manifest + 音频目录）**

   - 根目录默认 `FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("UserSpeakingSamples", isDirectory: true)`；目录不存在则创建；`manifest.json` 与音频文件 `<uuid>.<ext>` 同目录。
   - Codable 纯值模型（全部 `Equatable, Codable, Sendable`）：
     - `RecognitionEngine: String`：`.local` / `.remote`。
     - `RecognitionAttemptRecord`：`date`、`engine`、`outcome: .success(rawText: String, alternatives: [String]) / .failure(reason: String)`、`matchedWordLimit: Bool?`（可选，记录超词限）——简单起见用 `rawText: String?`、`alternatives: [String]`、`failureReason: String?`。
     - `SampleAnalysisRecord`：`qualityMetrics: AudioQualityMetrics?`（给 `AudioQualityMetrics` 加 `Codable, Sendable`）、`qualityResult: String`（`acceptable/tooShort/tooQuiet/mostlySilent`）、`attempts: [RecognitionAttemptRecord]`、`manualEntry: Bool`。
     - `EvaluationWordSnapshot`：`referenceWord`、`status: String`（`correct/substituted/missing/unclear`）、`heard: String?`。
     - `EvaluationSnapshot`：`id: UUID`、`date`、`gradeTitle: String?`（未评分 nil）、`isInsufficient: Bool`、`confirmedWordCount`、`referenceWordCount`、`unclearWordCount`、`isHumanAdjusted: Bool`、`words: [EvaluationWordSnapshot]`。
     - `CustomSpeakingSampleRecord`：`id: UUID`、`confirmedText: String`、`originalRecognizedText: String?`、`originalFileName: String?`（上传时的原始文件名，如 `傲慢0.m4a`；旧记录解码为 nil，展示回退"未命名音频"）、`audioFileName: String`、`duration: TimeInterval`、`createdAt: Date`、`updatedAt: Date`、`analysis: SampleAnalysisRecord`、`evaluationHistory: [EvaluationSnapshot]`。
   - `CustomSampleStore`（`@MainActor @Observable`，注入 `rootDirectory: URL`、`now: () -> Date`、`fileManager`；默认根目录如上）：
     - `private(set) var records: [CustomSpeakingSampleRecord]`（按 `createdAt` 倒序，最新在前）、`private(set) var storageWarning: String?`。
     - `load()`：读 `manifest.json`（缺失视为空）；JSON 解码失败 → `records = []`、`storageWarning = "本机自定义音频记录无法读取，已保留原文件。"`，不覆写损坏文件（保留排查）。
     - `availableRecords`（或映射时）：过滤音频文件不存在的记录，不提供为可选目标句。
     - `add(confirmedText:originalRecognizedText:originalFileName:audioURL:duration:analysis:) throws -> CustomSpeakingSampleRecord`：复制音频到根目录 `<uuid>.<ext>` → 写 manifest（`.atomic`）；任一步失败则删除已复制文件并抛出，内存 `records` 不变。
     - `delete(id:) throws`：从内存/索引移除 → 原子写 manifest → 成功后再删音频文件（删音频失败只保留告警，不恢复索引）；写失败则回滚内存并抛出。
     - `appendEvaluation(sampleID:snapshot:) throws` 与 `updateLatestEvaluation(sampleID:snapshot:) throws`：追加/替换最后一条；超出 `maxEvaluationHistory = 50` 时截断最旧；写入失败回滚内存并抛错（调用方仅提示，不影响评测展示）。
     - `audioURL(for record:) -> URL` 返回根目录下 `audioFileName`。
   - 备选：SwiftData 模型——用户明确选 JSON manifest；也避免新增模型迁移与容器改动。
   - 原子写：`JSONEncoder`（`dateEncodingStrategy = .iso8601`、`outputFormatting = [.sortedKeys]` 或不排序均可）写 `.atomic`。

3. **导入限额与校验纯逻辑（`Core/CustomAudio/CustomSampleImportPolicy.swift`）**

   - 常量（集中可调）：
     - `localMaxDuration: TimeInterval = 60`
     - `localMaxWordCount: Int = 30`
     - `remoteMaxDuration: TimeInterval = 300`
     - `remoteMaxWordCount: Int = 120`
     - `maxEvaluationHistory = 50`
   - `ImportRoute`：`.overLimit`（> 300 秒，拒绝）、`.localOnly`（≤60 秒）、`.remoteOnly`（60–300 秒）。
   - `func route(forDuration:) -> ImportRoute`；`func isWithinWordLimit(_ text: String, limit: Int) -> Bool`（按空白分词计数，与 `SpeakingScorer` 同口径）。
   - 质量前置：复用 `AudioQualityAnalyzer.measure(url:)` + `classify(_:)`，不合格文案改为上传语境：
     - `.tooShort` → "音频太短，请上传包含完整英文句子的示范音频。"
     - `.tooQuiet` → "音频音量太低，请上传更清晰的示范音频。"
     - `.mostlySilent` → "音频中大段没有声音，请上传包含清晰英语朗读的示范音频。"
   - 用户编辑字数超限策略：确认界面对保存按钮的启用只要求非空；词数超限只在识别结果自动进入时提示（编辑精简到 ≤限 或选大模型结果），若用户保存时仍超本地 30 词但 ≤120 词，视为手动确认的长文本允许保存（目标句可被现有评测/练习消费）；>120 词提示精简（`resolveSaveValidation(text:, remoteUsed:)` 纯函数返回 `.allowed` / `.tooLong` / `.empty`）。简化并写入单测：`validate(text:isRemote:) -> SaveTextIssue?`（空/超限）。

4. **无上下文提示的语音识别入口（`Core/Speech/SpeechRecognizing.swift`）**

   - 在协议扩展新增默认实现：`func transcribe(audioURL: URL) async throws -> SpeechTranscript { try await transcribe(audioURL: audioURL, targetSentence: "") }`。
   - `SpeechFrameworkRecognizer` 已有"空 `targetSentence` 不设置 `contextualStrings`"逻辑，无需改实现；测试 mock 无需改签名。
   - 备选：改签名为 `targetSentence: String?`——需改所有 mock 与调用点，收益相同，改动面更大。

5. **大模型音频转写（`Core/LLM/AudioTranscriptionClient.swift`）**

   - 配置独立类型 `AudioTranscriptionConfiguration { baseURL: URL, apiKey: String, model: String, endpoint: URL }`：
     - `init(infoDictionary:)` 读 `LLMBaseURL`、`LLMAPIKey`、`LLMAudioModel`、`LLMAudioEndpoint`；空值/占位符（`your_api_key_here`、`sk-xxx`）/未展开的 `$(...)` 视为未配置；`LLMAudioModel` 或 API Key 缺失抛 `AudioTranscriptionError.notConfigured`；`LLMAudioEndpoint` 为空、未展开或非法时回退为 `{baseURL}/audio/transcriptions`。
     - 当前网关的语音模型为 `Whisper`，转写端点为 `https://agi.tongji.edu.cn/nonstandard/asr/whisper`（`POST` multipart：`Authorization: Bearer <LLMAPIKey>`、`model`、`file`；已用 `audio-test/12月26日 4.m4a` 实测 200，返回 `{"text":"...","duration":"..."}`，额外字段 `language`/`response_format` 也兼容）。
     - `Config/Base.xcconfig`：`LLM_AUDIO_MODEL = Whisper`、`LLM_AUDIO_ENDPOINT = https:/$()/agi.tongji.edu.cn/nonstandard/asr/whisper`；`Config/Secrets.example.xcconfig` 给空占位与注释；`Resources/Info.plist` 增加 `LLMAudioModel`、`LLMAudioEndpoint`；真实 Key 由用户在本地 `Config/Secrets.xcconfig` 配置（不入库）。
   - `protocol AudioTranscribing`: `func transcribe(audioURL: URL) async throws -> String`。
   - `OpenAICompatibleAudioTranscriber: AudioTranscribing`：
     - `POST {configuration.endpoint}`（默认 `{baseURL}/audio/transcriptions`，当前网关配置为 `/nonstandard/asr/whisper`），`Authorization: Bearer {apiKey}`，`Accept: application/json`，`Content-Type: multipart/form-data; boundary=...`，`timeoutInterval = 120`。
     - multipart parts：`model`、`language=en`、`response_format=json`、`file`（音频数据；filename 取原文件名；mime：m4a→audio/mp4、mp3→audio/mpeg、wav→audio/wav、aac→audio/aac，其他 application/octet-stream）。
     - 响应 `{ "text": "..." }`（`Decodable`）；非 2xx 读取 body ≤300 字符抛 `LLMError.httpStatus`；网络错误抛 `LLMError.network`；文本空白抛 `SpeakingError.emptyTranscript`（或新 `AudioTranscriptionError.emptyResult`，给出上传语境文案）。
     - `session` 默认 `OpenAICompatibleLLMClient.makeDefaultSession()`（模拟器绕过系统代理，沿用既有修复）；测试注入 `URLSessionConfiguration.ephemeral + MockURLProtocol`（复用 `Tests/LLMClientTests.swift` 的模式）。
     - 请求构造抽 `static func makeRequest(configuration:fileURL:filename:) -> URLRequest?` 便于单测 multipart 体。

6. **导入状态机（`Features/SpeakingAssessment/CustomSampleImportViewModel.swift`，`@MainActor @Observable`）**

   - 状态：
     - `enum Phase: Equatable { case idle, validating, recognizing(RecognitionEngine), awaitingConfirmation, failed(String) }` + `private(set) var draft: ConfirmationDraft?`（`awaitingConfirmation` 时读取草稿，便于 SwiftUI 观察）。
     - `struct ConfirmationDraft: Equatable { var editableText: String; let originalRecognizedText: String?; let audioTempURL: URL; let sourceFileName: String; let duration: TimeInterval; let qualityMetrics: AudioQualityMetrics?; let qualityResult: AudioQualityResult; var attempts: [RecognitionAttemptRecord]; var isRemoteResult: Bool; var hasRemoteResult: Bool; var notice: String? }`（`sourceFileName` 取所选 URL 的 `lastPathComponent`；`manualEntry` 在保存时由 `originalRecognizedText == nil` 推导）。
   - 注入依赖（默认值对应生产实现）：`speechRecognizer: SpeechRecognizing`、`audioTranscriber: AudioTranscribing?`（`try?` 读配置，未配置为 nil）、`configurationInfo: [String: Any]`、`store: CustomSampleStore`、`validatorDuration: (URL) -> TimeInterval?`、`qualityMeasure: @Sendable (URL) -> AudioQualityMetrics?`、`limits`、`tempDirectory`。
   - 流程 `importAudio(from url: URL)`：
     1. `cancelTasksAndCleanup()`（仅清理导入临时文件，不动已确认自定义句持久化音频）。
     2. `phase = .validating`；security-scoped 访问内复制到 `tempDirectory/custom-sample-import-<uuid>.<ext>`（保留扩展名，默认 m4a）；失败 → `.failed(invalidAudioFile)`。
     3. `AudioFileValidator.duration` 为空 → `.failed(invalidAudioFile)` 并清理。
     4. `route(forDuration:) == .overLimit` → `.failed("音频超过 5 分钟，请上传更短的示范音频。")` 并清理。
     5. 后台任务 `Task.detached` 调 `qualityMeasure` → classify；非 `.acceptable` → `.failed(qualityHint)` 并清理。
     6. 若 `.localOnly`：`phase = .recognizing(.local)` → `speechRecognizer.requestAuthorization()` → 未授权：记录失败尝试（"未授权语音识别"），进入"可手动/可远程"的确认草稿草稿态？按 spec 必须提示权限并允许远程/手动。设计：不直接 `.failed`，而是生成 `ConfirmationDraft`（`editableText=""`、attempts 含失败记录、`manualEntry=false`），并设 `notice = "未开启语音识别权限，可在系统设置中开启后重试，或使用大模型识别/手动输入。"`；若配置了远程则显示"使用大模型识别"按钮，否则显示"手动输入目标句"输入框可用。为了简化状态机，我们让 `awaitingConfirmation` 可以同时承载"识别失败/未授权/超词限"的草稿并带 `notice` 字段（String?）与 `canUseRemote`/`canRetryLocal` 计算属性。
        - 授权成功 → `speechRecognizer.transcribe(audioURL: tempURL)`（无 contextualStrings）：
          - 成功且非空：追加 `.success` 记录；文本词数 > `localMaxWordCount` → 草稿文本填入但 `phase = .awaitingConfirmation`，`notice = "识别到 N 词，超过本机 30 词上限；可改用大模型识别或编辑精简后再保存。"`（保存允许？spec 说 MUST NOT 直接保存该识别结果——必须用户编辑或改用其他；实现为：`ConfirmationDraft.requiresEdit = true`，保存前若 `editableText` 与原始识别文本相同且超限 → 提示需编辑精简或改用大模型。编辑后若仍 > remoteMaxWordCount 仍拒绝）。简化：`validateSave(text: draft)` 纯函数：`empty → .empty`；`text == draft.originalRecognizedText && wordCount > localMaxWordCount && !draft.isRemoteResult → .tooLong`；`wordCount > remoteMaxWordCount → .tooLong`。好。
          - 失败/空：追加 `.failure(reason)`；`notice` 提示；草稿进入 `awaitingConfirmation`（手动输入可用；若远程可用显示按钮）。
     7. `.remoteOnly`：若 `audioTranscriber == nil` → `.failed("音频超过 60 秒，本机识别仅支持 60 秒内；请上传更短的音频，或先配置大模型语音识别。")` 并清理。若可用 → 生成草稿（`editableText=""`，`notice = "该音频超过 60 秒，本机识别不支持；可使用大模型识别（将把音频上传到配置的大模型服务）或重新选择更短的音频。"`）进入 `awaitingConfirmation`（不自动上传，等用户点按钮）。
     8. `.localOnly` 识别成功后用户可主动点击"使用大模型识别"再次获得 `remote` 结果（`useRemoteRecognition()` 独立于是否 `remoteOnly`）。
   - 用户动作：
     - `updateEditableText(_:)`。
     - `useRemoteRecognition()`：guard 草稿音轨与 `audioTranscriber`；`phase = .recognizing(.remote)`；调用 `transcribe(audioURL:)`；成功 → 追加 `.success` 记录（`engine: .remote`）、`isRemoteResult = true`、文本替换为远端结果或填充（若用户已编辑？设计：远端结果弹出后覆盖草稿文本为空/原样——用户点按钮主动请求，覆盖为远端文本，同时 `originalRecognizedText` 仍保留首次原始识别；为保留"原始识别文本"，`originalRecognizedText` 只取首次成功的本地/远端识别，若首次失败则取远端；记录 attempts 保存全部）。失败 → 追加 `.failure` 记录、`notice` 提示、保留原草稿与手动输入可用。
     - `retryLocalRecognition()`（若 `hasLocalResult == false` 且时长 ≤60 秒且已授权）：重新本机识别。
     - `save() -> CustomSpeakingSampleRecord?`：trim；`SaveValidation` 检查；调 `store.add(...)`（传 `analysis` 与 `originalFileName: draft.sourceFileName`）；成功：清理导入临时文件、`phase = .idle`，返回记录（父 VM 负责刷新列表与选中）；失败：`notice` 展示中文错误，保留草稿与临时文件以便重试保存。
     - `cancel()`：取消任务、清理导入临时文件、`phase = .idle`。
   - 任务：`importTask: Task<Void, Never>?`、`remoteTask: Task<Void, Never>?`；`deinit`/`onDisappear` 由父视图调 `cancel()`；所有状态更新在 `@MainActor`。
   - 取消与清理：临时文件跟踪 `tempFileURL: URL?`；清理集中在 `cleanupTempFile()`，在 cancel、保存成功、失败终态调用。

7. **评测历史与目标句切换接线（`SpeakingAssessmentViewModel`）**

   - 增加 `let customStore: CustomSampleStoring?`（`init` 注入，默认 `nil` 表示不启用自定义句持久化，便于既有测试隔离）；`SpeakingAssessmentView.init` 创建共享的 `CustomSampleStore()` 同时注入本 ViewModel 与 `CustomSampleImportViewModel`，`CustomSampleStore` 根目录默认 `Application Support/UserSpeakingSamples`。
   - 目标句统一为单一列表 `private(set) var samples: [SpeakingSample]`（不再公开 `customSamples`/`builtInSamples` 分组；保留 `builtInSamples` 私有用于合并）。`reloadSamples()`：`samples = customStore.availableRecords().map{custom SpeakingSample(customID:text:audioURL:fileName:duration:)} + builtInSamples`（新添加在前，预置在后）；若当前 `selectedSample` 不在列表 → 回退 `samples[0]`；初始化时选中 `samples.first`。
   - 删除：`func deleteCustomSample(id: UUID)`：先 `store.delete(id:)`；失败 → `errorMessage = ...`（不改变当前选中）；成功 → 若删除的是当前选中：`cancelAll()`（停播放/取消任务/清理临时）、`resetResult()`、`phase = .ready`；随后 `reloadSamples()`（当前选中无效时自动回退统一列表第一项）；若非当前选中：保留 `selectedSample` 与结果。
   - 导入结果接线：`SpeakingAssessmentView.init` 创建共享 `CustomSampleStore()`；`CustomSampleImportSheet` 保存成功后通过 `onSaved(record)` 调用 `SpeakingAssessmentViewModel.handleCustomSampleSaved(_:)`：`reloadSamples()`、选中新样本（`selectSample` 内部取消任务/重置结果）。
   - 评测历史记录：
     - 新增私有状态 `activeEvaluationSampleID: UUID?`、`activeEvaluationSnapshotID: UUID?`。
     - 在 `recognizeAndScore` 中 `assessment = finalResult`、`phase = .result` 时：若当前目标句为自定义句 → 构建 `EvaluationSnapshot` 调 `store.appendEvaluation`，记录 `(sampleID, snapshot.id)`；失败仅设 `errorMessage`（不影响结果展示）。
     - 在 `overrideWord` 重算后：若 `activeEvaluationSnapshotID` 存在且当前样本 id 一致 → `store.updateLatestEvaluation`（以新快照替换旧 `id` 位置，保留同一个 `id`）。
     - 在 `retryRecording()`、`importAudioFile`、`selectSample`、`cancelAll` 重置结果时清空 `activeEvaluationSampleID/activeEvaluationSnapshotID`——这样新一轮评测会追加新记录，同轮改判更新。
     - 自动收敛：`recordAttempt` 返回 `finalResult`（可能是历史中确认正确更多的一次）仍按上述一次写入最终结果；不单独记录中间被丢弃尝试（简化，评测历史是展示结果，不是原始尝试）。
     - 不评分结果（`isInsufficient`）也写入（`gradeTitle: nil`、`isInsufficient: true`）。
     - 不加任何 `MistakeBookStore` 调用；"加入错题本"流程不变（`canSaveToMistakeBook` 等保持）。
   - 播放示范：`toggleDemonstration()` 中 `selectedSample.demoAudioURL()` 已返回自定义音频 URL；播放失败 → `DemonstrationPlayer` 现有逻辑回退 TTS（`fallbackText: selectedSample.text`），无需改播放器。

8. **UI（`SpeakingAssessmentView` + 新 `CustomSampleImportSheet`）**

   - **统一目标句列表（纵向，不分内置/上传）**：
     - 目标句区标题"目标句（共 N 条）" + 右上角"＋ 添加音频"按钮（`presentImporter(.demonstration)`，录音/处理中禁用）；标题下说明"点选目标句后听示范或开始跟读评测；添加的示范音频会识别成英文，保存前可修改"。
     - 所有 `viewModel.samples` 逐条渲染为纵向行：左侧选中圆点（选中 `largecircle.fill.circle` + 强调色），中间第一行目标句文本（最多两行），第二行 `doc.fill` + 文件名标签 +（可得时）`· 12.4 秒`；右侧仅 `customID != nil` 的条目显示垃圾桶按钮（点击弹 `confirmationDialog` 确认删除，删除后当前选中项失效时回退列表第一项）。选中行背景 `accentColor.opacity(0.12)` + 边框 `accentColor`；未选中行 `secondary.opacity(0.06)`。不出现"内置目标句/我的音频"分组标题、"上传"徽章。
     - 整页仍为 `ScrollView`，列表纵向展开，条目多时自然滚动。
   - **当前目标句卡片**：展示选中句文本 + 文件名/时长行（`doc.fill` + `selectedSample.fileName` + 可得时长）+ "听示范朗读/停止示范"按钮；不放删除操作（删除在列表行）。
   - **跟读评测卡片**：整合"开始录音 / 录音中 / 处理中 / 结果操作"与"选择我的朗读文件"按钮（原"选择录音文件"，caption："用一段英文朗读音频代替录音参与本次评测，不会加入目标句"）；说明两类入口差异。
   - **导入 Sheet（`CustomSampleImportSheet`）**：摘要行显示"音频：<sourceFileName> · 时长 X 秒 · 引擎 · 质量合格"；其余（可编辑文本、提示、使用大模型识别、重试本机、保存、重新选择、取消）不变。
   - **文件选择器**：页面上只挂一个 `.fileImporter`，用 `AudioImportTarget`（`.assessmentReading` / `.demonstration`）区分结果交给评测导入还是示范音频导入；结果区"重新选择文件"、目标句区"＋ 添加音频"、Sheet 的"重新选择音频"都走同一入口（避免同一视图上多个 `.fileImporter` 冲突导致点击无响应）。
   - `SpeakingAssessmentView.onDisappear` 调用 `viewModel.cancelAll()` 与 `importViewModel.cancel()`；sheet `onDismiss` 清理导入，若因"重新选择音频"关闭则再打开 `.demonstration` 的 importer。
   - `samplePicker` 等旧分组样式移除；选中比较沿用 `sample == viewModel.selectedSample`。

9. **涉及的系统框架与权限（Info.plist 项）**

   - 框架：Speech（`SFSpeechURLRecognitionRequest` 无 `contextualStrings` 识别、授权）、AVFoundation（`AVAudioPlayer` 播放上传音频与回退 TTS、`AVAudioFile` 质量指标）、Foundation（文件/JSON）、SwiftUI/Observation、UniformTypeIdentifiers；网络用系统 `URLSession` 走 multipart 上传。无第三方依赖。
   - Info.plist：沿用 `NSSpeechRecognitionUsageDescription`（文案已覆盖"把英语音频转成文字"），不新增权限键；新增配置键 `LLMAudioModel = $(LLM_AUDIO_MODEL)`。不请求麦克风（上传示范场景），`NSMicrophoneUsageDescription` 不变。
   - `project.yml` 无需修改（`Core`、`Features` 目录已被 sources 覆盖）；`Config/Base.xcconfig` 与 `Secrets.example.xcconfig` 增加 `LLM_AUDIO_MODEL =`；真实值由用户在本地 `Secrets.xcconfig` 配置，不入库。

## 并发模型与失败兜底

- 并发：`CustomSampleImportViewModel`、`SpeakingAssessmentViewModel`、`CustomSampleStore` 均 `@MainActor @Observable`；文件复制与质量分析在 `Task.detached`/后台任务执行后回主线程；识别（Speech continuation 桥接 + 取消）与大模型转写（URLSession async/await，随任务取消）均为异步任务，`cancel()`/`cancelAll()`/`onDisappear` 取消在途任务。
- 写入串行化：manifest 只在 `CustomSampleStore` 主线程读写，写失败回滚内存状态。
- 失败兜底：
  - 不可读/过短/太小声/静音/超 300 秒 → 中文提示，不进入识别，清理临时副本。
  - 本机识别未授权/不可用/失败/为空 → 提示，保留临时音频，改用大模型识别或手动输入路径可用。
  - 大模型未配置/网络失败/非 2xx/空文本 → 提示原因，保留本机结果或手动输入，不展示虚构文本。
  - 词数超限（>30 本机 / >120 远端）→ 不直接保存，提示编辑精简或改用大模型识别。
  - 保存失败 → 保留草稿与临时文件，提示重试；不产生半保存条目。
  - 索引损坏/写入失败 → 保留内置目标句可用与当前结果，中文提示；不崩溃。
  - 自定义音频文件缺失 → 不提供为可评测目标句；内置句仍可用；播放失败由 `DemonstrationPlayer` 回退 TTS。
  - 删除当前选中句 → 停播、取消任务、清理临时、重置结果并回退内置句。
  - 评测历史写入失败 → 仅提示错误，不影响评测结果与建议展示；错题本不受影响。

## Assumptions

- **A1**：本机识别限额沿用交接建议（≤60 秒、≤30 词）；大模型识别上限 300 秒/120 词为保守默认，可在常量调整；超限提示而非自动切句。
- **A2**：网关已提供语音模型 `Whisper` 与非标准转写端点 `/nonstandard/asr/whisper`（本地 Key 与文本大模型共用）；OpenAI 兼容服务未配置 `LLMAudioEndpoint` 时回退 `/audio/transcriptions`；任何情况下未配置或网关异常都不阻断本机识别与手动输入路径。
- **A3**：大模型转写仅用于得文本，不做纠错/改写；识别文本必须经用户确认（可编辑）后才成为目标句，原始识别文本与分析记录一并保留，避免把 ASR 错字当孩子读错。
- **A4**：确认后不支持原地再编辑文本（如需修改可删除后重新上传）；若后续需要再单独扩展。
- **A5**：`AudioQualityAnalyzer` 既有阈值（0.5 秒、-45 dBFS、静音 -50 dBFS、静音占比 0.7）用于示范音频前置筛选，仅更换提示文案；未针对"示范音频"重新校准。
- **A6**：评测历史只在本机自定义句记录中保存并展示给后续练习/报告扩展，不改错题本写入规则、数据结构与报告口径；历史上限 50 条。
- **A7**：本地 `Config/Secrets.xcconfig` 仅需保存共用的 `LLM_API_KEY`；语音模型与端点默认值放在 `Base.xcconfig`（`LLM_AUDIO_MODEL = Whisper`、`LLM_AUDIO_ENDPOINT = https:/$()/agi.tongji.edu.cn/nonstandard/asr/whisper`），`Secrets.xcconfig` 可覆盖。仓库只改 `Base.xcconfig`/`Secrets.example.xcconfig`/`Info.plist`，不改本地 Secret。
- **A8**：`SpeakingSample` 仍以 id 为身份（内置 `speaking-0x`、自定义 `custom-<uuid>`），同名文本不合并；`SpeakingSample` 对自定义句的 `demoAudioURL` 直接返回沙盒音频 URL。
- **A9**：manifest 损坏时不自动重建覆盖，保留原文件并空列表 + 告警，避免丢失用户数据。
- **A10**：自定义句按 `createdAt` 倒序、统一列表新添加在前、预置 3 条固定在后；展示层不分内置/上传、不做重命名；删除即时生效无需撤销；删除当前选中项回退统一列表第一项。
- **A11**：预置目标句的文件名标签使用真实 bundle 资源名 `demo-01.m4a`/`demo-02.m4a`/`demo-03.m4a` 并读取其时长；上传音频保存 `originalFileName`（选择时的原始文件名），旧 manifest 记录缺失该字段时标签回退为"未命名音频"且仍可选中/评测/删除。

## Risks / Trade-offs

- [网关不支持音频转写端点或模型名不可用] → 已实测 `/nonstandard/asr/whisper` + `Whisper` 可用并作为 Base 默认；`LLMAudioEndpoint` 可覆盖为 OpenAI `/audio/transcriptions`；失败仍有中文提示与本机/手动输入回退；用 MockURLProtocol 单测请求形态。
- [多格式音频（m4a/mp3/wav/aac）识别、播放、质量分析兼容性差异] → `AudioFileValidator` + `AVAudioFile`/`AVAudioPlayer` 能力决定；不可读/质量不合规直接中文提示；对极大文件设 300 秒上限。
- [长音频上传耗时与隐私] → 仅在用户主动点"使用大模型识别"后上传（按钮文案明示"将上传音频"）；不自动上传；临时文件随取消/离开清理。
- [误把 ASR 错字变成目标句参考文本] → 强制可编辑确认；保存前不参与评测；原始识别与分析记录持久化便于回看。
- [manifest 与音频文件不一致/写入中断] → 原子写；先写索引再删音频；加载时过滤缺失文件；损坏不覆盖。
- [评测历史与错题本数据职责混淆] → 历史只挂在自定义句记录上，不写 `MistakeBookStore`；错题本仍需手动保存；单测断言不写错题本。
- [新入口与"选择录音文件"混淆] → 两入口分区、文案、独立 importer 状态；在 UI 与端到端验证中确认。
- [与 `speaking-practice` 并行提案冲突] → 本 change 先实现归档；practice 实现前修订其 A7 假设与 `demoAudioURL` 来源，避免重复改 `SpeakingAssessmentViewModel`。
- [依赖沙盒路径的测试不稳定] → `CustomSampleStore`/ViewModel 全部注入临时目录与 mock，不依赖真实 Application Support 状态。

## Migration Plan

- 无旧数据迁移：新增 `Application Support/UserSpeakingSamples/` 目录与 `manifest.json`；首次启动为空。
- 主要影响文件（新增）：`Core/CustomAudio/CustomSpeakingSample.swift`、`Core/CustomAudio/CustomSampleStore.swift`、`Core/CustomAudio/CustomSampleImportPolicy.swift`、`Core/LLM/AudioTranscriptionClient.swift`、`Features/SpeakingAssessment/CustomSampleImportViewModel.swift`、`Features/SpeakingAssessment/CustomSampleImportSheet.swift`。
- 主要影响文件（修改）：`Core/Speech/SpeechRecognizing.swift`（协议扩展无上下文入口）、`Core/Recording/AudioQualityAnalyzer.swift`（`AudioQualityMetrics: Codable`）、`Features/SpeakingAssessment/SpeakingSample.swift`（自定义来源）、`Features/SpeakingAssessment/SpeakingAssessmentViewModel.swift`（store/删除/历史/选中自定义句）、`Features/SpeakingAssessment/SpeakingAssessmentView.swift`（分组选择器/上传入口/Sheet）、`Resources/Info.plist`（`LLMAudioModel`、`LLMAudioEndpoint`）、`Config/Base.xcconfig`、`Config/Secrets.example.xcconfig`。
- 测试：新增 `Tests/CustomSpeakingSampleTests.swift`、`Tests/CustomSampleStoreTests.swift`、`Tests/CustomSampleImportPolicyTests.swift`、`Tests/AudioTranscriptionClientTests.swift`、`Tests/CustomSampleImportViewModelTests.swift`；扩展 `Tests/SpeakingSampleTests.swift`、`Tests/SpeakingAssessmentViewModelTests.swift`。
- 文档协同：实现阶段更新 `openspec/changes/speaking-practice/design.md` 的 A7 与 proposal 的目标句假设（说明自定义句可用、整句示范音频来自 `selectedSample.demoAudioURL()`）。
- 回滚：移除新增文件与"上传示范音频"入口/Sheet、恢复 `SpeakingSample`/`SpeakingAssessmentViewModel`/`View`、移除 `LLMAudioModel` 配置键及 `Config`/`Info.plist` 新增项；已写入的 `UserSpeakingSamples/` 目录可保留或删除，不影响内置目标句与既有评测。
