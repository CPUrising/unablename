# Proposal：homework-photo-quad-crop 拍照时四边形框选与透视校正

## Why

目前拍照或相册选题后直接进入 OCR 校对，只有到「拆成多题」才能调整题图范围；孩子难以在拍照时就选定题目区域。屏测反馈要求拍照时即可框选，并参考 BizScan 的「拍照 + 框选」：四点四边形自动检测、手动拖拽、`CIPerspectiveCorrection` 透视校正，让题目在识别前就被准确裁出。

## What Changes

### In Scope

- 拍照与相册选题统一先进入「框选题目范围」页：显示完整原图、自动检测的四边形（Vision `VNDetectRectanglesRequest`）与 4 个可拖拽角点；检测失败时回退默认内缩矩形并允许手动调整。
- 提供「整页」「重拍/重选」「下一步」「取消」；取消不创建题目、不发起识别。
- 确认后用 `CIPerspectiveCorrection` 将四边形拉正为矩形，再沿用现有预处理（方向归一、最长边限制、对比度）与 OCR 校对、讲解、拆题流程；拆题页矩形框选保留为一页多题时的补充。
- 四边形、检测、坐标换算与透视校正均为本地纯 Swift/Vision/CoreImage 实现，附单元测试；不引入第三方依赖。

### Out of Scope

- 不改动 `split-homework-photo` 的拆题算法与矩形框选（M-07 独立收尾，归档顺序在前）。
- 不做 BizScan 的放大镜、选区外遮罩、整框拖拽缩放、旋转计数与名片字段解析。
- 不改动讲解、评分、错题本与文件夹归类口径；不处理多页 PDF 或听力音频。
- 不新增权限键（沿用相机权限），不引入第三方库。

## Capabilities

### New Capabilities

（无）

### Modified Capabilities

- `homework-explain`: `Provide homework question image input` 增加拍照/相册后先框选四边形并透视校正，再进入识别与校对；取消不创建题目。

## Impact

- 代码：新增 `Features/HomeworkExplain/HomeworkQuad.swift`、`QuadDetector.swift`、`PerspectiveCorrector.swift`、`HomeworkCropView.swift`、`HomeworkCropViewModel.swift`；修改 `HomeworkImagePicker.swift`（采集后先框选再回调）与必要的坐标换算复用 `WorksheetRegionMapper`；新增 `Tests/HomeworkCropTests.swift`。
- 依赖：AVFoundation、PhotosUI、Vision、CoreImage、SwiftUI、Observation，均为系统框架；`project.yml` 无需变更。
- 课程技术要求：沿用 c（相机）、e（Vision/Core Image 图像处理）与 d（异步识别任务）；沿用 b 大模型讲解。
- 规范与流程：与 `split-homework-photo`、`detail-folder-assignment` 修改同一批讲题文件，实现时叠加在当前工作区；归档顺序保持 `split-homework-photo` → `detail-folder-assignment` → `homework-photo-quad-crop`。
