# Design

## Context

`HomeworkExplainViewModel.selectedImage` 已表示当前题目的图片：拍照或相册流程保存采集并校正后的图片，打开拆图生成的 `HomeworkEntry` 时则从该题的 `worksheetImage` 恢复对应裁剪图。`MistakeRecord` 目前只有文本、数值摘要和来源快照，保存错题时没有接收图片，因此详情只能展示文本。

本设计只改变讲题错题的图片快照传递与持久化，不改变题库拆图、讲解生成、口语错题或报告逻辑。

## Goals / Non-Goals

**Goals:**

- 让每条新讲题错题持有独立的可选题目图片，并与题干、讲解在同一次本地保存中提交。
- 直接采用保存动作发生时的当前题目图片，使拆图错题自然对应当前小题裁剪图。
- 旧记录和无图题继续可用，图片不依赖来源题目存续。

**Non-Goals:**

- 不建立错题与题库之间的图片引用关系，不新增图片文件管理器或独立图片表。
- 不修改既有题图，不在错题详情提供编辑、裁剪或放大能力。

## Decisions

### 1. 在错题模型保存可选 JPEG 数据

在 `MistakeRecord` 增加 `@Attribute(.externalStorage) var questionImageData: Data?`，并在初始化器中提供默认 `nil`。`MistakeRecordFactory.homeworkRecord` 接收同名可选参数；口语记录与示例数据不传图片，保持原边界。

采用错题自带数据而不是只存 `entryID` 或引用 `HomeworkEntry.worksheetImage`，因为来源标识可能失效，且删除源题后仍必须回看。`externalStorage` 避免把较大的图片直接嵌入主记录行；SwiftData 随记录删除管理其外部存储内容。

### 2. 保存入口传递编码后的数据

将 `MistakeBookSaving.saveHomeworkResult` 扩展为接收 `questionImageData: Data?`，并保留 `entryID` 的来源快照职责。`MistakeBookStore` 只持久化传入数据，不反查题库、不依赖 UIKit；测试替身同步记录图片参数。

`HomeworkExplainViewModel.saveToMistakeBook()` 从当前 `selectedImage` 编码图片，与 `explainedQuestion` 对应的讲解一起保存。即使 `includeImage == false`，只要当前题目有图仍保存快照；该开关只控制是否向大模型发送图片。

### 3. 复用现有图片规范化逻辑

编码复用 `HomeworkExplainViewModel.prepareForVision(_:)` 的方向归一化、白底合成、最长边 2048 和 JPEG 压缩逻辑，避免新增另一套图片处理实现。它只生成错题自己的新数据，不修改 `selectedImage` 或题库图片，因此拆图题保存的仍是当前小题内容，而非原整页。

备选方案是直接保存原图 JPEG/PNG；未采用是因为会增加存储占用，并需要额外处理 EXIF 方向与透明背景。2048 的最长边足以支持本题作业文字回看，且与现有读图输入口径一致。

### 4. 保存保持原子失败语义

先完成图片编码，再调用存储；当前有图但编码失败时按保存失败处理，不写只有文本的半条记录，并保留讲解供重试。无图时直接传 `nil`，不视为失败。

存储继续通过现有 `insertAndSync` 一次插入并 `context.save()`。写入失败沿用 `rollback()`、`reload()` 和错误提示，只有成功后才设置 `isSavedToMistakeBook`。

### 5. 详情只读取错题自身图片

`MistakeRecordDetailView` 在题干前增加可选“题目图片”区块，用 `UIImage(data:)` 解码后以 `scaledToFit` 展示。图片为 `nil` 或数据无法解码时不展示图片区块，仍完整展示题干和讲解；不从来源题库补图，也不显示占位图。

## Risks / Trade-offs

- [大图编码可能短暂占用主线程] → 复用最长边 2048 的有界编码，避免处理原始超大图；本 change 不引入额外异步保存状态。
- [可选字段的 SwiftData 自动迁移在旧数据上失败] → 保持字段可选且默认 `nil`，用既有持久容器重开测试覆盖无图记录；迁移失败仍沿用存储不可用提示，不删除旧库。
- [图片字节不同但视觉相同导致测试脆弱] → 测试验证数据可解码及关键像素/尺寸，跨编码比较时不依赖 JPEG 字节完全相等。
- [损坏图片无法显示] → 按无图详情回退，文本内容保持可读，不猜测替代图片。

## Migration Plan

1. 发布带有新可选字段的模型，由 SwiftData 对现有本地库执行轻量迁移，不编写手工迁移脚本。
2. 既有记录迁移后 `questionImageData == nil`，保持原文本详情；不回填图片。
3. 若构建回滚到旧版本，旧版本不读取新增字段；本 change 不承诺旧版本主动删除新字段或继续使用其中的图片。

## Frameworks / Permissions

- 框架：Foundation（`Data`）、SwiftData（模型与外部存储）、UIKit（`UIImage`、JPEG 编码）、SwiftUI（详情图片展示）。
- 权限：无新增 Info.plist 项。既有 `NSCameraUsageDescription` 与相册选择流程不变；本 change 不新增麦克风、语音识别或网络访问。

## Concurrency / Failure Fallback

`HomeworkExplainViewModel` 与 `MistakeBookStore` 继续保持 `@MainActor`，保存动作、模型插入和 `isSavedToMistakeBook` 更新在同一线程边界内完成，不新增 `Task` 或跨 actor 的可变状态。图片编码是同步的有界本地处理；编码失败则不写记录，数据库失败沿用现有回滚，详情解码失败则回退为纯文本。

## Assumptions

- `selectedImage` 在生成当前讲解后仍对应该题；现有换图、打开题目和重新挂图流程都会重置旧讲解。
- 拆图入口已经保证每个 `HomeworkEntry.worksheetImage` 只包含该小题，当前需求不重新校验裁剪正确性。
- 保存可缩放 JPEG 快照即可满足“关联原题图”，不要求保留采集图片的原始字节或拆图前整页。
