# Design：detail-folder-assignment 详情页统一归类入口

## Context

见 `proposal.md`（Why）。当前讲题详情页 `HomeworkExplainView.detail` 的 `destinationMenu` 文案为「讲解后归入」，只有 `startExplanation` 才调用 `submitQuestion` 入库并 `place()`；`HomeworkExplainViewModel.destination` 支持 `.automatic(UUID?)` / `.chosen(UUID?)`，`HomeworkLibrary.place(_:in:)` 与 `placementError` 已具备独立归类与失败重试能力。口语 `SpeakingAssessmentView.readingDetail` 没有任何归类入口，列表行菜单已有 `FolderBrowser(request: .assign(.reading(sample.id)))`，内置句（`speaking-01..03`）与自定义句共用 `.reading(String)` 键，`FolderTree.reconcile` 仅清理不存在的 `custom-` 前缀键。

工作区尚有未提交且未归档的 `split-homework-photo`（M-07），其改动文件与本 change 重叠（`HomeworkExplainView/ViewModel/Library`）。本 change 的实现必须叠加在该工作区之上，不能回滚或覆盖其拆题实现。

## Goals / Non-Goals

**Goals:**

- 两个详情页统一使用右上角 `…` 菜单 →「选择文件夹」→ 共用 `FolderBrowser`，视觉与交互一致
- 拍题新草稿在讲解前即可保存并归类；已入库题目改归属立即生效，不影响讲解版本与状态
- 口语当前句改归属立即生效，不重置录音、结果、建议与练习状态，内置句与自定义句行为一致
- 失败可重试、目录不可用时禁用并说明；复用现有存储与单测基础设施

**Non-Goals:**

- 不改动 `split-homework-photo` 的拆题算法、UI 与回滚逻辑
- 不在详情页新增重命名/收藏/删除（仍由列表行菜单承担）
- 不改动题型、评分、建议、错题本与历史口径
- 不新增依赖、权限键或数据模型字段

## Decisions

1. **共用归类菜单组件**

   - 新增 `Features/LearningFolders/MaterialFolderMenu.swift`：`MaterialFolderMenu(label: @ViewBuilder, key: MaterialKey, action: () -> Void)`，内部为 `Menu { Button("选择文件夹", systemImage: "folder") }`，触发外部传入的 action；`disabled` 与说明文案由调用方按 `folders.available` 控制。
   - 两个详情页各自在 `.toolbar` 增加 `ToolbarItem(placement: .topBarTrailing)`：`Menu { Button("选择文件夹", systemImage: "folder") { folderRequest = .assign(key) } } label: { Image(systemName: "ellipsis.circle") }`，`accessibilityLabel` 分别为「管理题目」/「管理跟读素材」。`FolderBrowser` 已自带「新建文件夹」「逐级进入」「归入此文件夹」「移回未归类」，无需再写选择器。
   - 被否备选：在详情页内嵌目录 Picker（拍题现有 `destinationMenu`）——与列表的 `FolderBrowser` 交互不一致，也无法新建文件夹；统一走 `FolderBrowser` 成本更低、行为一致。

2. **拍题：草稿保存与归类**

   - `HomeworkExplainViewModel` 新增 `prepareAssignment(in library: HomeworkLibrary) -> MaterialKey?`：
     - `trimmedQuestionText.isEmpty` → 设置 `errorMessage = "请先输入或确认识别到的题目文字。"`，返回 nil；
     - 已有 `entryID` 且 `destination` 为 `.automatic(nil)`（未显式选择目录）→ 直接返回 `.homework(entryID)`，由 `FolderBrowser` 完成归类；
     - 否则调用现有 `submitQuestion(in: library)`（写入/合并题干、题型、提交时间，并按 `destination` 归类）后返回 `.homework(entryID)`；保存失败时 `saveWarning` 保留现有文案，返回 nil。
   - 详情页 `…` 菜单点击时：`guard let key = viewModel.prepareAssignment(in: library) else { return }`，再 `folderRequest = .assign(key)`。这样新草稿在选定文件夹前就已入库（符合“讲解前即可归入文件夹”），且已入库题目不会被重复提交或改变 `submitted`。
   - `FolderBrowser` 关闭后：若 `entryID != nil` 且 `folders.tree.assignments[key]` 与 `destination.id` 不一致，调用 `viewModel.syncDestinationAfterAssignment()` 把 `destination` 归位为 `.automatic(nil)`、`placementError = nil`，避免下次 `submitQuestion` 又把旧 `destination` 写回去。`revealSubmission()` 在题库筛选隐藏该题时切回全部并显示（复用现有逻辑）。
   - `destinationMenu` 文案由「讲解后归入」改为「归入文件夹」，行为不变（仅影响新题的默认目录）；空草稿点击 `…` 的「选择文件夹」时走 `prepareAssignment` 的空文案提示，不创建题目。
   - 被否备选：仅改 `destination` 状态、等讲解时才入库——不满足“讲解前就能归入文件夹”的核心诉求。

