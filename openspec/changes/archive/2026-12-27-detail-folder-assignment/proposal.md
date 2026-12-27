# Proposal：detail-folder-assignment 详情页统一归类入口

## Why

孩子在讲解或练习的详情页里找不到「归入文件夹」：拍题侧的归类只发生在「开始讲解」时，讲解前题目甚至还没入库；口语跟读进入句子后只能退回列表点 `…` 才能改归属。两处应统一为详情页右上角的 `…` 菜单，支持讲解前保存归类、练习中改归属，且不打断当前任务。

## What Changes

### In Scope

- 拍题讲解详情页、口语跟读练习详情页右上角新增 `…` 菜单，含「选择文件夹」，统一打开共用 `FolderBrowser`（可新建文件夹、逐级选择、移回未归类）。
- 拍题新草稿选择文件夹时即保存题目到题库并归入目标文件夹，无需先生成讲解；讲解前空草稿不创建题目。已入库题目改归属立即生效，不改题干/题型/讲解版本。
- 口语当前句（含内置示范句与自定义素材）在练习页即可改归属，内置句受保护但仍可归类；改归属不重置选句、录音、评测结果或建议。
- 归类失败给出提示并可重试；目录服务不可用时入口禁用并说明，不影响讲解/练习。
- 保留列表行 `…` 既有归类、收藏、重命名、删除等入口与 `split-homework-photo` 的拆题流程。

### Out of Scope

- 不改动 `split-homework-photo` 的拆题算法、批量保存与回滚逻辑（其未归档改动保持独立）。
- 不新增资料类型、不改动题型、评分、建议与错题本口径。
- 不在详情页新增重命名/收藏/删除等管理动作（仍由列表行菜单承担）。
- 不引入第三方依赖，不新增权限键。

## Capabilities

### New Capabilities

（无）

### Modified Capabilities

- `homework-explain`: `Assign captured homework during review` 增加详情页右上角归类入口；新草稿选目录即可保存入库，无需讲解；改归属立即生效且不改讲解历史。
- `speaking-assessment`: `Choose a destination for demonstration audio` 扩展为练习详情页也可调整当前句归属，内置与自定义句一致，改归属不重置练习状态。

## Impact

- 代码：`Features/HomeworkExplain/HomeworkExplainView.swift`、`HomeworkExplainViewModel.swift`、`HomeworkLibrary.swift`（保存草稿与归类）；`Features/SpeakingAssessment/SpeakingAssessmentView.swift`（详情页 `…` 菜单与 sheet）；复用 `Features/LearningFolders/FolderBrowser.swift`、`Core/LearningFolders/`。
- 依赖：仅 SwiftUI、SwiftData、Observation 既有实现；无新增第三方库与权限键，`project.yml` 无需变更。
- 课程技术要求：沿用已覆盖的 b/c/d/e；本 change 不新增技术要求映射。
- 规范与流程：活动 change `split-homework-photo` 尚未归档且与本 change 修改同一批讲题文件，实现时需在其工作区基础上叠加，归档顺序保持 `split-homework-photo` 在前、本 change 在后；本 change 不修改其拆题需求与实现。
