# Design：homework-explain 拍照讲题

## Context

见 `proposal.md`。`bootstrap-app` 已归档：`App/` 下有 `AppTab` / `AppRouter` / `RootTabView`，`Features/` 下有三个占位视图，`Resources/Info.plist` 已声明相机/麦克风/语音识别三项用途文案；`openspec/specs/app-shell/spec.md` 定义了入口导航与权限文案行为。

本机为 macOS 27.0 + Xcode 26.3，`xcodegen 2.49.1` 已通过 Homebrew 安装。本次实现第一个 MVP 功能，并为后续 `speaking-assessment` / `mistake-book` 留下可复用的 `Core/` 结构。

## Goals / Non-Goals

**Goals:**

- 完成"选图 → 本机 OCR → 人工确认文本 → 大模型流式讲解 → 可选朗读"的端到端闭环
- 大模型配置全部外置（xcconfig / Info.plist），仓库不出现真实密钥
- 状态流转、Prompt 构造、SSE 解析、图片尺寸计算均为可单测的纯逻辑或可注入依赖
- 相机不可用、识别失败、网络异常、无密钥、中途取消均有明确兜底，不伪造讲解

**Non-Goals:**

- 不做错题保存、历史记录、口语评测（后续 change）
- 不做多题切分、手写体专项识别、公式/图形公式题
- 不引入第三方 SDK（网络、OCR、LLM 均用系统能力与 `URLSession`）
- 不实现离线/本地大模型；未配置密钥时不生成假讲解
- 不改部署目标（仍 iOS 17.0）与工程生成方式（仍 XcodeGen）

## Decisions

1. **功能分层与目录**

   ```
   Features/HomeworkExplain/
     HomeworkExplainView.swift          # 页面：输入区、文本确认区、讲解区、朗读控制
     HomeworkExplainViewModel.swift     # @MainActor @Observable 状态机
     HomeworkImagePicker.swift          # 相机（UIImagePickerController 包装）+ 示例入口
     HomeworkSample.swift               # 内置示例题目清单（图片名 + 标题）
   Core/ImageProcessing/ImagePreprocessor.swift
   Core/OCR/TextRecognizing.swift       # 协议 + VisionTextRecognizer
   Core/LLM/LLMConfiguration.swift
   Core/LLM/HomeworkPrompt.swift
   Core/LLM/SSEDecoder.swift
   Core/LLM/LLMClient.swift             # 协议 LLMStreaming + OpenAICompatibleLLMClient
   Core/Speech/ExplanationSpeaker.swift # AVSpeechSynthesizer 包装
   ```

   ViewModel 只依赖 `TextRecognizing`、`LLMStreaming` 协议与配置值，测试注入替身；Vision、URLSession、AVSpeechSynthesizer 的实现在 `Core/` 独立验证。`Core/` 暂不预建后续功能专用目录（Speech 识别、SwiftData 等），避免空目录。

2. **图片来源：系统相机 + PhotosPicker + 内置示例**

   - 相机：SwiftUI 无原生相机组件，用 `UIViewControllerRepresentable` 包装 `UIImagePickerController(sourceType: .camera)`。
   - 相册：`PhotosUI.PhotosPicker`，无需申请相册权限，也不需要新增 `NSPhotoLibraryUsageDescription`。
   - 示例：`Resources/Samples/Homework/` 下 ≥ 3 张印刷体英文题图片（清晰、OCR 友好），由 `HomeworkSample` 静态清单映射。
   - 备选：仅用 `PhotosPicker`（无法演示 Camera 传感器，放弃）；`AVCaptureSession` 自建相机（实现与权限状态成本更高，本 change 用系统相机即可）。

3. **图片预处理：UIKit 归一 + Core Image 增强**

   - 用 `UIGraphicsImageRenderer` 重绘图片以归一方向（避免 EXIF 方向导致 OCR 出错），最长边超过 2048px 时等比缩放，再交给 `CIContext` 做轻度对比度增强（`CIColorControls`）。
   - 尺寸计算写成纯函数 `ImagePreprocessor.scaledSize(for:maxDimension:)`，单测覆盖放大不处理、横竖图边界。
   - 备选：直接把原图交 Vision（大图慢且方向易错，放弃）。

4. **OCR：Vision `VNRecognizeTextRequest`**

   - `recognitionLevel = .accurate`、`recognitionLanguages = ["zh-Hans", "en-US"]`、`usesLanguageCorrection = true`、`recognitionType = .accurate`。
   - 用 `VNImageRequestHandler(cgImage:orientation: .up)` 在后台执行（`Task.detached`），按观察框从上到下、从左到右排序后拼接为多行文本；文本整理为纯函数（去空行、合并多余空白、首尾修剪）。
   - 返回 `String`；空字符串视为未识别到题目。结果只进入可编辑文本区，不直接发送给大模型，允许家长修正 OCR 错字。