3. **口语：练习详情页归类**

   - `SpeakingAssessmentView` 增加 `@State private var detailFolderRequest: FolderRequest?`，在 `readingDetail` 的 `.toolbar` 增加右上角 `…` 菜单：动作 `detailFolderRequest = .assign(.reading(viewModel.selectedSample.id))`，`folders.available` 为 false 时禁用；`.sheet(item: $detailFolderRequest) { FolderBrowser(request: $0) }`。
   - 归类只写 `folders.tree.assignments[.reading(selectedSample.id)]`，`SpeakingAssessmentViewModel` 无需新增方法、无需改动；列表 `browser.results` 与 `MaterialPath` 由 `folders.tree` 驱动自动更新，练习状态机不受影响。`FolderBrowser` 失败时自身弹「未能完成整理」并停留在浏览器，可重试。
   - 被否备选：在 ViewModel 增加 `place(in:store:)`——不必要，归类只涉及目录树，且内置句不应触发素材写入。

4. **状态与并发**

   - 两个 ViewModel 已是 `@MainActor @Observable`；`prepareAssignment` 与 `syncDestinationAfterAssignment` 均在主线程执行，不引入新 Task。
   - `FolderBrowser` 的 `store.update` 为先写副本、成功后再替换 `tree`，失败抛错并保留原树，与现有列表归类一致。
   - 讲题详情页在 `.explaining` 中允许打开 `…` 菜单，但归类只改目录树，不触碰 `explainTask` 与版本写入；若不希望打断阅读，菜单在 `.explaining` 时禁用「选择文件夹」（默认不禁用，因归类无冲突）。

5. **涉及的系统框架与权限**

   - 框架：SwiftUI（`Menu`、`toolbar`、`sheet`）、SwiftData（既有 `LearningFolderStore`、`HomeworkLibrary`）、Observation、Foundation；无新增第三方依赖。
   - Info.plist：沿用现有键，不新增权限；`project.yml` 无需变更。

## Risks / Trade-offs

- [新草稿选目录即入库，用户取消校对会留下题目] → 这是需求本身（讲解前可保存归类）；空草稿不创建；列表已有删除入口可撤销，设计稿在菜单说明中提示“选定文件夹后将保存到题库”。
- [与未归档的 `split-homework-photo` 修改同一文件产生冲突] → 实现时在其工作区基础上叠加小改，不改动拆题相关代码；归档顺序保持其在先。
- [改归属后返回列表看不到该题（被目录筛选隐藏）] → 拍题沿用 `revealSubmission()` 切回全部；口语在详情页显示 `MaterialPath`，返回列表保留当前目录并可在“全部素材”找到，必要时将 `browser.scope` 切到 `.all`。
- [目录服务不可用导致入口失效] → 入口禁用并在详情页显示现有 `folders.warning` 提示，不影响讲解/录音/评测。
- [已入库题目被 `prepareAssignment` 重复提交] → 已有 `entryID` 且未显式选目录时直接返回 key，不调用 `submitQuestion`，避免改变提交时间与触发合并。

## Migration Plan

- 无数据模型与持久化结构迁移；`FolderTree` 键规则不变。
- 实现顺序：先加拍题 `prepareAssignment` 与详情页 `…` 菜单，再加口语详情页 `…` 菜单，最后统一文案与单测。
- 归档顺序：`split-homework-photo` 先归档，随后归档 `detail-folder-assignment`。
- 回滚：删除两个详情页的 toolbar 菜单与 `prepareAssignment`/`syncDestinationAfterAssignment`，恢复 `destinationMenu` 原文案即可，无数据回滚成本。
