# Tasks：speaking-custom-audio 上传示范音频作为目标句来源

## 1. 持久化模型与 Store

- [x] 1.1 新建 `Core/CustomAudio/CustomSpeakingSample.swift`：`RecognitionEngine`、`RecognitionAttemptRecord`、`SampleAnalysisRecord`、`EvaluationWordSnapshot`、`EvaluationSnapshot`、`CustomSpeakingSampleRecord`（Codable/Equatable/Sendable）；给 `Core/Recording/AudioQualityAnalyzer.swift` 的 `AudioQualityMetrics` 补 `Codable`。新增 `Tests/CustomSpeakingSampleTests.swift` 覆盖 JSON round-trip 与字段缺失容错并通过。
- [x] 1.2 新建 `Core/CustomAudio/CustomSampleStore.swift`：可注入根目录，读写 `manifest.json`（原子写；损坏保留原文件并告警），`add` 复制音频并在失败时清理，`delete` 先写索引成功后再删音频，过滤音频文件缺失的记录，`appendEvaluation`/`updateLatestEvaluation` 保留最近 50 条。新增 `Tests/CustomSampleStoreTests.swift`（临时目录）覆盖新增/加载/删除/音频缺失/索引损坏/历史上限与替换并通过。

## 2. 识别与转写

- [x] 2.1 在 `Core/Speech/SpeechRecognizing.swift` 的协议扩展增加无上下文提示的 `transcribe(audioURL:)`（委托 `targetSentence: ""`），确保现有实现与测试 mock 无需改签名；补充测试断言该入口不设置 `contextualStrings`（mock 记录空目标句）并通过。
- [x] 2.2 新建 `Core/LLM/AudioTranscriptionClient.swift`：`AudioTranscriptionConfiguration`（读 `LLMBaseURL`/`LLMAPIKey`/`LLMAudioModel`/`LLMAudioEndpoint`，空/占位/未展开变量视为未配置，端点为空回退 `{baseURL}/audio/transcriptions`）、`AudioTranscribing` 协议与 `OpenAICompatibleAudioTranscriber`（multipart 请求、非 2xx/网络/空文本错误映射、默认 session 沿用模拟器绕过系统代理）；在 `Resources/Info.plist`、`Config/Base.xcconfig`、`Config/Secrets.example.xcconfig` 增加 `LLMAudioModel`/`LLM_AUDIO_MODEL`（Base 默认 `Whisper`）与 `LLMAudioEndpoint`/`LLM_AUDIO_ENDPOINT`（Base 默认网关 `/nonstandard/asr/whisper`）。新增 `Tests/AudioTranscriptionClientTests.swift` 覆盖请求 URL/鉴权头/multipart 字段、自定义端点、回退路径、成功解析、非 2xx、空文本与未配置并通过。
- [x] 2.3 新建 `Core/CustomAudio/CustomSampleImportPolicy.swift`：限额常量（本机 60 秒/30 词、远端 300 秒/120 词、历史 50 条）、`route(forDuration:)`、保存文本校验（空/超限）与上传语境质量提示文案。新增 `Tests/CustomSampleImportPolicyTests.swift` 覆盖 60/300 秒与 30/120 词边界及提示文案并通过。

## 3. 导入确认状态机

- [x] 3.1 新建 `Features/SpeakingAssessment/CustomSampleImportViewModel.swift`（`@MainActor @Observable`）：状态机（idle/validating/recognizing/awaitingConfirmation/failed）、security-scoped 复制到临时文件、时长与质量校验、本机识别优先、`useRemoteRecognition()`、手动输入、`updateEditableText`、`save()` 调 store、`cancel()` 取消任务并清理临时文件。新增 `Tests/CustomSampleImportViewModelTests.swift`（mock 识别/转写/store，临时目录）覆盖本机成功→待确认、质量不合格不识别、超 60 秒需远程、保存与取消清理并通过。
- [x] 3.2 在 `CustomSampleImportViewModelTests` 补充：语音权限被拒、本机失败/为空时的提示与远程/手动路径，远程未配置/失败提示，词数超限（>30/>120）不直接保存，保存失败保留草稿与临时文件并通过。

## 4. 目标句接入与评测历史

- [x] 4.1 扩展 `Features/SpeakingAssessment/SpeakingSample.swift`：增加来源（内置 bundle / 自定义音频 URL）、`isCustom`、`customID`，保留原内置 init 与 `demoAudioURL(in:)` 语义。扩展 `Tests/SpeakingSampleTests.swift` 覆盖自定义句 `demoAudioURL` 返回上传 URL 并通过。
- [x] 4.2 修改 `Features/SpeakingAssessment/SpeakingAssessmentViewModel.swift`：注入 `CustomSampleStore`，启动加载并把"我的音频"置顶于内置句之前；实现 `deleteCustomSample(id:)`（删除当前选中句时停播、取消任务、清理临时音频、重置结果并回退内置首句；删除非当前句保留当前选择与结果）与 `handleCustomSampleSaved(_:)`；更新现有测试的构造方式以注入临时 store 隔离。扩展 `Tests/SpeakingAssessmentViewModelTests.swift` 覆盖加载置顶、自定义句参考文本与示范 URL、删除当前回退/非当前保留并通过。
- [x] 4.3 在 `SpeakingAssessmentViewModel` 接入评测历史：结果生成（含未评分）时为自定义句追加快照，人工改判更新同一条，重新录音/切换/删除重置活动指针；不调用 `MistakeBookStore`。扩展 `Tests/SpeakingAssessmentViewModelTests.swift` 覆盖追加、改判更新、上限与错题本未自动写入并通过。

