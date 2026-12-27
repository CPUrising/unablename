# Proposal：mistake-homework-image 错题关联题目图片

## Why

错题本目前只保存讲题的题干、讲解和来源信息，孩子回看时看不到对应题图。拆图后各题的裁剪图片已经保存在题库中，但加入错题本时也没有随记录保留，无法核对该错题对应图片的哪一部分。

## Intent

保存讲题错题时，同时保存当前题目的图片快照；拆图产生的错题保存对应小题的裁剪图。错题详情可直接查看题图，源题目删除后仍可独立回看。

## What Changes

### In Scope

- 讲题结果加入错题本时，将当前题目图片编码并保存到该条错题；无图片的文本题仍可正常保存。
- 拍照、相册和拆图题目统一处理；拆图题保存该题对应的裁剪图片，不拿整页或其他小题图片代替。
- 错题详情在题干前展示已保存题图；旧记录没有图片时保持文本详情，不生成占位图或猜测来源图片。
- 图片作为错题自身内容持久化，源题目删除后仍保留；删除错题时一并删除其图片数据。
- 覆盖图片保存、重启读取、拆图关联和源题目删除后的单元测试与屏测。

### Out of Scope

- 不保存口语录音、不改变口语错题和学习报告口径。
- 不额外保存拆图前的整页图片；本 change 只关联当前题目的对应图。
- 不给旧错题回填或按文字匹配图片，不改动题库既有图片保存策略。
- 不引入图片编辑、放大查看、云同步或第三方依赖。

## Capabilities

### New Capabilities

（无）

### Modified Capabilities

- `mistake-book`: 讲题错题由纯文本记录扩展为可包含题目图片快照；详情展示对应题图；源资料删除后图片仍随错题独立保留。

## Impact

- 代码：`Core/MistakeBook/MistakeModels.swift`、`MistakeRecordFactory.swift`、`MistakeBookStore.swift`、`Features/HomeworkExplain/HomeworkExplainViewModel.swift`、`Features/MistakeBook/MistakeRecordDetailView.swift` 与相关测试替身和测试。
- 存储：`MistakeRecord` 增加可选题目图片数据字段，使用 SwiftData 外部存储；旧记录该字段为空，无需手工数据迁移。
- 依赖：仅 Foundation、SwiftData、UIKit、SwiftUI；无新增权限或第三方库。
- 课程技术要求：沿用 **e**（题目图片处理与本地图像能力），不改变 b/c/d 的既有映射。
