# Design

## Decisions

沿用 SwiftUI NavigationStack，报告底部放带数量与箭头的入口。按本地日历倒序分组，支持未评分、同秒多条和演示数据隔离。使用 SwiftData 和自定义句既有快照，新增可选原句字段，旧自定义句读取素材原文，旧内置句仅有逐词数据时注明来源。演示摘要只显示已保存的差异。

## Concurrency and fallback

@MainActor 读取本地数据，复用报告去重结果，无新增 Task、联网和 Info.plist 权限。缺失字段时不推断听到的内容。

## Assumptions

沿用 UI-05A 历史保留范围，先归档 UI-05A。仅一次跟读也可查看详情。

趋势点仅取总词数为正、读对词数在有效范围内的已评分记录。按原句总词数计算读对占比，保持原评测等级与错词统计不变。
