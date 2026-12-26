# Design：speaking-honest-feedback 口语反馈的诚实不确定性

## Context

见 `proposal.md`（Why）。当前基线是已提交但未归档的 `speaking-assessment`（commit `95c450d`）：`Core/Speech/SpeechFrameworkRecognizer` 只取 `bestTranscription`，`Core/Speaking/SpeakingScorer` 用词级 Levenshtein 对齐后把所有替换记为读错、按 `0–100` 总分与百分比展示，`LocalAdviceBuilder` 与 `SpeakingFeedbackPrompt` 把替换词一律描述为读不准，`Features/SpeakingAssessment/SpeakingAssessmentView` 直接展示总分与三项百分比进度条。真实样本中 `audio-test/12月26日 4.m4a` 的 "I usually go to school by bike." 被识别为 "Are you kuru school by bike"，系统把识别误差判成孩子漏读/读错（准确度 43%），并据此给出负面建议。

既有约束（`openspec/config.yaml`、`AGENTS.md`）：iOS 17.0+、Swift/SwiftUI/@Observable MVVM、XcodeGen、无第三方依赖；评分不依赖 `SFTranscriptionSegment.confidence`（不可靠），采用文本对齐 + 音频流利度；大模型建议失败必须有本地回退。

## Goals / Non-Goals

**Goals:**

- 把"不确定"作为一等状态贯穿识别结果、评分、等级、文案与建议（AI 与本地一致）
- 系统在无家长/教师介入时独立完成"尝试 → 提示重录（可选） → 自动收敛 → 结果/建议"闭环
- 规则确定性、纯函数化、可单测；界面不展示百分制虚假精度
- 用文本回归夹具度量假错率、漏检率、未确认率，能对比改动前后

**Non-Goals:**

- 音素/重音/语调级发音评测、第三方评测服务、并排音频对比评分
- 孩子自执行练习模式（分块、词卡、慢速循环示范、家长话术卡片）→ 后续 change
- 错题本持久化、趋势与间隔复习 → `mistake-book` change
- 改变录音/导入/回放与权限模型，改变部署目标或引入依赖

## Decisions

1. **逐词状态与结果模型**

   - `WordAssessment.Status` 增加 `.unclear(heard: String)`（本次未评）；`WordAssessment` 增加 `source: WordDecisionSource`（`.system` / `.human`，默认 `.system`）。
   - `SpeakingAssessmentResult` 增加派生字段：`confirmedWordCount`（`correct` + `substituted` + `missing`）、`unclearWordCount`、`confirmedCorrectCount`、`grade: SpeakingGrade?`、`isInsufficient: Bool`、`isConverged: Bool`（是否已自动收敛）。`SpeakingGrade` 为 `.great("很棒")` / `.good("不错")` / `.needsWork("待加强")`。
   - 内部保留连续分数（用于等级换算与后续趋势），规范上界面不展示百分制（见 spec `Recognize recording and score`）。
   - 备选：只删掉百分比不改数据结构——不可行，未确认词必须能被对齐、评分、建议、界面四处识别，否则旧逻辑会把它们继续算成读错。

2. **不确定性判定（纯函数）**

   - `SpeechTranscript` 增加 `alternativeTexts: [String]`；`SpeechFrameworkRecognizer` 从 `SFSpeechRecognitionResult.transcriptions` 取除最佳候选外的转写（可能为空）。
   - 新增 `Core/Speaking/UncertaintyResolver.swift`：输入 `reference`、`recognized`、`alternatives`，先得到基线对齐操作；对每个 `.substitution(ref, heard)` 依次判定：
     1. **多候选命中**：把 `reference` 与每个候选做同样对齐，若任一候选在该参考词位置为匹配 → 降级 `.unclear(heard:)`；
     2. **发音近似**：`PronunciationSimilarity.isSimilar(ref, heard)` 为真 → 降级 `.unclear`；
     3. 否则保留 `.substituted(heard:)`。
   - 删除（漏读）与插入（多读）本期不降级：不引入依赖 `confidence` 的判定（遵循 `config.yaml` 约束），判定完全由文本候选与规则表决定，结果确定可复现。备选"用 `confidence` 阈值"被否：该字段不可靠且违反既有约束。
   - `Core/Speaking/PronunciationSimilarity.swift`：轻量英文发音近似——小写归一后按规则表折叠常见等价拼写（如 `ph→f`、`ck/k/q/c→k`、`c` 在 `e/i/y` 前→`s`、词尾不发音 `e` 去除、重复字母折叠、元音簇归并为占位符），比较骨架的归一化编辑距离不超过阈值（≤1 且首字母类别相同，或骨架完全相同）。阈值与规则表集中在常量，便于用回归夹具校准。