5. **大模型接入：OpenAI 兼容 Chat Completions + 流式**

   - 协议与端点：`POST {baseURL}/chat/completions`，`Authorization: Bearer {key}`，请求体 `stream: true`、`model`、`temperature: 0.3`、`messages`（system + user）。
   - 请求用 `URLSession`（`URLSessionConfiguration` 超时 60s）与 `URLSession.bytes(for:)` 逐行读取；`SSEDecoder` 为纯结构，消费 SSE 行：跳过空行/注释，`data:` 后 JSON 提取 `choices[0].delta.content`，`[DONE]` 结束；JSON 损坏时抛出可展示错误。
   - 请求/错误映射：非 2xx 读取响应体摘要并抛出 `LLMError.httpStatus`；无网络/超时/解码失败映射为中文提示；`CancellationError` 不当成错误。
   - 备选：非流式一次性返回（不满足 `Task` 取消与逐步展示的演示效果，放弃）；引入官方 SDK（违反不引入第三方依赖约定，放弃）。

6. **Prompt 与输出结构（纯函数构造）**

   - System 提示：以耐心的小学英语老师身份，面向英语基础不自信的家长，用中文分步输出：题目大意与中文翻译、涉及知识点、解题步骤、答案、给家长的辅导提示与易错点；不编造题目内容、不输出与题目无关内容。
   - User 提示：原样附上用户确认/修订后的题目文本。
   - `HomeworkPrompt.makeMessages(questionText:)` 为纯函数，单测断言题目文本被包含、五个讲解要点被要求、空文本不会构造请求。

7. **配置注入：xcconfig + Info.plist，密钥不入库**

   - `Config/Base.xcconfig`（入库）定义默认 `LLM_BASE_URL`、`LLM_MODEL`，末尾 `#include? "Secrets.xcconfig"`（xcconfig 中 `//` 会当注释，URL 写成 `https:/$()/...` 的转义形式）。
   - `Config/Secrets.example.xcconfig`（入库）给出完整模板；本地 `Config/Secrets.xcconfig` 已被 `.gitignore` 忽略。
   - `project.yml` 为 App target 配置 `configFiles` 指向 `Config/Base.xcconfig`；`Resources/Info.plist` 新增 `LLMBaseURL` / `LLMModel` / `LLMAPIKey`，值分别为 `$(LLM_BASE_URL)` / `$(LLM_MODEL)` / `$(LLM_API_KEY)`。
   - `LLMConfiguration` 读取 Info.plist 并校验 base URL、model、key 均非空且非占位值；缺失时抛出 `missingConfiguration`，页面提示"请参考 Config/Secrets.example.xcconfig 配置密钥"。
   - 说明：密钥进入本地构建产物 Info.plist 仅用于课程真机演示；生产环境应改为服务端代理，这是接受的课程取舍。

8. **状态机与并发模型**

   - `HomeworkExplainViewModel` 标注 `@MainActor @Observable final class`；`Phase` 枚举：`idle`（无图）→ `recognizing`（预处理 + OCR）→ `editing`（展示可编辑题目文本）→ `explaining`（流式生成中）→ `finished`（完成或用户停止，可能含部分内容）。`errorMessage` 独立展示，不抹掉已有文本或已生成内容。
   - 选图触发的 OCR 使用 `Task` 从 ViewModel 发起，内部在后台执行 Vision，完成后回到 MainActor 更新状态；拍照/选图/重新选图时取消上一次未完成的 OCR 任务。
   - 讲解由一个 `explainTask: Task<Void, Never>?` 驱动：创建前取消旧任务；循环遍历 `LLMStreaming` 的异步流并逐段追加 `explanation`。点击"停止"、重新选图、离开页面（`.onDisappear`）时取消该任务；取消后保留已生成部分并进入 `finished`，不追加后续内容。
   - 失败兜底：`missingConfiguration` 提示配置；网络/HTTP/超时给错误 + 重试，重试清空旧讲解后从头请求；流中断保留已生成文本并允许重试；OCR 为空或失败提示重拍/手输且禁止发起讲解。
   - 朗读：`ExplanationSpeaker`（`@MainActor @Observable`）包装 `AVSpeechSynthesizer`，以 `zh-CN` 朗读；提供 `speak(_:)`、`stop()`、`isSpeaking`；开始新讲解、重新选图、离开页面时停止。

