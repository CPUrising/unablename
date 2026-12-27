# Tasks：homework-photo-quad-crop 拍照时四边形框选与透视校正

## 1. 模型与坐标换算

- [x] 1.1 新增 `Features/HomeworkExplain/HomeworkQuad.swift`（四点归一化、像素换算）与 `HomeworkCropViewModel.swift`（`@MainActor @Observable`，points 顺序 TL/TR/BR/BL、默认内缩 6%、movePoint clamp、检测与处理状态），扩展 `WorksheetRegionMapper` 提供点级坐标换算；新增 `Tests/HomeworkCropTests.swift` 覆盖换算与默认框并通过。

## 2. 检测与透视校正

- [x] 2.1 新增 `QuadDetector.swift`（`VNDetectRectanglesRequest`，Vision 左下原点翻为左上原点，无结果返回 nil）与 `PerspectiveCorrector.swift`（`CIPerspectiveCorrection`，CI 左下原点翻转，失败返回 nil）；补充单测覆盖检测回退与校正输出并通过。

## 3. 框选 UI 与串联

- [x] 3.1 新增 `HomeworkCropView.swift`：完整原图 + 四边形描边 + 4 个拖拽手柄，按钮「整页」「重拍/重选」「下一步」「取消」；取消不回调、不创建题目。
- [x] 3.2 修改 `HomeworkImagePicker.swift`：拍照/相册先展示 `HomeworkCropView`，确认后把透视校正图交给 `onPickImage`；验证 `xcodegen generate` 后模拟器构建通过。

## 4. 验收

- [x] 4.1 运行 `xcodebuild -project EnglishCoach.xcodeproj -scheme EnglishCoach -destination 'platform=iOS Simulator,name=iPhone 16,OS=18.0' test` 全部通过，并确认 `project.yml`/Info.plist 未新增权限键与第三方依赖。
- [x] 4.2 屏测（由用户执行）：拍照/相册先框选，四边形可拖拽，确认后识别范围正确，取消不建题；真机相机验证范围单独记录。
- [x] 4.3 运行 `openspec validate homework-photo-quad-crop --strict` 通过，并在 `docs/开发计划.md` 队列登记该 change 与归档顺序。

## Workflow follow-up

- 归档顺序：`split-homework-photo` → `detail-folder-assignment` → `homework-photo-quad-crop`。
- 归档后更新 `docs/课程任务对齐.md` 与 `docs/开发计划.md` 状态列；屏测未确认项保留「待用户屏测」。