3. **评分与等级（纯函数）**

   - 在 `SpeakingScorer` 内拆出两步：`resolveStatuses(...)`（对齐 + 不确定性判定 → 逐词状态与多读词）与 `score(statuses:...)`（按状态计算）——人工改判后可直接复用第二步重算。
   - 计分只取已确认词（`correct` / `substituted` / `missing`），`.unclear` 既不计对也不计错：
     - `confirmed = max(1, confirmedWordCount)`（`confirmedWordCount == 0` 时走不评分分支，不进入公式）
     - `completeness = (confirmedWordCount - deletions) / confirmedWordCount`
     - `accuracy = max(0, 1 - (substitutions + deletions + insertions) / confirmedWordCount)`
     - `fluency` 口径不变（语速 80–140 wpm 满分 + 平均停顿 ≤2 秒），基于已识别词数与时长
     - `totalScore = round((0.4·完整 + 0.4·准确 + 0.2·流利)·100)`（内部值）
   - 不评分阈值：`confirmedWordCount == 0` 或 `confirmedWordCount / referenceWordCount < 0.5` → `isInsufficient = true`、`grade = nil`。
   - 等级阈值：内部 `totalScore ≥ 85` → 很棒；`≥ 60` → 不错；否则待加强；全部集中在 `SpeakingScorer` 常量。
   - 被否备选：仍展示百分比并加"估算"脚注——保留了"把估算测量化"的观感，不能解决信任问题。

4. **重录收敛与人工改判**

   - 新增 `Core/Speaking/AttemptConvergence.swift`（纯函数）：
     - 尝试计数：仅"成功得到评分"的尝试计数（录音/文件导入均适用）；质量不合格、识别失败不计次数；
     - 收敛规则：最多 2 次尝试；第二次完成后自动收敛；在尝试中选 `confirmedCorrectCount` 最大者（并列取较晚一次）作为最终结果；收敛后仍未确认的词保持 `.unclear`（本次未评）；
     - 首次结果含未确认词且未收敛 → `needsRetryPrompt = true`，可"重录整句/重新选择文件"（第 2 次），也可先查看当前结果（不阻塞，未确认词即本次未评）。
   - `SpeakingAssessmentViewModel` 维护 `attempts: [SpeakingAssessmentResult]`、`finalResult`、`isConverged`；`retryRecording()` 与 `importAudioFile` 在未收敛时作为第二次尝试，收敛后的"重新录音"与切换目标句/离开页面一样重置尝试列表。
   - 人工改判：`WordOverride` 纯函数（`override(result:wordID:decision:)`），只允许 `.unclear` 改判为 `.correct` 或 `.substituted(heard:)`，写入 `source = .human`，再用 `SpeakingScorer.score(statuses:...)` 重算等级与建议；改判后重新生成建议（取消旧 `adviceTask`，按现有 AI/本地流程）。不改判也能继续，不存在挂起状态。

5. **目标句先验与录音质量前置**

   - `SpeechRecognizing.transcribe(audioURL:targetSentence:)` 增加目标句参数；`SpeechFrameworkRecognizer` 在非空时设置 `request.contextualStrings = [targetSentence]`，其余配置（离线优先、`shouldReportPartialResults = false`）不变。
   - 新增 `Core/Recording/AudioQualityAnalyzer.swift`：用 `AVAudioFile` 读取 PCM（16k/原格式均可，按帧取样），计算总时长、整体 RMS（dBFS）与静音帧占比；常量默认：`minDuration = 0.5s`、`quietRMS = -45 dBFS`、`silenceThreshold = -50 dBFS`、`maxSilenceRatio = 0.7`。输出 `.acceptable / .tooShort / .tooQuiet / .mostlySilent`。阈值与算法集中在常量并在真机/`audio-test/` 上校准（见 Assumptions）。
   - ViewModel 在识别前执行质量检查：不合格 → 展示中文提示（靠近手机/安静环境重读，或重新选择更清晰文件），保留当前临时音频供回放，不调用识别、不计尝试次数。

