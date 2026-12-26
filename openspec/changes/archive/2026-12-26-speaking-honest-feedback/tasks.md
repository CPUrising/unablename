# Tasks：speaking-honest-feedback 口语反馈的诚实不确定性

## 1. 识别输入与不确定性判定

- [x] 1.1 为 `SpeechTranscript` 增加 `alternativeTexts: [String]`，给 `SpeechRecognizing.transcribe` 增加 `targetSentence` 参数，并在 `SpeechFrameworkRecognizer` 设置 `contextualStrings` 与收集 `transcriptions` 候选；同步更新测试替身，验证 `xcodegen generate` 后模拟器构建通过。
- [x] 1.2 新增 `Core/Speaking/PronunciationSimilarity.swift`（规则表 + 归一化编辑距离的轻量英文发音近似）与 `Tests/PronunciationSimilarityTests.swift`，覆盖近似音、非近似音、大小写/符号归一并通过。
- [x] 1.3 新增 `Core/Speaking/UncertaintyResolver.swift`（多候选命中或发音近似把替换降级为 `.unclear`，否则保留 `.substituted`）与 `Tests/UncertaintyResolverTests.swift`，覆盖多候选命中、近似音、差异明显、单候选退化并通过。

## 2. 状态模型、评分与改判

- [x] 2.1 为 `WordAssessment.Status` 增加 `.unclear(heard:)`、为 `WordAssessment` 增加 `source`（system/human），为 `SpeakingAssessmentResult` 增加已确认词数、未确认词数、已确认正确词数、等级与不评分标记；更新现有对齐/评分测试通过。
- [x] 2.2 改造 `SpeakingScorer` 为"状态解析 + 按状态计分"两步，仅把已确认词计入完整度/准确度，已确认词数为 0 或不足目标句一半时 `grade = nil`，并按总分换算等级（≥85 很棒 / ≥60 不错 / 否则待加强）；新增/更新 `Tests/SpeakingScorerTests.swift` 覆盖未确认不计错、不足不评分、等级边界并通过。
- [x] 2.3 新增 `Core/Speaking/WordOverride.swift`（仅 `.unclear` 可改判为读对或读错、标记来源为人工并复用评分入口重算等级）与 `Tests/WordOverrideTests.swift`，覆盖改判重算、来源标注、非未确认词不可改判并通过。

## 3. 音频质量前置与重录收敛

- [x] 3.1 新增 `Core/Recording/AudioQualityAnalyzer.swift`（`AVAudioFile` 读取 PCM，检查时长、整体 RMS 与静音占比，返回合格/过短/音量过低/大段静音及常量阈值）与 `Tests/AudioQualityAnalyzerTests.swift`，用合成 PCM 覆盖四类结果并通过。
- [x] 3.2 新增 `Core/Speaking/AttemptConvergence.swift`（最多两次尝试、取已确认正确词更多的一次且并列取较晚一次、未确认保持本次未评、判定是否不评分）与 `Tests/AttemptConvergenceTests.swift`，覆盖首次待确认、第二次收敛、取优、并列与全未确认并通过。
- [x] 3.3 在 `SpeakingAssessmentViewModel` 接入音频质量前置与尝试管理：质量不合格提示且不计次数，首次含未确认词展示重录提示与"先看当前结果"，第二次自动收敛；更新 `Tests/SpeakingAssessmentViewModelTests.swift` 覆盖各路径并通过。
- [x] 3.4 在 `SpeakingAssessmentViewModel` 增加可选人工改判方法与改判后重算并重新生成建议（取消旧建议任务），不改判流程照常完成、切换目标句/重新录音/离开页面重置尝试与提示；补充单测并通过。

## 4. 提示词与建议口径

- [x] 4.1 更新 `SpeakingFeedbackPrompt` 输入与指令：加入已确认词数、等级或未评分、未确认词列表，要求未确认词表述为"没听清/本次未评"、不得说成读错、不得要求家长确认、不评价音标级发音；更新 `Tests/SpeakingFeedbackPromptTests.swift` 并通过。
- [x] 4.2 更新 `LocalAdviceBuilder`：未确认词单列"没听清、本次未评"不混入读错建议、不评分分支只给重录/环境提示、不出现家长确认措辞；更新 `Tests/LocalAdviceBuilderTests.swift` 并通过。

## 5. 结果页呈现

- [x] 5.1 改造 `SpeakingAssessmentView` 结果区：移除百分制总分与三项百分比，展示等级徽章、"已确认 X/Y 词 · N 词未评"、逐词符号化标注（✓ / ? / × / —）与未确认词改判菜单及人工来源标记；验证 `xcodegen generate` 后模拟器构建通过。
- [x] 5.2 增加首次含未确认词的重录提示条（重录整句/重新选择文件与先看当前结果）与不评分提示区，图例与文案同时使用符号和文字而不只靠颜色；验证 `xcodegen generate` 后模拟器构建通过。

## 6. 度量与集成验证

- [x] 6.1 基于 `audio-test/` 录音转写与人工听辨标注建立文本回归夹具 `Tests/Fixtures/speaking-regression.json`（不复制音频），新增 `Tests/SpeakingRegressionTests.swift` 计算并断言假错率、漏检率、未确认率护栏，并在测试输出记录实测数值。
- [x] 6.2 运行 `xcodebuild -project EnglishCoach.xcodeproj -scheme EnglishCoach -destination 'platform=iOS Simulator,name=iPhone 16,OS=18.0' test` 全部通过。
- [x] 6.3 在模拟器导入 `audio-test` 音频验证未确认提示、重录收敛、等级呈现与改判（必要时用临时 UI 测试副本），并确认构建产物 Info.plist 权限文案与 LLM 配置键未变、仓库不含真实密钥。
- [x] 6.4 运行 `openspec validate speaking-honest-feedback --strict` 通过，并将实测的假错率、漏检率、未确认率数值补充记录到 `design.md`。

## Workflow follow-up

- 归档顺序：先归档 `speaking-assessment`，再归档 `speaking-honest-feedback`（其 MODIFIED 需求依赖前者合入主规范）。
- 归档后更新 `docs/课程任务对齐.md` 中口语跟读评分口径为"等级 + 已确认词数 + 逐词未确认状态"，并在边界说明中注明非音标级发音评测。
- 后续 change：孩子自执行练习模式（分块跟读、重点词卡、慢速循环示范、可选家长话术卡片）与 `mistake-book`（趋势、间隔复习、观察项）。
