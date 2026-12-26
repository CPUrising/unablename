# Design：mistake-book 错题本与学习报告

## Context

见 `proposal.md`（Why）。当前仓库已有三 tab 外壳（`app-shell`）、`homework-explain`（讲题结果仅存在于 `HomeworkExplainViewModel` 内存）与 `speaking-assessment`（评测结果含等级、已确认词数、逐词状态 `.correct/.substituted/.unclear/.missing`，未确认词按已归档规范不计错、不进薄弱词）。错题本 tab 仍是 `MistakeBookPlaceholderView` 占位页；项目尚未引入 SwiftData 与 Swift Charts。

既有约束：iOS 17.0+、SwiftUI + `@Observable` MVVM、XcodeGen、无第三方依赖、不新增权限键、密钥不入库、仅系统框架。

## Goals / Non-Goals

**Goals:**

- 把口语评测与讲题结果沉淀为可回看的本地记录（只存文本与摘要）
- 薄弱词/观察项口径与已归档口语规范一致：未确认词只作观察项，不计薄弱点
- 用 Swift Charts 提供薄弱词分布与进步趋势两个可解释图表
- 简单、可测的间隔复习（1/3/7 天）与"已复习/已掌握"状态
- 空态可用内置示例数据一键演示

**Non-Goals:**

- 云同步、导入导出、音频/照片附件、编辑历史记录内容
- 推送通知、自适应遗忘曲线、周报生成
- 改动口语/讲题既有识别、评分、建议口径

## Decisions

1. **SwiftData 模型（2 个 `@Model`）**

   - `MistakeRecord`：`id: UUID`、`kindRaw: String`（`speaking` / `homework`）、`createdAt: Date`、`targetSentence: String`、`recognizedText: String`、`isScored: Bool`、`gradeTitle: String`（未评分时为空）、`totalScore: Int`（内部连续分）、`confirmedWordCount: Int`、`referenceWordCount: Int`、`confirmedCorrectCount: Int`、`wordDiffsJSON: String`（`[StoredWordDiff]` 的 JSON）、`questionText: String`、`explanationText: String`。
   - `ReviewItem`：`wordKey: String`（归一化小写词，`@Attribute(.unique)`）、`displayWord: String`、`createdAt: Date`、`nextReviewDate: Date`、`stage: Int`（0=1 天、1=3 天、2=7 天）、`isMastered: Bool`。
   - `StoredWordDiff`（`Codable`）：`referenceWord`、`outcome`（`substituted` / `missing` / `unclear`）、`heard: String?`；正确词不落库。
   - JSON 存 `wordDiffs` 而非直接存 Codable 数组：字段少、可单测编解码、未来加字段不易触发 SwiftData 迁移问题。
   - 备选：把薄弱词/复习计划完全由记录实时推导（不落 `ReviewItem`）——不可行，`已复习/已掌握` 是需要持久化的用户状态。

2. **纯函数层（`Core/MistakeBook/`）与存储服务分离**

   - `MistakeReportBuilder`：`weakWords(from:)`（只统计 `.substituted/.missing`，按出现次数降序、同次数按词字典序）、`observations(from:)`（`.unclear` 聚合）、`trendPoints(from:)`（按 `createdAt` 升序、仅 `isScored == true` 的 `(date, totalScore)`）。
   - `ReviewScheduler`：常量 `intervalsDays = [1, 3, 7]`；`initialNextReviewDate(createdAt:)`、`advance(stage:now:)`（`stage` 封顶 2，下次间隔 7 天）、`isDue(item, now:)`、`resetForRemistake(now:)`（已掌握的词再次读错：`isMastered = false`、`stage = 0`、`nextReviewDate = now + 1 天`）。
   - `MistakeRecordFactory`：把 `SpeakingAssessmentResult` 或讲题文本转换为保存请求/记录；口语记录逐词差异来自 `result.words`，`.correct` 丢弃，其余保留 `outcome` 与 `heard`。
   - `MistakeSampleData`：解码 `Resources/Samples/MistakeBook/sample-mistakes.json`（记录固定 `id`、`daysAgo` 相对时间、口语/讲题各至少一条），载入时把 `daysAgo` 换算为 `now - daysAgo`。
   - 备选：把聚合逻辑写进 `@Model` 或 View——难单测且与 SwiftData 耦合；故拆分。

