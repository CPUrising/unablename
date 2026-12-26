# Design

## Decisions

在 HomeworkExplainViewModel 集中处理题干编辑，使用已有 trimmedQuestionText 规则。生成时绑定题干快照。首尾空白以外的编辑使结果立即失效，停止朗读并重置结果相关状态。展示、朗读、保存入口及实际动作共享一致性检查，保存使用绑定的题干。区分用户编辑和新图识别写入，不清除新图识别状态或无关错误。

## Concurrency and failure handling

使用 @MainActor 隔离状态，每轮讲解使用独立请求标识。停止、换图、离开或重试时先使旧标识失效再取消 Task。追加片段、完成及异常路径均校验标识，同题重试也隔离。停止时仍保留当前题已有内容。重讲失败保留新题和重试入口，不恢复旧结果。

## Frameworks and permissions

沿用 SwiftUI、Observation、Foundation、URLSession 和现有 AVFoundation 朗读封装。无需新增依赖、权限或 Info.plist 项。

## Assumptions

为降低误存风险，编辑后改回原题也不自动恢复旧讲解。题干内部空格、大小写及标点变化均视为改题。保留现有部分讲解保存策略。测试使用模拟流和本地保存替身，不发送真实题目。