9. **修订 `app-shell` 规格与根视图**

   - `RootTabView` 中"拍照讲题"tab 由 `HomeworkExplainPlaceholderView` 改为 `HomeworkExplainView`，删除占位视图文件；口语跟读、错题本仍为占位。
   - 同步 `app-shell` 的增量规范：首次启动主内容区展示拍照讲题功能页面；"占位内容说明功能尚未开放"限制为尚在开发中的入口（口语跟读、错题本）。

### 涉及的系统框架与权限（Info.plist 项）

- 框架：SwiftUI、UIKit（`UIImagePickerController`、`UIImage` 绘制）、PhotosUI（`PhotosPicker`）、Vision（文字识别）、Core Image（预处理）、AVFoundation（`AVSpeechSynthesizer`）、Foundation（`URLSession`）。
- Info.plist：
  - 沿用已有 `NSCameraUsageDescription`（拍照时系统授权弹窗展示），本 change 不新增隐私权限键。
  - 新增配置键：`LLMBaseURL`、`LLMModel`、`LLMAPIKey`（来自 xcconfig 构建变量，默认值不含真实密钥）。
  - 不新增 `NSPhotoLibraryUsageDescription`：`PhotosPicker` 走系统选择器，无需该权限。

### 并发模型与失败兜底

- UI/状态：`@MainActor @Observable`；所有状态写入在 MainActor 上进行。
- 异步：`Task` 驱动 OCR 与流式讲解，Vision 计算在后台执行；网络使用 `URLSession.bytes(for:)` + `async/await`；取消通过 `Task.cancel()` 传递到 URLSession 与循环。
- 失败兜底：
  - 无相机/无权限 → 提示并保留相册与示例入口
  - OCR 空/失败 → 提示重选或手动输入，不发起讲解
  - 未配置凭据 → 明确配置指引，不生成伪造内容
  - 网络/HTTP/超时/流损坏 → 中文错误 + 重试，保留题目文本
  - 用户停止/离开页面 → 取消任务、保留已生成内容、停止朗读
  - 朗读不可用 → 仅影响语音，文本讲解仍可用

### Assumptions

- **A1**：大模型服务假设兼容 OpenAI Chat Completions（`/chat/completions` + SSE `data:` 流）；默认 `LLM_BASE_URL=https://api.openai.com/v1`、`LLM_MODEL=gpt-4o-mini`，可被本地 `Secrets.xcconfig` 覆盖（DeepSeek、通义、豆包等兼容端点亦可）。
- **A2**：演示前由用户在本地 `Config/Secrets.xcconfig` 填入真实 API Key；仓库与构建产物默认配置不含密钥。
- **A3**：`Resources/Samples/Homework/` 的 ≥ 3 张示例题目图片为自制的印刷体英文题（非受版权保护素材），实现时用本地脚本渲染生成。
- **A4**：本 change 不含离线讲解替身；无网络或无密钥时只给出可理解的错误与重试，不伪造 AI 输出。
- **A5**：产品文案与命名待定，页面标题沿用"拍照讲题"。
- **A6**：示例题目与拍照结果不落盘；如需保存等 `mistake-book` change 设计数据结构。

## Risks / Trade-offs

- [真实拍照存在反光、倾斜、字小问题，OCR 可能出错] → 预处理归一方向/增强对比度；OCR 结果可编辑确认后再讲题；提供清晰示例题目保证演示可控。
- [不同厂商兼容接口的流式细节差异] → `SSEDecoder` 只依赖标准 `data:` 行与常见 `choices[0].delta.content`，容忍空行/注释；解析失败给出明确错误；文档注明仅支持 OpenAI 兼容流式。
- [密钥被注入本地 Info.plist] → 仅本地 `Secrets.xcconfig` 注入，`.gitignore` 已忽略；仓库只含示例文件；文档注明生产应改代理。
- [Swift 5 语言模式下跨线程传递 UIImage/CGImage 的警告风险] → 协议方法与状态更新收敛在 `@MainActor`，Vision 输入只在后台任务内使用并返回 `String`；如需可标注 `@unchecked Sendable` 的包装，避免扩散全局严格并发设置。
- [流式过程中页面销毁或重复点击导致状态错乱] → 单一 `explainTask` 句柄，重入先取消；`.onDisappear` 统一取消任务与朗读；取消不视为错误。
- [朗读在模拟器/静音设备上无声] → 朗读为可选增强，失败只影响语音，不影响文本讲解；UI 显示朗读状态可停止。

## Migration Plan

无持久化数据与接口迁移。回滚时删除新增目录/配置与测试，恢复 `RootTabView` 占位视图，并回退 `app-shell` 规格修改即可。
