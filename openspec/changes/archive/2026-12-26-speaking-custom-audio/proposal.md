# Proposal：speaking-custom-audio 上传示范音频作为目标句来源

## Why

口语跟读目前只有 3 条内置目标句（`SpeakingSamples.all`），示范音频只能来自 App bundle；老师范读、教材配套音频、家长录音等真实素材无法进入评测闭环——既不能作为示范，也不能作为评分参考句。本 change 让用户上传自己的音频，经校验、识别、编辑确认后成为本地持久化的自定义目标句，复用既有评测与建议口径。

## What Changes

- In Scope
  - **上传示范音频入口**：口语跟读页目标句区右上角"＋ 添加音频"入口（系统文件选择器，音频类型），与"选择我的朗读文件（评测我的朗读）"在文案、位置、状态与权限上明确区分；不请求麦克风，仅本机识别时按需请求语音识别授权。
  - **统一目标句列表**：预置与用户添加的目标句在同一个纵向列表中展示（新添加的在前、预置在后），不出现"内置/我的音频"分组或来源徽章；每个条目显示目标句文本、音频文件名标签（上传音频用原始文件名，如 `傲慢0.m4a`；预置用真实文件名 `demo-01.m4a` 等）与可得时长；仅用户添加的条目可删除（含确认）。
  - **校验与质量前置**：复制到临时目录 → 可读性/时长校验 → 质量检查（过短、音量过低、大段静音）→ 不合格给中文提示并允许重选，不进入识别、不保存。
  - **目标句识别（本机优先，大模型兜底）**：≤60 秒音频默认用设备端英文语音识别（不带偏置的目标句上下文提示）；本机不可用、失败、识别为空或超过 60 秒时，用户可主动改用大模型音频转写（配置的音频转写端点：当前网关 `/nonstandard/asr/whisper`，OpenAI 兼容服务回退 `/audio/transcriptions`；可选配置 `LLM_AUDIO_MODEL` / `LLM_AUDIO_ENDPOINT`）做更大规模识别（上限 300 秒/120 词）；未配置或请求失败给中文提示并回退到另一路径。
  - **识别文本可编辑确认**：识别结果必须以可编辑文本框展示（顶部标明音频文件名），用户可修正（识别失败时可手动输入目标句）后确认；确认前不成为目标句、不参与评测；取消/切换不保存。
  - **自定义目标句持久化与管理**：确认后（音频 + 原始文件名 + 确认文本 + 分析记录）保存到 App 沙盒（JSON manifest + 音频目录），重启后仍可用；删除联动清理音频与记录，删除当前选中项时回退到统一列表第一项并重置状态；旧记录缺少原始文件名时以"未命名音频"回退，音频缺失或 manifest 损坏不崩溃。
  - **分析记录与评测历史**：保存原始识别记录（原始 ASR 文本/候选、引擎、失败或回退原因）、音频质量指标（时长、整体音量、静音占比与结论）与用户编辑记录；每次用该句完成评测后追加评测历史（等级或未评分、已确认词数、逐词状态、是否人工改判与时间），不改错题本写入规则。
  - **评测与示范复用**：自定义句作为当前目标句参与既有评测（参考文本 = 确认文本；识别上下文、对齐、等级、未确认收敛、人工改判、建议口径全部不变）；示范播放使用上传音频，无法播放时回退 TTS；切换/删除自定义句沿用"切换目标句"的取消任务、停止播放、清理临时音频与重置尝试行为。
- Out of Scope
  - 自动切句、自动分段对齐、多句长段自动拆分（超限为提示而非切分）。
  - 修改既有口语评测评分/等级/收敛/建议口径；改动错题本结构、入口或自动写入。
  - 大模型对识别文本纠错/改写或替代用户确认；音频云端长期存储、跨设备同步、账号体系。
  - 已保存自定义句的文本二次编辑（需删除后重新上传）。
  - 新增麦克风/相机/语音识别之外权限键、第三方 SDK、部署目标变化。
  - 实现 `speaking-practice` 练习页（分块/词卡/慢速循环）；只保证目标句来源抽象与语义兼容。

## Capabilities

### New Capabilities

- `speaking-custom-audio`: 上传示范音频、校验与质量前置、本机与大模型识别及手动兜底、可编辑确认、自定义目标句持久化与删除、统一目标句列表与文件名标签、作为评测目标句与示范音频、分析与评测历史保存。

### Modified Capabilities

（无。既有 `speaking-assessment` 的目标句/示范需求与评测口径保持不变，自定义目标句复用它们。）

## Impact

- 代码：新增 `Core/CustomAudio/`（自定义样本模型、JSON manifest 存储、导入校验与限额）、`Core/LLM/AudioTranscriptionClient.swift`（大模型音频转写）、`Features/SpeakingAssessment/`（导入确认 ViewModel 与 Sheet、目标句选择器分区）；修改 `Core/Speech/SpeechRecognizing.swift`（无上下文提示的识别入口）、`Features/SpeakingAssessment/SpeakingSample.swift`（自定义音频来源）、`SpeakingAssessmentViewModel/View`；新增/更新 `Tests/`。
- 配置：`Resources/Info.plist` 新增 `LLMAudioModel`、`LLMAudioEndpoint`；`Config/Base.xcconfig`、`Config/Secrets.example.xcconfig` 新增 `LLM_AUDIO_MODEL`、`LLM_AUDIO_ENDPOINT`（模型默认 `Whisper`、端点默认网关 `/nonstandard/asr/whisper`；留空则禁用或回退 `{LLM_BASE_URL}/audio/transcriptions`）；真实值放本地 `Config/Secrets.xcconfig`，不入库；不新增权限键；`project.yml` 无需变更。
- 依赖：仅系统框架 Speech、AVFoundation、Foundation、SwiftUI、Observation、UniformTypeIdentifiers；不引入第三方库。
- 课程技术要求：强化 **b**（大模型音频转写 API）、**e**（Speech/AVFoundation、音频质量分析、格式与播放）、**d**（URLSession multipart + async/await + Task 取消与状态机）；沿用 **c**（上传文件不请求麦克风，不新增传感器）。
- 流程依赖：本 change 先于未实现的 `speaking-practice` 实现与归档；`speaking-practice` 的假设 A7（目标句沿用内置样本、不修改样本数据）需在其实现前修订为"内置或自定义目标句；自定义句示范音频即上传音频"。
