# Tasks：mistake-book 错题本与学习报告

## 1. 数据模型与纯函数（Core/MistakeBook）

- [ ] 1.1 新建 `Core/MistakeBook/MistakeModels.swift`：定义 `MistakeRecord`、`ReviewItem` 两个 `@Model` 与 `StoredWordDiff`（Codable）；新增 `Tests/MistakeModelsTests.swift` 覆盖逐词差异 JSON 编解码往返并通过。
- [ ] 1.2 新建 `Core/MistakeBook/MistakeRecordFactory.swift`：从 `SpeakingAssessmentResult`（丢弃正确词、保留读错/漏读/未确认、未评分时 gradeTitle 为空）与讲题文本生成保存草稿；新增 `Tests/MistakeRecordFactoryTests.swift` 覆盖口语、讲题、未评分、无错误词并通过。
- [ ] 1.3 新建 `Core/MistakeBook/MistakeReportBuilder.swift`：实现薄弱词聚合（仅读错/漏读，按次数降序、同次数按字典序）、观察项聚合（未确认词）与趋势点（仅已评分、时间升序）；新增 `Tests/MistakeReportBuilderTests.swift` 覆盖聚合排序、未确认词排除、趋势过滤与空数据并通过。
- [ ] 1.4 新建 `Core/MistakeBook/ReviewScheduler.swift`：实现 1/3/7 天初始与顺延、封顶 7 天、到期筛选、已掌握词再次读错重置；新增 `Tests/ReviewSchedulerTests.swift` 覆盖各间隔、边界与重置并通过。
- [ ] 1.5 新增 `Resources/Samples/MistakeBook/sample-mistakes.json`（3 条口语 + 1 条讲题、固定 UUID、`daysAgo` 相对时间）与 `Core/MistakeBook/MistakeSampleData.swift`；新增 `Tests/MistakeSampleDataTests.swift` 验证至少 3 条、覆盖两类、id 唯一、坏 JSON 返回 nil 并通过。

## 2. 存储服务（MistakeBookStore）

- [ ] 2.1 新建 `Core/MistakeBook/MistakeBookStore.swift`：实现保存口语/讲题、按时间倒序读取、删除、示例数据幂等载入与 `syncReviewItems`；新增 `Tests/MistakeBookStoreTests.swift`（内存 `ModelContainer`）覆盖保存两类、倒序、删除后统计与复习项更新、示例重复载入不新增并通过。
- [ ] 2.2 在 `MistakeBookStore` 实现 `markReviewed`、`markMastered` 与已掌握词再次读错的复习重置；在 `MistakeBookStoreTests` 补充断言并通过。
- [ ] 2.3 在 `MistakeBookStore` 实现保存失败回滚抛错与内存容器降级（`storageWarning`）；在 `MistakeBookStoreTests` 覆盖降级场景并运行 `xcodegen generate` 后模拟器构建通过。

## 3. 结果页保存入口

- [ ] 3.1 定义 `MistakeBookSaving` 协议并让 `MistakeBookStore` 实现；为 `SpeakingAssessmentViewModel` 注入可选实现，增加 `saveToMistakeBook()`、`isSavedToMistakeBook` 及新结果/重新录音/切换目标句复位；更新 `Tests/SpeakingAssessmentViewModelTests.swift` 覆盖成功、失败、重复保存与复位并通过。
- [ ] 3.2 为 `HomeworkExplainViewModel` 注入可选保存实现，增加 `saveToMistakeBook()`、`isSavedToMistakeBook` 及换图/重新讲解复位；更新 `Tests/HomeworkExplainViewModelTests.swift` 覆盖成功、失败与复位并通过。
- [ ] 3.3 在 `SpeakingAssessmentView` 与 `HomeworkExplainView` 结果区增加"加入错题本"按钮（保存后变为"已加入错题本"并禁用，失败由错误横幅提示）；验证 `xcodegen generate` 后模拟器构建通过。

## 4. 错题本页面、报告与复习 UI

- [ ] 4.1 新建 `Features/MistakeBook/MistakeBookView.swift`（今日待复习含"已复习/已掌握"、学习报告区、观察项、记录列表、空态与"载入示例数据"、`storageWarning` 横幅）与 `MistakeRecordDetailView.swift`（详情与删除确认）；验证模拟器构建通过。
- [ ] 4.2 在学习报告区用 Swift Charts 实现薄弱词 Top 8 柱状图与口语进步趋势折线图，以及"暂无薄弱词/数据不足/无记录"空态说明；构建通过并在模拟器目检空态与载入示例后的图表。
- [ ] 4.3 更新 `App/EnglishCoachApp.swift` 挂载 `ModelContainer` 与 `MistakeBookStore` 环境注入、`App/RootTabView.swift` 用 `MistakeBookView` 替换占位并传递保存实现到两个结果页、删除 `MistakeBookPlaceholderView.swift`；验证 `xcodegen generate` 后模拟器构建通过并跑通 `Tests/AppRouterTests.swift`。

## 5. 集成验证与收尾

- [ ] 5.1 运行 `xcodebuild -project EnglishCoach.xcodeproj -scheme EnglishCoach -destination 'platform=iOS Simulator,name=iPhone 16,OS=18.0' test` 全部通过，并确认 `project.yml`/Info.plist 未新增权限键与第三方依赖。
- [ ] 5.2 在模拟器端到端验证：口语与讲题结果各保存一次后在错题本可见详情、薄弱词、观察项与趋势；删除记录后统计更新；载入示例数据可见待复习与图表；记录实测结果。
- [ ] 5.3 运行 `openspec validate mistake-book --strict` 通过。

## Workflow follow-up

- 归档 `mistake-book`：其 `app-shell` 增量（REMOVED 旧导航需求 + ADDED 新导航需求）以已归档主规范为基线，归档时同步新建并合并 `mistake-book` 主规范。
- 归档后更新 `docs/课程任务对齐.md`：错题本状态改为已实现、演示脚本第 3 项与错题样例样本状态补齐。
- 后续可选 change：孩子自执行练习模式、错题本导入导出或复习通知（另起 change，不塞入本次）。