## 5. UI 与集成

- [x] 5.1 新建 `Features/SpeakingAssessment/CustomSampleImportSheet.swift`：进度/引擎/质量摘要、可编辑多行文本、提示区（超词限/权限/远端失败/上传告知）、"保存为我的目标句"（空或校验不通过时禁用）、"使用大模型识别（将上传音频）"、"重试本机识别"、"取消"；运行 `xcodegen generate` 后模拟器构建通过。
- [x] 5.2 修改 `Features/SpeakingAssessment/SpeakingAssessmentView.swift`：目标句选择器分为"我的音频"（含删除确认）与"内置目标句"；新增独立"上传示范音频"入口与 `fileImporter`、说明文案，与"选择录音文件"清晰区分；接 Sheet 与保存回调，离开页面/取消时清理导入；构建通过。
- [x] 5.3 运行 `xcodegen generate` 并构建通过后，确认 `SpeakingAssessmentViewModel` 默认 store 路径与 `SpeakingSample` 内置行为未回归。

## 6. 验证与协调

- [x] 6.1 更新 `openspec/changes/speaking-practice/design.md` 的 A7 与 `proposal.md`：说明目标句可为内置或自定义、整句示范音频来自当前目标句 `demoAudioURL()`、分块与词卡按当前目标句生成。
- [x] 6.2 运行全量 `xcodebuild -project EnglishCoach.xcodeproj -scheme EnglishCoach -destination 'platform=iOS Simulator,name=iPhone 16,OS=18.0' test` 全部通过；确认 `project.yml` 未改、未新增权限键与第三方依赖、未将真实 Key 写入仓库。
- [ ] 6.3 模拟器端到端（屏幕操作交人工；自动化用临时副本、不改仓库测试）：上传示范音频 → 校验 → 识别 → 编辑确认 → "我的音频"置顶 → 选中评测 → 评测历史写入 → 删除回退；另验证"选择录音文件"仍只用于评测我的朗读；记录实测结果。
- [x] 6.4 运行 `openspec validate speaking-custom-audio --strict` 通过。

## 7. 统一目标句列表改版（追加需求：删除内置/上传之分、纵向列表与文件名标签）

- [x] 7.1 `CustomSpeakingSampleRecord` 增加 `originalFileName: String?`（旧记录解码为 nil）；`CustomSampleStore.add` / `CustomSampleStoring` 增加 `originalFileName` 参数并写入 manifest；导入 ViewModel 记录 `sourceFileName` 并在保存时传递；导入 Sheet 摘要显示源文件名。更新 `Tests/CustomSpeakingSampleTests.swift`、`Tests/CustomSampleStoreTests.swift`、`Tests/CustomSampleImportViewModelTests.swift` 覆盖保存与旧记录回退并通过。
- [x] 7.2 `SpeakingSample` 增加 `fileName` 与 `duration`（预置取 `demo-01.m4a` 等真实文件名并从 bundle 读取时长；自定义取 `originalFileName`，缺失回退"未命名音频"）；`SpeakingAssessmentViewModel` 改为单一 `samples` 列表（上传在前、预置在后，默认选中首项，删除当前项后回退列表第一项，不再公开分组属性）。更新 `Tests/SpeakingSampleTests.swift`、`Tests/SpeakingAssessmentViewModelTests.swift` 覆盖文件名标签、时长、统一排序、删除回退并通过。
- [x] 7.3 重写 `SpeakingAssessmentView` 目标句区为纵向统一列表（选中圆点、目标句文本、文件名 + 时长、仅自定义条目显示删除并确认），右上角"＋ 添加音频"；当前目标句卡片显示文件名与时长；录音与"选择我的朗读文件"整合进"跟读评测"卡片；保持单一 `.fileImporter` + `AudioImportTarget` 路由；删除旧的"我的音频/内置目标句"分组与徽章。运行 `xcodegen generate` 后模拟器构建通过。
- [x] 7.4 更新 `Tests/SpeakingAssessmentViewModelTests.swift`/`Tests/SpeakingSampleTests.swift` 等相关断言并运行全量测试通过；`openspec validate speaking-custom-audio --strict` 通过。

## Workflow follow-up

- 归档 `speaking-custom-audio`：新建主规范 `speaking-custom-audio`；不改 `speaking-assessment` 主规范。
- 归档后再推进 `speaking-practice` 的实现（其 A7 假设已按 6.1 修订）。