6. **文案与建议口径（四处协同）**

   - `SpeakingFeedbackPrompt.makeMessages` 输入增加：已确认词数/目标词数、等级（或"本次未评分"）、未确认词列表；系统提示词明确：未确认词是"系统没听清、本次未评"，不得说成读错，不得要求家长/老师确认，不评价音标级发音，只依据提供的数据。
   - `LocalAdviceBuilder.build`：未确认词单列为"这些词这次没听清（本次未评，不计分）：…，可以在安静环境再读一遍"；不计入"读得不够准确"；不评分分支只给重录/环境提示；有未确认词且其他都正确时先肯定再说明未评。
   - `SpeakingAssessmentView`：移除总分大数字与三项百分比进度条，改为等级徽章 + "已确认 X/Y 词 · N 词未评"（无未评词时省略后半）+ 逐词符号标注（✓ 正确 / ? 没听清 / × 读错并显示听到词 / — 漏读）+ 多读词；未确认词带问号图标与"没听清"文案，不只用颜色；未确认词提供可选"改判"菜单（确实读对/确实读错），改判后显示"人工改判"来源；首次含未确认词时显示重录提示条（重录整句/重新选择文件 + 先看当前结果）；不评分时显示原因与重录/重选入口。
   - 结构化话术（孩子任务/可选家长话术）与练习模式留给后续 change，本期只统一口径与必要字段。

7. **度量与回归夹具**

   - 新增 `Tests/Fixtures/speaking-regression.json`（文本级夹具，不含音频文件）：每条含 `target`、`recognized`、`alternatives`、`expectedStatuses`、`trueSpoken`（人工听辨：该词实际读对/读错/漏读）。样本来源：`audio-test/` 几条录音的识别结果与人工听辨标注（若 `audio-test/` 不入库，夹具只保留文本转写与标注）。
   - `Tests/SpeakingRegressionTests` 跑夹具计算三项指标并断言护栏：
     - 假错率 = 实际读对但判为读错的词 / 实际读对词（目标 0）；
     - 漏检率 = 实际读错但判为正确或未确认的词 / 实际读错词（目标 0，防规则过宽）；
     - 未确认率 = 未确认词 / 目标词总数（上限常量，如 ≤0.25，防"全判未评"刷指标）。
   - 测试输出改进前后数值建议；实施时在 `design.md` 或任务备注记录实测值。

8. **涉及的系统框架与权限（Info.plist 项）**

   - 框架：Speech（`SFSpeechURLRecognitionRequest.contextualStrings`、`SFSpeechRecognitionResult.transcriptions`）、AVFoundation（`AVAudioFile`/PCM 读取做质量分析，沿用录音/播放/会话）、Foundation、SwiftUI、Observation；无新增第三方依赖。
   - Info.plist：沿用既有 `NSMicrophoneUsageDescription`、`NSSpeechRecognitionUsageDescription`，不新增权限键；`project.yml` 无需变更（`Core`、`Features` 源目录已包含）。

## 并发模型与失败兜底

- UI 与状态：`@MainActor @Observable SpeakingAssessmentViewModel`；尝试列表、收敛状态、提示条、改判均在主线程写入。
- 异步：质量分析在后台任务执行（不阻塞主线程），随后进入现有识别任务（`SpeechFrameworkRecognizer` 的 continuation 桥接 + 取消）；评分/不确定性判定/收敛是同步纯函数；建议流沿用 `Task` + `AsyncThrowingStream`；改判或重录时取消旧识别/建议任务（`cancelAll` 同时重置尝试状态）。
- 失败兜底：
  - 音频质量不合格 → 提示重录/重选，不评分、不计尝试；
  - 识别失败或为空 → 现有中文提示与重试，不计尝试；
  - 已确认词不足 → 不评分、展示原因与重录入口；
  - AI 建议不可用 → 本地建议（口径同未确认词，不出现家长确认措辞）；
  - 多候选不可用（单候选）→ 仅靠发音近似规则 + 重录收敛，不依赖 `confidence`；
  - 用户不重录、不改判 → 首次未确认自动呈现"本次未评"，第二次自动收敛，流程都能走完。

## Assumptions

