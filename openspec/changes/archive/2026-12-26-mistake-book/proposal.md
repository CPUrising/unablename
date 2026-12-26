# Proposal：mistake-book 错题本与学习报告

## Why

当前"拍照讲题"和"口语跟读"的结果都只在单次会话内展示：家长离开页面即丢失，无法回看孩子常错的词、也看不到多次练习的进步。三个 MVP 功能中只有"错题本与学习报告"仍是占位页。本 change 用 SwiftData 本地保存错题记录、用 Swift Charts 呈现薄弱词分布与进步趋势，并给出简单的间隔复习提醒和"没听清（待观察）"栏位，让前两个功能的结果沉淀为可复习的闭环。

## What Changes

- In Scope
  - **本地错题存储（SwiftData）**：保存两类记录——口语评测记录（目标句、等级或未评分、已确认/总词数、逐词差异含读错/漏读词与听到词、未确认词作为观察项、内部连续分、时间）与讲题记录（题目文本、讲解文本、时间）；支持列表、详情与删除；只存文本，不存音频与照片。
  - **结果页保存入口**：口语跟读结果区与拍照讲题结果区新增"加入错题本"动作；保存成功有反馈，同一结果重复点击不产生重复记录。
  - **薄弱词与观察项**：按出现次数聚合"读错/漏读"词形成薄弱词排行；未确认词（没听清、本次未评）单列为"待观察"，不计入薄弱点、不扣分，延续已归档的口语诚实反馈口径。
  - **学习报告（Swift Charts）**：展示薄弱词分布柱状图与口语练习进步趋势（按时间展示内部连续分/已确认词数变化），数据不足时显示空态引导。
  - **间隔复习**：对薄弱词条目按简单间隔（1 / 3 / 7 天）计算下次复习日期，首页展示"今日待复习"，支持标记"已复习"与"已掌握"；仅在应用内提示，不发系统通知。
  - **错题本页面替换占位**：错题本 tab 展示真实页面（今日待复习、记录列表、学习报告、示例数据入口）。
  - **示例数据**：`Resources/Samples/MistakeBook/` 提供 ≥3 条文本示例记录，空态可一键载入，便于演示。
- Out of Scope
  - 账号、iCloud/云同步、多端；导入导出文件（PDF/CSV）。
  - 保存或回放音频、题目照片附件。
  - 编辑已保存的题目/讲解/逐词标注；重新调用大模型或重新识别。
  - 系统推送/本地通知、自适应遗忘曲线算法、家长端周报生成。
  - 改动现有讲题与口语评测的识别、评分、建议口径（沿用已归档规范，未确认词绝不进入薄弱词）。

## Capabilities

### New Capabilities

- `mistake-book`: 错题记录的本地持久化与增删查、从讲题/口语结果保存、薄弱词与观察项聚合、学习报告图表、间隔复习状态与示例数据。

### Modified Capabilities

- `app-shell`: 错题本入口由"开发中占位内容"改为真实错题本功能页面，移除"占位内容说明功能尚未开放"的场景。

## Impact

- 代码：新增 `Core/MistakeBook/`（SwiftData 模型、薄弱词聚合/复习排期/趋势序列/示例数据解码等纯函数与存储服务）、`Features/MistakeBook/`（列表、详情、学习报告、复习视图与 ViewModel；替换 `MistakeBookPlaceholderView`）；`Features/SpeakingAssessment/SpeakingAssessmentView.swift` 与 `Features/HomeworkExplain/HomeworkExplainView.swift` 增加"加入错题本"入口；`App/EnglishCoachApp.swift` 挂载 SwiftData 容器并注入错题存储；`Resources/Samples/MistakeBook/` 新增示例 JSON；`Tests/` 新增与更新用例。
- 依赖：仅系统框架 SwiftData、SwiftCharts、SwiftUI、Observation、Foundation；不引入第三方库；不新增权限键，`project.yml` 无需新增权限配置。
- 课程技术要求：本 change 不新增传感器/网络/AI 能力；沿用已覆盖的 **b**（复用讲题结果）、**c/d/e**（沿用口语识别与录音结果），主要补齐 MVP 第 3 项的数据持久化与可视化（SwiftData + Swift Charts）。
- 规范与流程：`openspec/specs/` 目前无 `mistake-book` 主规范，本 change 归档时新建；`app-shell` 增量以已归档主规范为基线。