3. **`MistakeBookStore`（`@MainActor @Observable`）**

   - 持有 `ModelContext`、`private(set) var records: [MistakeRecord]`、`reviewItems: [ReviewItem]`、`storageWarning: String?`；提供 `saveSpeakingResult(_:) throws`、`saveHomeworkResult(question:explanation:) throws`、`delete(record:) throws`、`loadSamplesIfNeeded() throws -> Bool`（返回是否新载入）、`markReviewed(_:now:) throws`、`markMastered(_:) throws`、`reload()`。
   - 保存口语记录后调用 `syncReviewItems(now:)`：从全部口语记录聚合薄弱词；不存在的 `wordKey` 新建 `ReviewItem`（初始 1 天后到期）；已存在且 `isMastered` 的词再次出现 → 重置为未掌握并从 1 天后开始；已掌握但未再出现的保持已掌握。
   - 删除记录后同样 `syncReviewItems(now:)`：不再在任何记录中作为薄弱词出现的 `wordKey` 移除其 `ReviewItem`；仍在出现的保留既有复习进度。
   - 存储失败（`modelContext.save()` 抛错）回滚上下文并向上抛出，由 ViewModel 展示"保存失败"。
   - 容器创建：`EnglishCoachApp` 用 `ModelContainer(for: MistakeRecord.self, ReviewItem.self)`；若创建失败降级为 `ModelConfiguration(isStoredInMemoryOnly: true)` 并在错题本顶部展示 `storageWarning`（"本地存储不可用，本次记录仅临时保存"）。

4. **结果页保存入口与防重**

   - 新增 `@MainActor protocol MistakeBookSaving`（`saveSpeakingResult` / `saveHomeworkResult`），`MistakeBookStore` 实现；`SpeakingAssessmentViewModel` 与 `HomeworkExplainViewModel` 注入可选 `mistakeBook: (any MistakeBookSaving)?`，新增 `private(set) var isSavedToMistakeBook` 与 `saveToMistakeBook()`。
   - 保存成功 → `isSavedToMistakeBook = true`，按钮变"已加入错题本"并禁用；新结果 / 重新录音 / 重新讲解 / 换图时复位为 `false`。
   - 保存失败 → `errorMessage = "保存到错题本失败，请重试。"`，`isSavedToMistakeBook` 保持 `false` 可重试。
   - 未生成结果时结果区不渲染，因此不存在可点击入口。
   - 备选：在 View 里直接调 store——会让"已保存/失败重试"状态散落在 View 且难测，故放到 ViewModel。

5. **错题本页面与学习报告（Swift Charts）**

   - `Features/MistakeBook/MistakeBookView`：`NavigationStack` + `ScrollView`，自上而下：存储警告（如有）→ 今日待复习（含"已复习/已掌握"按钮、所属目标句）→ 学习报告（薄弱词柱状图 Top 8，横向 `BarMark`；趋势 `LineMark` + `PointMark`，X 轴为日期；观察项列表；空态/数据不足说明）→ 记录列表（类别、摘要、时间；点进详情 `MistakeRecordDetailView`，详情含"删除"）。
   - 空态：说明 + "载入示例数据"按钮（调用 `loadSamplesIfNeeded()`），无虚构图表。
   - 薄弱词图表上限 `maxChartWords = 8`，超出部分在列表/详情中仍可见；全部为 0 时展示"暂无薄弱词"。
   - `RootTabView` 用 `MistakeBookView` 替换 `MistakeBookPlaceholderView`；删除占位视图文件。
   - 依赖注入：`EnglishCoachApp` 创建 `MistakeBookStore`（内部持有 `ModelContainer` / `ModelContext`）并 `.environment(store)`；界面不使用 `@Query`，因此无需额外挂 `.modelContainer`。`RootTabView` 通过环境取出 store 传给 `SpeakingAssessmentView(mistakeBook:)` 与 `HomeworkExplainView(mistakeBook:)`，两 View 再注入各自 ViewModel。

6. **示例数据**

   - `Resources/Samples/MistakeBook/sample-mistakes.json`：4 条固定 UUID 记录（3 条口语 + 1 条讲题，`daysAgo` 6/4/2/1）；薄弱词包含重复项（如 `usually` 2 次）便于图表可见，观察项含 `to`/`under` 演示"未评不计薄弱"。
   - 载入幂等：以固定 `id` 查重，已存在则跳过；全部已存在时返回 `false` 并提示"示例数据已存在"。

## 涉及的系统框架与权限（Info.plist 项）

- 框架：SwiftData（`@Model`/`ModelContainer`/`ModelContext`）、Swift Charts（`Charts`：`BarMark`/`LineMark`/`PointMark`）、SwiftUI、Observation、Foundation；无第三方依赖。
- Info.plist：不新增任何权限键，沿用既有 `NSCameraUsageDescription`、`NSMicrophoneUsageDescription`、`NSSpeechRecognitionUsageDescription`。
- `project.yml`：不需要新增配置（源目录已覆盖 `Core`/`Features`/`Resources`，系统框架由 Swift 自动链接）。

## 并发模型与失败兜底

- `MistakeBookStore`、`MistakeBookView`、两个既有 ViewModel 均为 `@MainActor`；SwiftData 只使用主上下文，数据量小，保存/查询同步执行，不引入后台上下文。
- 读取：`reload()` 用 `FetchDescriptor` 按 `createdAt` 倒序取记录、按 `nextReviewDate` 升序取复习项。
- 失败兜底：
  - 容器创建失败 → 内存容器 + `storageWarning` 横幅；
  - 写入失败 → 回滚并抛错，结果页提示"保存失败"且可重试，不改变"已加入"状态；
  - 示例 JSON 缺失或解码失败 → 提示"示例数据加载失败"，不影响已有记录；
  - 无记录/不足两条口语记录 → 空态或"数据不足"说明，不展示虚构图表；
  - 图表含未确认词 → 报告聚合仅取 `.substituted/.missing`，`.unclear` 只进观察项。

