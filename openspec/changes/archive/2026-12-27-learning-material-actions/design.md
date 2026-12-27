## Frameworks

使用 SwiftUI、Observation 和 SwiftData。按 MaterialKey 在 FolderTree 的本地索引中保存可选标题与收藏，解码旧索引时缺失字段按空处理。使用稳定 ID，不改题干、原句、音频文件名或物理文件路径。题目合并时保留目标标题，缺失时继承来源标题，收藏取并集。删除后清理对应索引。

## Interaction

进入选择模式后点击行只切换勾选，收起最近区。全选覆盖当前目录及后代中命中搜索、日期、题型和收藏条件的唯一资料，包含折叠日期下的命中题，按钮写明总数。改变范围清空勾选，退出恢复原浏览状态。移动确认页显示目标完整路径和数量。

## Concurrency and failure

@MainActor 管理选择状态，批量移动在 LearningFolderStore.update 内一次提交。提交前核对来源与目标，失败保留原归属和选择。沿用导入 Task 和取消流程，不在主线程读取音频内容做比对。删除沿用各自存储，部分失败时明确成功数、失败数并只保留失败项，索引清理失败后重新核对。无新增 Info.plist 权限，沿用 NSCameraUsageDescription、NSMicrophoneUsageDescription 和 NSSpeechRecognitionUsageDescription。

## Assumptions

- 标题去除首尾空白，提供单独的恢复默认操作。收藏独立于错题本，收藏筛选与其他条件取交集。
- 文字题复用现有匹配规则，提交前提示将沿用已有题目。图文题仅文字相同不能判重。导入示范音频时原文件名相同且时长相差不超过一秒，或确认原句相同，提示可能重复，可查看已有项或继续保留两份。临时朗读文件不参与。
- 内置跟读素材沿用现有保护，混选时仍可移动，删除按钮提示需先取消勾选受保护项。删除文件夹继续保留资料。
