# Tasks：homework-explain 拍照讲题

## 1. 配置、示例资源与工程

- [ ] 1.1 新增 `Config/Base.xcconfig` 与 `Config/Secrets.example.xcconfig`（含 `LLM_BASE_URL`、`LLM_MODEL`、`LLM_API_KEY` 与 `#include? "Secrets.xcconfig"`），验证 `.gitignore` 已忽略 `Config/Secrets.xcconfig` 且示例文件不含真实密钥。
- [ ] 1.2 在 `Resources/Info.plist` 增加 `LLMBaseURL`、`LLMModel`、`LLMAPIKey` 并引用构建变量，在 `project.yml` 为 App target 设置 `configFiles` 指向 `Config/Base.xcconfig`，验证 `xcodegen generate`、`plutil -lint Resources/Info.plist` 与模拟器构建通过。
- [ ] 1.3 生成 ≥ 3 张清晰印刷体英文示例题图片到 `Resources/Samples/Homework/` 并新增静态清单 `HomeworkSample.swift`，新增 `Tests/HomeworkSampleTests.swift` 验证清单至少 3 条且图片可从 App bundle 加载并通过。

## 2. 图片预处理与 OCR

- [ ] 2.1 新增 `Core/ImageProcessing/ImagePreprocessor.swift`（方向归一、最长边 2048 缩放、Core Image 对比度增强与纯函数 `scaledSize`），新增 `Tests/ImagePreprocessorTests.swift` 覆盖缩放边界并通过。
- [ ] 2.2 新增 `Core/OCR/TextRecognizing.swift`（协议与 `OCRTextNormalizer`）和 `VisionTextRecognizer.swift`（Vision 中英文识别并按位置排序拼接），新增 `Tests/OCRTextNormalizerTests.swift` 覆盖去空行、空白合并与行序并通过。
- [ ] 2.3 运行模拟器构建 `xcodebuild -project EnglishCoach.xcodeproj -scheme EnglishCoach -destination 'platform=iOS Simulator,name=iPhone 16,OS=18.0' build`，验证新增图像与 OCR 代码可编译通过。

## 3. 大模型配置、提示词与流式客户端

- [ ] 3.1 新增 `Core/LLM/LLMConfiguration.swift` 读取并校验 Info.plist 三项配置（空值或占位值视为缺失），新增 `Tests/LLMConfigurationTests.swift` 覆盖有效配置、缺失 key 与占位值并通过。
- [ ] 3.2 新增 `Core/LLM/HomeworkPrompt.swift` 构造 system/user 提示词（包含题目文本与五个讲解要点），新增 `Tests/HomeworkPromptTests.swift` 验证题目被包含、空文本被拒绝并通过。
- [ ] 3.3 新增 `Core/LLM/SSEDecoder.swift` 增量解析 `data:` 行、提取 `choices[0].delta.content`、识别 `[DONE]` 并抛出坏 JSON 错误，新增 `Tests/SSEDecoderTests.swift` 覆盖分片内容、空行/注释、`[DONE]` 与坏 JSON 并通过。
- [ ] 3.4 新增 `Core/LLM/LLMClient.swift`（`LLMStreaming` 协议与基于 `URLSession.bytes(for:)` 的 `OpenAICompatibleLLMClient`，映射 HTTP/网络/取消错误），新增 `Tests/LLMClientTests.swift` 用 `URLProtocol` 替身验证请求构造、成功流与 HTTP 错误并通过。

## 4. 朗读封装、状态机与页面接入

- [ ] 4.1 新增 `Core/Speech/ExplanationSpeaker.swift` 基于 `AVSpeechSynthesizer` 提供 `speak`/`stop`/`isSpeaking`，验证工程可编译通过。
- [ ] 4.2 新增 `Features/HomeworkExplain/HomeworkExplainViewModel.swift`（`@MainActor @Observable`，注入 OCR/LLM/配置并管理选图、识别、编辑、流式讲解、停止、重试与朗读状态），新增 `Tests/HomeworkExplainViewModelTests.swift` 覆盖识别进编辑态、空文本拦截、流式追加、停止保留部分内容与失败重试并通过。
- [ ] 4.3 新增 `Features/HomeworkExplain/HomeworkImagePicker.swift` 包装 `UIImagePickerController` 相机拍摄并处理权限拒绝/无相机提示，同时接入 `PhotosPicker` 相册与示例题目入口，验证工程可编译通过。
- [ ] 4.4 新增 `Features/HomeworkExplain/HomeworkExplainView.swift` 展示选图、可编辑识别文本、开始/停止/重试、流式讲解、朗读与错误提示，并替换 `RootTabView` 中占位视图、删除 `HomeworkExplainPlaceholderView.swift`，验证 `xcodegen generate` 后模拟器构建通过。

## 5. 集成验证

- [ ] 5.1 在 iPhone 16 模拟器安装启动应用，验证默认选中"拍照讲题"且显示真实功能页面、选择示例题目后展示可编辑识别文本、题目文本为空时无法开始讲解。
- [ ] 5.2 在未配置密钥的模拟器验证点击开始讲解时提示配置缺失且不展示讲解内容，并确认朗读/停止控件在有讲解内容时可用（可用临时 UI 测试或手动确认）。
- [ ] 5.3 运行 `xcodebuild -project EnglishCoach.xcodeproj -scheme EnglishCoach -destination 'platform=iOS Simulator,name=iPhone 16,OS=18.0' test` 全部通过，并检查构建产物 Info.plist 含三项 LLM 配置键且工作区不含真实密钥。

## Workflow follow-up

- 用户在本地 `Config/Secrets.xcconfig` 填入真实 API Key 并在真机确认拍照/选图 → 流式讲解 → 停止/重试 → 朗读完整链路后，执行 `/opsx-archive homework-explain` 把增量规范合并进 `openspec/specs/`。
- 归档后更新 `docs/课程任务对齐.md` 的状态列与演示证据位置。
