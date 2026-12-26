# AGENTS.md — 智能体协作指南

本文件是所有 AI 编码智能体（Trae / Claude Code / Codex 等）在本仓库工作的入口说明。
本项目采用**规格驱动开发（SDD）+ OpenSpec**工作流：先写规范与变更提案，经确认后再写代码。

## 1. 项目概览

- **课程**：期末项目（单人独立完成，iOS 原生应用，需在真机演示）
- **选题方向**：教育方向
- **产品**：小学英语作业自主学习助手（代号 `EnglishCoach`，暂定）
- **目标用户**：小学 3–6 年级学生为主，家长在同一设备上辅助查看学习情况
- **核心痛点**：
  1. 孩子遇到难题或跟读困难时不知道下一步
  2. 家长难以判断何时需要帮助，逐题陪读容易产生压力
- **MVP（3 个核心功能）**：
  1. `homework-explain` 拍照讲题：拍照 → Vision OCR 识别题目 → 大模型分步讲解（可选语音朗读）
  2. `speaking-assessment` 口语跟读评测：录音 → Speech 识别 → 文本对齐 + 流利度评分 → 纠正建议
  3. `mistake-book` 错题本与学习报告：SwiftData 存错题，Swift Charts 展示薄弱点

方向 C 的目标与现有实现差异见 [功能审查](docs/方向C功能审查.md)，后续顺序见 [开发计划](docs/开发计划.md)。

原始任务书见 [项目任务要求.md](项目任务要求.md)；交付物验收清单、方向取舍记录、技术要求 a–g 全表见 [docs/课程任务对齐.md](docs/课程任务对齐.md)。

## 2. 技术与工程约束

- **平台**：iOS 17.0+（iOS 26 的 `SpeechAnalyzer` 仅作为可选增强，不做硬依赖）
- **语言 / UI**：Swift、SwiftUI、Observation（`@Observable`）、MVVM
- **持久化**：SwiftData（本地）；轻量配置用 `UserDefaults`
- **工程文件**：由 XcodeGen 从 `project.yml` 生成，**不要手改 `.xcodeproj`**
- **测试**：Swift Testing / XCTest，优先覆盖评分算法与状态逻辑
- **必须真机可演示**：麦克风、相机、语音识别在模拟器上不可靠

### 技术要求映射（至少满足 3 项，当前目标 4 项）

| 编号 | 要求 | 本项目落点 |
|---|---|---|
| b | AI 功能 | 大模型 API：讲题、纠错建议（网络调用） |
| c | 2 种以上传感器 | Camera（拍题）+ Microphone（口语录音） |
| d | 多线程与网络编程 | `URLSession` + `async/await`、流式输出、`Task` 取消 |
| e | 图像/音频能力 | AVFoundation（采集/播放）、Vision OCR、Speech、Core Image 预处理 |

### 明确不做（Non-Goals）

- 不做 AR（a）、visionOS（g）、2026 WWDC 新特性凑数（f）
- 不做账号体系、云同步、多端
- 不做完整的英语教学体系，只做"作业这一件事"的闭环

## 3. 目录结构（规划，以首个 change 为准）

```
project.yml              # XcodeGen 工程描述
App/                     # 应用入口、依赖注入、根导航
Features/                # 按能力划分：HomeworkExplain / SpeakingAssessment / MistakeBook
Core/                    # 跨功能基础：LLMClient、Audio/Recognition 封装、评分算法
Resources/               # Assets、示例题目/样本音频
Tests/                   # 单元测试
openspec/                # OpenSpec 规范与变更（见下）
.trae/                   # OpenSpec 为 Trae 生成的 skills 与 commands，勿手工修改
docs/                    # 课程交付文档（如需）
```

## 4. SDD / OpenSpec 工作流（必须遵守）

所有非平凡改动都必须走变更流程，**先规范后代码**：

| 阶段 | 入口 | 产出 |
|---|---|---|
| 提案 | `/opsx-propose <change-id>` 或 `openspec new change` | `openspec/changes/<change-id>/` 下的 `proposal.md`、`specs/` 增量规范、`design.md`、`tasks.md` |
| 校验 | `openspec validate <change-id> --strict` | 必须通过，才能进入实现 |
| 实现 | 用户确认后 `/opsx-apply <change-id>` | 代码 + 逐条勾选 `tasks.md` + 测试通过 |
| 归档 | `/opsx-archive <change-id>` | 增量规范合并进 `openspec/specs/`，清空变更沙箱 |

规则：

- **提案阶段不写业务代码**；用户未确认提案前不进入实现
- 增量规范语法：`### Requirement: <名称>` 为全局键，变更类型用 `## ADDED Requirements` / `## MODIFIED Requirements` / `## REMOVED Requirements` / `## RENAMED Requirements`；每个需求至少一个 `#### Scenario: <场景>`，用 GIVEN / WHEN / THEN / AND 的 BDD 句式
- 结构标题、SHALL/MUST 关键词保持英文；正文用中文（见 `openspec/config.yaml`）
- 主规范库 `openspec/specs/` 是当前系统的单一真实源，**只能由归档流程更新**，不手改
- 改动超出当前 change 范围时：停下来问，或另起一个 change，不要顺手改

## 5. 常用命令

```bash
# 生成 Xcode 工程（改动 project.yml 后执行）
xcodegen generate

# 构建 / 测试（实际 Scheme 以 project.yml 为准）
xcodebuild -project EnglishCoach.xcodeproj -scheme EnglishCoach \
  -destination 'generic/platform=iOS' build
xcodebuild -project EnglishCoach.xcodeproj -scheme EnglishCoach \
  -destination 'platform=iOS Simulator,name=iPhone 16' test

# OpenSpec
openspec status --change <change-id>
openspec validate <change-id> --strict
openspec list
openspec archive <change-id>
```

## 6. 编码与安全约定

- 大模型 API Key **不入库**：放本地 `Config/Secrets.xcconfig`（加入 `.gitignore`），代码通过 Info.plist / 环境读取；仓库只保留 `Secrets.example.xcconfig`
- 需要权限的接口必须写清用途文案：`NSMicrophoneUsageDescription`、`NSSpeechRecognitionUsageDescription`、`NSCameraUsageDescription`
- 网络层不依赖第三方库，优先系统 `URLSession`；并发一律 `async/await`，UI 状态更新标注 `@MainActor`
- 评分算法（对齐、完整度/准确度/流利度）必须纯函数化、可单测，不混入 UI 与音频采集
- 不做防御性冗余代码；但对外部输入（ASR 结果、网络响应、音频文件）必须校验
- 改动后至少保证：`xcodegen generate` 可生成、工程可编译、相关测试通过
- 回复与文档使用中文

## 7. 智能体行为准则

1. 先读 `openspec/config.yaml`、`openspec/specs/` 与相关 `openspec/changes/<id>/` 再动代码
2. 每完成一个 task 立即在 `tasks.md` 中勾选，不批量补勾
3. 遇到测试失败：读取错误输出 → 定位根因 → 修复 → 重跑，不要绕过测试或删断言
4. 不擅自升级部署目标、不擅自引入依赖/第三方 SDK
5. 不确定的范围、数据来源或验收口径：记录到 `design.md` 的假设中，或直接向用户确认
6. 演示需要少量样本数据（示例题目、示范录音、错题样例），随实现一并准备在 `Resources/`
