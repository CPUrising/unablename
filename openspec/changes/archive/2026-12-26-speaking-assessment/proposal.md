# Proposal：speaking-assessment 口语跟读评测

## Why

家长自身英语发音不自信，难以判断孩子跟读是否准确、漏词或语速不当，容易在陪读时产生情绪内耗。`homework-explain` 已跑通"AI 讲解"主链路；本 change 打通第二个 MVP 功能：让孩子听示范、跟读一句英语，应用给出可量化的发音评分、逐词标注与可执行的纠正建议。

## What Changes

- In Scope
  - "口语跟读"页替换占位页：内置 ≥ 3 条目标句与示范音频，可播放/停止示范朗读。
  - 麦克风录音（请求并处理麦克风与语音识别权限，最长 60 秒），停止后对录音做英文语音识别。
  - 支持从系统文件选择器选择已有音频文件作为朗读输入（模拟器/无麦克风场景兜底，不请求麦克风权限），复用同一识别与评分流程。
  - 纯函数评分：词级 Levenshtein 对齐 + 文本归一，计算完整度、准确度、流利度与总分（0–100），并产出逐词标注（正确/读错/漏读）与多读词。
  - 大模型生成中文纠正建议（流式，复用 OpenAI 兼容接口）；调用失败或未配置时回退本地规则建议并明确提示。
  - 失败兜底：权限拒绝、录音失败、识别失败、无可用语音识别器时给出中文提示与重试入口。
  - `Resources/Samples/Speaking/` 增加 ≥ 3 条示范音频；`RootTabView` 中"口语跟读"占位替换为真实页面，并同步修订 `app-shell` 中"占位内容"相关场景。
  - 为评分算法、文本对齐、本地建议、提示词与状态机补充单元测试。
- Out of Scope
  - 错题本保存、历史报告（后续 `mistake-book` change）。
  - 逐音素/音标级发音打分、自定义模型训练、流式实时字幕。
  - 录音文件长期保存、账号与云同步。
  - 非英语语种。

## Capabilities

### New Capabilities

- `speaking-assessment`: 目标句与示范播放、麦克风录音与权限、语音识别、完整度/准确度/流利度评分、逐词标注与纠正建议（含 AI 失败回退）行为。

### Modified Capabilities

- `app-shell`: "口语跟读"入口由说明性占位内容改为真实功能页面；首次启动与切换入口场景同步更新，"占位内容说明功能尚未开放"收窄到仅剩的"错题本"入口。

## Impact

- 新增/修改代码：`Features/SpeakingAssessment/`、`Core/Speaking/`（对齐与评分、本地建议、提示词）、`Core/Recording/`、`Core/Speech/`（录音、系统语音识别、示范播放）、`Core/LLM/`（通用流式对话接口复用）、`App/RootTabView.swift`、`Tests/`。
- 工程配置：`project.yml` 源目录已包含 `Core` / `Features` / `Resources`，无需新增依赖；`Resources/Info.plist` 沿用已有 `NSMicrophoneUsageDescription` 与 `NSSpeechRecognitionUsageDescription`。
- 依赖：仅系统框架 AVFoundation、Speech、SwiftUI、Foundation `URLSession`；不引入第三方库。
- 课程技术要求：满足 **b**（大模型生成纠错建议）、**c**（Microphone 与已实现的 Camera 共同满足 2 种以上传感器）、**d**（`URLSession` + `async/await` 流式建议与 `Task` 取消）、**e**（AVFoundation 录音/播放、Speech 语音识别）。
