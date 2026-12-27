# Design：homework-photo-quad-crop 拍照时四边形框选与透视校正

## Context

见 `proposal.md`（Why）。当前 `HomeworkImagePicker` 用 `UIImagePickerController` 拍照、`PhotosPicker` 选相册，回调 `onPickImage(UIImage)` 后由 `HomeworkExplainViewModel.loadImage` 做 `ImagePreprocessor.prepare`（方向归一、最长边 2048、对比度）→ `recognizePage` OCR → 校对/拆题。`split-homework-photo`（未归档）在拆题页提供矩形框选（`WorksheetRegionPicker`、`WorksheetRegionMapper`），`detail-folder-assignment`（已实现待归档）改详情页归类。

参考实现 `BizScan` 提供 `CardQuad`/`VisionCardDetector`（`VNDetectRectanglesRequest`，confidence 0.4、aspectRatio 0.35–2.2、minimumSize 0.2）、`ImageLayout`（aspectFit 居中矩形换算）、`CoreImageCorrector`（`CIPerspectiveCorrection`，CI 左下原点翻转）。这些都是系统框架，符合项目无第三方依赖与 iOS 17 约束。

## Goals / Non-Goals

**Goals:**

- 拍照与相册选题后先框选，四边形可自动检测并拖拽微调
- 透视校正后再走现有预处理与 OCR，保证识别范围与框选一致
- 取消/重拍/重选不创建题目；检测失败回退默认矩形
- 坐标换算与校正纯函数可单测；与 M-07、detail-folder-assignment 叠加不冲突

**Non-Goals:**

- 不做放大镜、选区外遮罩、整框拖拽缩放、旋转计数与名片字段解析
- 不改拆题算法与矩形框选、不改讲解/评分/错题本/文件夹口径
- 不处理多页 PDF/听力音频，不引入第三方依赖或新增权限

## Decisions

1. **数据模型与坐标系**

   - 新增 `HomeworkQuad`：`topLeft/topRight/bottomRight/bottomLeft` 四点，归一化、**左上原点**（与 `WorksheetLine.rect` 一致），提供 `points`、`pixelPoints(in:)`。
   - `HomeworkCropViewModel`（`@MainActor @Observable`）：持有 `originalImage: UIImage`、`points: [CGPoint]`（顺序 TL/TR/BR/BL）、`isProcessing`、`errorMessage`、`detectionConfidence`；`movePoint(at:to:)` clamp 0...1；`detectIfNeeded()` 调检测器；`process()` 返回校正后的 `UIImage`。
   - 坐标换算复用/扩展 `WorksheetRegionMapper`：`imageRect(container:imageSize:)` 计算 aspectFit 显示矩形；`point(_:in:)`/`normalized(_:in:)` 在视图点与归一化点间换算；`pixelPoints` 用 `cgImage.width/height`（避免 `UIImage.scale` 干扰）。

2. **自动检测与回退**

   - `QuadDetector`（协议 + `VisionQuadDetector`）：`VNDetectRectanglesRequest`，参数同 BizScan（maximumObservations 1、minimumConfidence 0.4、minimumAspectRatio 0.35、maximumAspectRatio 2.2、minimumSize 0.2、quadratureTolerance 30）；把 Vision 左下原点归一化翻为左上原点；无结果返回 nil。
   - 默认四点：内缩 6% 的矩形（0.06/0.94），检测失败/无结果时使用，允许手动拖拽。

3. **透视校正**

   - `PerspectiveCorrector`（协议 + `CoreImagePerspectiveCorrector`）：输入 `CGImage` 与像素四边形，`CIPerspectiveCorrection` 的 inputTopLeft/TopRight/BottomRight/BottomLeft 用 `CIVector(x: point.x, y: imageHeight - point.y)`（CI 左下原点）；输出 `CGImage`，失败返回 nil 并提示。
   - 流程：`HomeworkCropViewModel.process()` 在后台 Task 执行 `PerspectiveCorrector.correct` → 得到校正图 → 交给 `HomeworkExplainViewModel.loadImage`（其内部仍做方向归一/限边/对比度）。**不在框选页重复做 `ImagePreprocessor.prepare`**，避免重复降采样。

4. **UI 串联**

   - `HomeworkImagePicker` 增加 `@State private var pendingImage: UIImage?`：拍照/相册回调先存 `pendingImage` 并展示 `HomeworkCropView`（sheet/fullScreenCover），不再直接 `onPickImage`。
   - `HomeworkCropView`：完整原图（aspectFit）+ 四边形描边 + 4 个圆形手柄（DragGesture）；底部提示检测置信度或“未检测到边界，请手动调整”；按钮「整页」「重拍/重选」「下一步」；取消关闭且不回调。
   - 确认：`pendingImage = nil`，`onPickImage(correctedImage)` 进入既有 `loadImage`；重拍/重选清空 `pendingImage` 并重新打开对应采集入口。

5. **与现有拆题/归类的关系**

   - 框选发生在 `loadImage` 之前，`WorksheetPage.image` 就是校正后的图，`WorksheetPart.box` 与矩形框选坐标含义不变；拆题页矩形框选保留。
   - `HomeworkExplainViewModel`、`HomeworkLibrary` 不改；`detail-folder-assignment` 的详情页 `…` 菜单不受影响。

6. **涉及的系统框架与权限**

   - 框架：AVFoundation（相机权限与 `UIImagePickerController`）、PhotosUI、Vision（`VNDetectRectanglesRequest`）、CoreImage（`CIPerspectiveCorrection`）、SwiftUI、Observation。
   - Info.plist：沿用 `NSCameraUsageDescription`，无新增权限键；`project.yml` 无需变更。

## 并发模型与失败兜底

- UI 与状态：`@MainActor @Observable HomeworkCropViewModel`；检测与透视校正在后台 Task 执行（`Task.detached`），结果回主线程。
- 失败兜底：检测失败/无结果 → 默认内缩矩形；校正失败 → 提示并允许重试或整页；取消/重拍/重选不创建题目；OCR/讲解沿用现有失败提示。

## Assumptions

- 首版不做旋转按钮与放大镜；四边形按 TL/TR/BR/BL 固定顺序，避免交叉四边形。
- 参考 BizScan 的检测阈值直接复用，若实拍误检可后续调参（集中在 `VisionQuadDetector` 常量）。
- 归档顺序：`split-homework-photo` → `detail-folder-assignment` → `homework-photo-quad-crop`。

## Risks / Trade-offs

- [拍照后多一步框选增加操作成本] → 默认自动检测 + 可一键整页/下一步，取消可回退；收益是识别范围准确。
- [透视校正后图像坐标变化影响 OCR 行框选] → 校正发生在 OCR 之前，OCR 行与裁剪都在同一坐标系，拆题逻辑无需改。
- [误检四边形导致题目被裁掉] → 显示检测置信度并允许手动拖拽/整页；保存前仍可校对。
- [与 M-07 同时修改 `HomeworkImagePicker` 等文件产生冲突] → 实现时只在该文件叠加 pendingImage 分支，不改拆题相关代码；归档顺序在前者在先。

## Migration Plan

- 无数据模型与持久化结构迁移；`HomeworkExplainViewModel.loadImage` 接口保持不变。
- 实现顺序：模型与坐标换算 → 检测/校正 → 框选 UI → 串联 `HomeworkImagePicker` → 单测与构建。
- 回滚：移除 `pendingImage` 分支与新增文件，恢复采集后直接 `onPickImage` 即可。
