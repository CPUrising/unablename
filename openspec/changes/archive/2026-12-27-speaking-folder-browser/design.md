## Frameworks

SwiftUI 在目标选择页展示最近练习、目录路径、搜索和排序。沿用 SwiftData 共用目录、MaterialKey.reading 和现有音频存储，按稳定素材 ID 关联。保留 AVFoundation 播放以及 Info.plist 的 NSMicrophoneUsageDescription 和 NSSpeechRecognitionUsageDescription，无新增权限。

## State and concurrency

@MainActor 持有目录、关键词和排序。列表按素材 ID 汇总可可靠关联的评测时间，一次生成可搜索的轻量条目，不加载音频内容。复用现有导入 Task，取消时丢弃待选目录，保存素材成功后再写目录索引。归类失败时保留已保存的素材，重试只写归属。目录服务不可用时仍可从全部素材开始练习。

## Assumptions

- 父目录含后代，数量按唯一素材计算。最近区只在全部且无关键词时显示，最多三条。
- 练习时间取最近完成评测的时间。旧记录缺可靠关联时不按原句猜测，后续评测按稳定 ID 记录时间，不额外写入报告。
- 默认按练习时间倒序，未练习项置后。添加时间倒序，缺少时间的旧素材置后。名称使用本地自然排序，同值以稳定 ID 确定顺序。
- 素材没有独立标题时沿用当前显示名称，缺失原文件名不影响搜索。初始和导入素材采用同一列表。
