# Proposal：bootstrap-app 工程骨架与三功能入口

## Why

仓库目前只有任务要求与 OpenSpec 规范，还没有任何可编译、可运行的 iOS 工程。
三个 MVP 功能（拍照讲题、口语跟读、错题本）需要一个共同基线：XcodeGen 工程描述、应用入口、权限用途文案与主导航壳，才能在后续 change 中各自增量接入，并尽早验证真机构建与演示链路。

## What Changes

- In Scope
  - 新增 `project.yml`，用 XcodeGen 生成 `EnglishCoach.xcodeproj`（App target + 单元测试 target）。
  - 新增应用入口与根导航 `TabView`，提供三个功能入口：拍照讲题、口语跟读、错题本；默认选中"拍照讲题"。
  - 三个功能各提供一个占位视图（标题 + 一句话说明），保证工程可编译、可装真机。
  - 在 Info.plist 中提前写明相机、麦克风、语音识别的中文用途文案，供后续功能直接触发系统授权。
  - 新增 `.gitignore`（忽略生成的 `.xcodeproj`、`DerivedData`、本地密钥配置文件等）。
- Out of Scope
  - 三个功能的任何真实业务逻辑（拍照、OCR、录音、识别、打分、AI 调用、持久化、图表）。
  - 大模型 API 接入与密钥配置。
  - App 图标、启动页、视觉设计定稿。

## Capabilities

### New Capabilities

- `app-shell`: 应用启动后的三功能入口导航，以及相机/麦克风/语音识别权限用途声明的对外行为。

### Modified Capabilities

（无）

## Impact

- 新增文件：`project.yml`、`App/`、`Features/`（三个占位视图）、`Resources/`（Info.plist 配置）、`Tests/`、`.gitignore`。
- 不修改任何既有代码；不引入第三方依赖。
- 课程技术要求：本 change 不直接实现 b/c/d/e，但为 **c（Camera + Microphone 两种传感器）** 与 **e（AVFoundation 音频/图像）** 准备好权限文案与工程基线。
