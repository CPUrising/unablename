# Proposal：homework-explain 拍照讲题

## Why

家长面对小学英语作业常"看不懂、讲不准"，尤其遇到语法填空、阅读理解和连词成句时缺少可执行的讲解思路。`bootstrap-app` 已提供可上真机的三入口外壳，本 change 打通第一个 MVP 主链路：把作业题照片变成家长能照着讲的中文分步讲解。

## What Changes

- In Scope
  - 拍照讲题页替换占位页：支持相机拍照、相册选图、从内置示例题目选图。
  - 图片预处理（方向归一、缩放、对比度增强）后使用 Vision OCR 识别中英文题目文本；展示识别文本，允许家长修订后再发起讲解。
  - 通过 OpenAI 兼容的大模型 API 流式生成中文分步讲解（题目大意、知识点、解题步骤、答案、给家长的辅导提示）；支持停止生成、失败重试与未配置密钥提示。
  - 讲解结果可选系统语音朗读，支持停止。
  - 新增 `Config/Base.xcconfig` 与 `Config/Secrets.example.xcconfig`，密钥经构建变量注入 Info.plist；本地 `Config/Secrets.xcconfig` 不入库。
  - `Resources/Samples/Homework/` 增加 ≥ 3 张示例题目图片用于演示与兜底。
  - 将 `RootTabView` 中"拍照讲题"占位视图替换为真实功能页，并同步修订 `app-shell` 中"占位内容"相关场景。
- Out of Scope
  - 保存讲解结果到错题本、历史记录（由后续 `mistake-book` change 实现）。
  - 口语跟读评测（后续 `speaking-assessment` change）。
  - 多题自动切分、手写体识别专项优化、非英语学科。
  - 账号、云同步、服务端代理、本地离线大模型。

## Capabilities

### New Capabilities

- `homework-explain`: 作业题目图片输入、OCR 文本确认、大模型分步讲解、讲解语音朗读与失败提示行为。

### Modified Capabilities

- `app-shell`: 拍照讲题入口由说明性占位内容改为真实功能页面；"占位内容说明功能尚未开放"场景收窄到尚在开发中的入口（口语跟读、错题本）。

## Impact

- 新增/修改代码：`Features/HomeworkExplain/`、`Core/ImageProcessing/`、`Core/OCR/`、`Core/LLM/`、`Core/Speech/`、`App/RootTabView.swift`、`Resources/Info.plist`、`Tests/`。
- 工程配置：`project.yml` 增加 xcconfig 配置并移除已实现的占位视图；`Config/` 新增基础与示例配置。
- 依赖：仅系统框架 SwiftUI、UIKit、PhotosUI、Vision、Core Image、AVFoundation、Foundation `URLSession`；不引入第三方库。
- 课程技术要求：满足 **b**（大模型 API 分步讲解）、**c**（Camera 传感器，配合后续 change 的 Microphone 共 2 种）、**d**（`URLSession` + `async/await` 流式输出、`Task` 取消）、**e**（Vision OCR、Core Image 预处理、AVFoundation 语音朗读）。