## Assumptions

- **A1**：iOS 17.0+ 模拟器与真机均可使用 SwiftData 与 Swift Charts；不需要额外权限。
- **A2**：只保存文本与数值摘要，不含音频、照片或儿童身份信息；示例数据不含真实儿童数据。
- **A3**：复习间隔固定 1/3/7 天并封顶 7 天，到期判定为 `nextReviewDate <= now`，不做通知与自适应算法。
- **A4**：进步趋势使用口语记录的内部连续分（仅已评分记录）；未评分记录不产生趋势点。
- **A5**：同一结果的重复保存由结果页 `isSavedToMistakeBook` 防重；人工改判后不自动更新已保存记录（可删除后重新保存）。
- **A6**：薄弱词 = 口语逐词状态中的读错与漏读；未确认词只进"待观察"。
- **A7**：示例数据通过固定记录 `id` 保证重复载入幂等，不覆盖用户自有记录。
- **A8**：`app-shell` 主规范中"错题本占位"场景随旧导航需求一起替换：增量用 REMOVED 移除旧需求 "App launches into three-feature navigation"、用 ADDED 新增 "App launches into three implemented features"（避免 MODIFIED 块被迫保留已失效的占位场景）。

## Risks / Trade-offs

- [SwiftData 模型后续演进/迁移] → 少字段、标量为主，逐词差异用 JSON 字符串；MVP 单版本不做迁移，后续变化走新 change。
- [示例数据 load 时间相对化导致复习日期随时间变化] → 记录 id 固定幂等；复习到期随载入时间自然推进，符合演示预期。
- [改判/删除造成记录与统计不一致] → 删除触发 `syncReviewItems` 重算；改判不自动更新已保存记录并在设计/说明中注明，可删除重存。
- [SwiftData 在模拟器/测试环境不稳定] → 存储层通过内存 `ModelContainer` 可单测；失败降级内存容器并提示。
- [图表词过多/为空] → 柱状图限制 Top 8，其余在列表可见；空态与数据不足有明确文案。
- [结果页新增保存按钮影响既有布局] → 以最小行内按钮接入结果区底部，不改变原有结果展示与管理逻辑。

## 实测记录（2026-12-26）

- 单元测试：147 个测试 / 29 个套件全部通过，含 `MistakeModelsTests`、`MistakeRecordFactoryTests`、`MistakeReportBuilderTests`、`ReviewSchedulerTests`、`MistakeSampleDataTests`、`MistakeBookStoreTests` 与两个 ViewModel 保存入口用例。
- 模拟器端到端（iPhone 16 / iOS 18.0，通过临时 UI 测试副本执行，不修改仓库测试）：
  - 空态展示"还没有错题记录"与"载入示例数据"；载入后出现 4 条记录、今日待复习 5 项、薄弱词柱状图、趋势折线图与观察项（`to`、`under` 仅作观察项，不进入薄弱点）。
  - 标记"已复习"后今日待复习由 5 项减为 4 项；进入详情删除记录后"全部记录"由 4 减为 3。
  - 口语跟读导入 `audio-test/12月26日 4.m4a` 后点"加入错题本"，按钮变为"已加入错题本"，错题本记录数由 3 变 4；拍照讲题选示例题目生成讲解后保存，记录数由 4 变 5，列表、观察项与趋势均同步更新。
- 未新增权限键与第三方依赖；`project.yml` 与 `Resources/Info.plist` 未改动。

## Migration Plan

- 无既有持久化数据与外部接口迁移；首次启动由 `ModelContainer` 自动创建本地 SQLite 存储。
- 主要影响文件：新增 `Core/MistakeBook/`（`MistakeModels`、`MistakeRecordFactory`、`MistakeReportBuilder`、`ReviewScheduler`、`MistakeSampleData`、`MistakeBookStore`）、`Features/MistakeBook/`（`MistakeBookView`、`MistakeRecordDetailView`）、`Resources/Samples/MistakeBook/sample-mistakes.json`；修改 `App/EnglishCoachApp.swift`、`App/RootTabView.swift`、`Features/HomeworkExplain/HomeworkExplainView.swift`、`Features/HomeworkExplain/HomeworkExplainViewModel.swift`、`Features/SpeakingAssessment/SpeakingAssessmentView.swift`、`Features/SpeakingAssessment/SpeakingAssessmentViewModel.swift`；删除 `Features/MistakeBook/MistakeBookPlaceholderView.swift`；`Tests/` 新增/更新。
- 回滚：移除 SwiftData 模型/容器、恢复占位页、删除结果页保存按钮与示例 JSON；本地数据库文件留在应用沙盒，不影响其他功能（重装应用即清除）。
