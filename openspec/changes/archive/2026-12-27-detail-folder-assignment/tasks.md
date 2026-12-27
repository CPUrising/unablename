# Tasks：detail-folder-assignment 详情页统一归类入口

## 1. 拍题详情页归类

- [x] 1.1 在 `HomeworkExplainViewModel` 新增 `prepareAssignment(in:)`（空题干提示且不建题；已入库且未显式选目录直接返回 key；否则调用 `submitQuestion` 入库并归类）与 `syncDestinationAfterAssignment()`；在 `Tests/HomeworkExplainViewModelTests.swift` 新增用例覆盖空草稿、新草稿入库归类、已入库不重复提交并通过。
- [x] 1.2 在 `HomeworkExplainView.detail` 的 `.toolbar` 增加右上角 `…` 菜单（「选择文件夹」→ `FolderBrowser`），点击先 `prepareAssignment` 再展示浏览器；sheet 关闭后调用 `syncDestinationAfterAssignment` 并按需 `revealSubmission()`，目录不可用时禁用并提示；`destinationMenu` 文案改为「归入文件夹」；验证 `xcodegen generate` 后模拟器构建通过。
- [x] 1.3 在 `Tests/HomeworkBrowseTests.swift` 补充“改归属立即生效且不改题干/题型/讲解版本与提交时间、目录失效重试不重复讲解”的用例并通过。

## 2. 口语详情页归类

- [x] 2.1 在 `SpeakingAssessmentView.readingDetail` 的 `.toolbar` 增加右上角 `…` 菜单（「选择文件夹」→ `FolderBrowser`），key 为 `.reading(selectedSample.id)`，目录不可用时禁用并提示；验证 `xcodegen generate` 后模拟器构建通过。
- [x] 2.2 在 `Tests/SpeakingAssessmentViewModelTests.swift`（或 `Tests/SpeakingBrowseTests.swift`）补充用例：对内置句与自定义句调用 `LearningFolderStore.update { $0.assign(.reading(sample.id), to: folder) }` 后，列表 `browser.results` 与路径同步更新，且 `SpeakingAssessmentViewModel` 的选句、评测结果、建议与尝试状态保持不变，通过测试。

## 3. 验收

- [x] 3.1 运行 `xcodebuild -project EnglishCoach.xcodeproj -scheme EnglishCoach -destination 'platform=iOS Simulator,name=iPhone 16,OS=18.0' test` 全部通过，并确认 `project.yml`/Info.plist 未新增权限键与第三方依赖。
- [x] 3.2 屏测（由用户执行）：拍题新草稿通过右上角 `…` 选目录即入库且可在题库找到、已入库题改归属立即生效、口语练习页对内置句与自定义句改归属且不重置录音/结果；空草稿不建题、目录不可用时入口禁用。
- [x] 3.3 运行 `openspec validate detail-folder-assignment --strict` 通过，并在 `docs/开发计划.md` 队列中登记该 change 与归档顺序。

## Workflow follow-up

- 归档顺序：先归档 `split-homework-photo`（其未提交改动与本 change 共用讲题文件），再归档 `detail-folder-assignment`。
- 归档后更新 `docs/课程任务对齐.md` 与 `docs/开发计划.md` 状态列；屏测未确认项保留「待用户屏测」。
