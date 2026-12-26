# Proposal：speaking-honest-feedback 口语反馈的诚实不确定性

## Why

当前口语评测把语音识别的不确定性当作孩子的错误：系统把 "I usually" 识别成 "Are you" 时，孩子被记为漏读/读错，准确度掉到 43%，AI 与家长据此得到"孩子读错了"的错误结论；百分制精确分数又把这种估算包装成测量。同时，人工确认与辅导话术隐含"家长在场且有能力判断"的前提，家长缺席时流程会卡住。本 change 让系统在不确定时诚实标注"没听清（本次未评）"，并在无成人介入下自主完成一轮反馈。

## What Changes

- In Scope
  - 新增"没听清（本次未评）"逐词状态：多候选命中目标词或替换词发音相近时不再判读错，降级为未确认；与读错/漏读在符号、文案与颜色上明确区分。
  - 有限次重录 + 自动收敛：首次出现未确认词时提示重录整句（也可先看当前结果继续）；第二次尝试后自动收敛，按确认正确词更多的一次产出最终结果；未确认词保持"本次未评"，不计错、不扣分、不进入薄弱词记录，流程不依赖家长或教师。
  - 评分只基于已确认词：已确认词数为 0 或不足目标句半数时不评分并提示重录；结果以等级（很棒/不错/待加强）+ "已确认 X/Y 词" + 逐词清单呈现，移除百分制总分与分项百分比展示（内部数值仅用于等级换算与后续趋势）。
  - 识别前以当前目标句作为上下文提示（`contextualStrings`）以抑制偏离目标句的误识别；评分前增加录音质量检查（过短、音量过低、大段静音直接提示重录/重选，不评分、不消耗重录次数）。
  - 建议口径统一：AI 与本地建议把未确认词表述为"没听清/本次未评"，不表述为读错，也不出现"请家长确认"的挂起措辞；提供可选的人工改判入口（仅针对未确认词，标注来源并重算结果），作为纠错通道而非评分依赖。
  - 建立基于真实录音转写与人工标注的文本回归夹具，度量并断言假错率（读对判读错）、漏检率、未确认率。
- Out of Scope
  - 音素/重音/语调级发音评测与任何第三方发音评测服务。
  - 孩子自执行练习模式：分块跟读、重点词卡、慢速循环示范、家长话术卡片（拆到下一个 change）。
  - 错题本持久化、进步趋势、间隔复习与观察项（随 `mistake-book` change）。
  - "示范 vs 我的音频"并排对比、波形或相似度打分。
  - 改动录音/导入/回放入口与权限模型；不改部署目标，不引入第三方依赖。

## Capabilities

### New Capabilities

（无）

### Modified Capabilities

- `speaking-assessment`: 逐词状态新增"没听清（本次未评）"；多候选与发音近似降级规则；有限重录与自动收敛；仅按已确认词评分及不评分阈值；等级化结果呈现；目标句先验与录音质量前置；建议口径与可选人工改判。

## Impact

- 代码：`Core/Speech/`（`SpeechTranscript` 增加候选文本与目标句参数、`SpeechFrameworkRecognizer` 设置 `contextualStrings`）、`Core/Speaking/`（新增发音近似、不确定性判定、重录收敛与人工改判纯函数，改造 `SpeakingScorer`、`LocalAdviceBuilder`、`SpeakingFeedbackPrompt`）、`Core/Recording/`（新增录音质量分析）、`Features/SpeakingAssessment/`（ViewModel 尝试管理与收敛状态、View 等级化呈现与改判入口）、`Tests/`（新增/更新用例与文本回归夹具）。
- 依赖：仅系统框架 Speech、AVFoundation、Foundation、SwiftUI/Observation；不引入第三方库；`project.yml` 与 `Resources/Info.plist` 无需新增权限键。
- 课程技术要求：强化 **e**（音频质量分析、Speech 多候选与上下文提示）与 **d**（异步状态机、流式建议与任务取消），沿用 **b**（AI 建议）与 **c**（麦克风/相机）。
- 规范与流程：`speaking-assessment` 增量规范尚未归档，本 change 的 MODIFIED 需求以归档后的 `openspec/specs/speaking-assessment/spec.md` 为基线，归档顺序须为先 `speaking-assessment`、后 `speaking-honest-feedback`。