- **A1**：部分设备/离线识别下 `transcriptions` 只有 1 个候选或候选质量有限；规则在单候选时仍完整可用（退化到发音近似 + 重录收敛）。
- **A2**：发音近似是规则表 + 编辑距离的启发式，不等同音素级评测；其阈值与规则表可依回归夹具校准。
- **A3**：阈值（时长 0.5 秒、RMS -45 dBFS、静音阈值 -50 dBFS、静音占比 0.7、已确认比例 0.5、等级 60/85、未确认率上限 0.25）均为默认启发式，集中在常量，可在不改规范口径的前提下微调。
- **A4**：界面不展示百分制；内部连续分数保留用于等级换算与后续 `mistake-book` 趋势，不作为对家长展示的测量值。
- **A5**：人工改判是可选纠错通道（来源标注 `.human`），不是评分或流程依赖；无人工介入时系统独立完成练习闭环。
- **A6**：回归夹具的 `trueSpoken` 标注来自自有录音 `audio-test/` 的人工听辨；夹具只存文本，不复制音频、不含儿童个人信息。
- **A7**：`speaking-assessment` 增量规范尚未归档；本 change 的 MODIFIED 需求以归档后的 `openspec/specs/speaking-assessment/spec.md` 为基线，归档顺序必须在前者在先。

## Risks / Trade-offs

- [发音近似规则过宽导致漏检读错] → 回归夹具设漏检率目标 0，规则表与阈值用夹具校准并可单测。
- [未确认词过多使评测失去信息量] → 设未确认率上限护栏与"已确认比例 < 0.5 不评分"阈值，并提示重录/换清晰音频。
- [识别质量检查误拒小声但有效的朗读] → 阈值保守并用真机与 `audio-test/` 样本校准；提示语给出可操作建议。
- [去掉百分制后"量化评分"观感减弱] → 用"已确认 X/Y 词"、等级与逐词清单作为可验证证据；内部连续分数保留用于趋势，答辩说明口径（评认读准确度/完整度/节奏，非音标级发音）。
- [重录提示打断体验或形成循环] → 最多提示一次、允许先看当前结果、第二次自动收敛；切换目标句/离开页面重置。
- [改判后分数与建议不一致] → 改判走唯一重算入口并重新生成建议，取消旧建议任务。
- [多候选不可用或回归夹具样本量小] → 规则不依赖候选数与该字段；夹具后续随真实样本扩充，指标用于趋势而非绝对精度承诺。

## 实测记录（2026-12-26）

- 执行 `Tests/SpeakingRegressionTests`（夹具 `Tests/Fixtures/speaking-regression.json`，7 条用例 / 40 个目标词，含 `audio-test/` 3 条真实录音的转写文本与 4 条规则用例）实测：
  - 假错率：0.1316（5/38，读对却判为读错/漏读）
  - 漏检率：0.0000（0/2，读错却判为正确/未确认）
  - 未确认率：0.1500（6/40，未评词占目标词总数）
- 护栏：漏检率 = 0；假错率 ≤ 0.2；未确认率 ≤ 0.25，测试输出以 `REGRESSION` 行记录实测值。
- 残差说明：5 个假错全部来自词级对齐无法恢复的短语级误识别（`audio-4` 的 `I usually` → `Are you`、`audio-5` 的 `The` → `A`），发音近似规则与候选命中均未覆盖；按规则保留为读错/漏读，未放宽规则，避免漏检率上升。同夹具旧口径（所有替换判读错）假错率约 0.26。
- 用户手工在 iPhone 16 模拟器（iOS 18.0）导入 `audio-test/12月26日 4.m4a` 验证：未确认提示、先看当前结果、人工改判、二次自动收敛、等级化呈现均符合预期。

## Migration Plan

- 无持久化数据与外部接口迁移；临时音频生命周期保持现有约定。
- 主要影响文件：`Core/Speech/SpeechRecognizing.swift`、`Core/Speech/SpeechFrameworkRecognizer.swift`、`Core/Speaking/`（新增 `PronunciationSimilarity`、`UncertaintyResolver`、`AttemptConvergence`、`WordOverride`，改造 `SpeakingScorer`、`LocalAdviceBuilder`、`SpeakingFeedbackPrompt`）、`Core/Recording/AudioQualityAnalyzer.swift`（新增）、`Features/SpeakingAssessment/SpeakingAssessmentViewModel.swift`、`Features/SpeakingAssessment/SpeakingAssessmentView.swift`、`Tests/`（新增/更新用例与 `Fixtures/speaking-regression.json`）。
- 归档顺序：先归档 `speaking-assessment`，再归档 `speaking-honest-feedback`（其 MODIFIED 需求依赖前者合入 `openspec/specs/speaking-assessment/spec.md`）。
- 回滚：还原 `SpeakingScorer` 计分与结果页呈现、移除新增纯函数与夹具、恢复提示词/本地建议旧口径即可，无数据迁移成本。
