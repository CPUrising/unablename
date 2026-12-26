# Design

## Decisions

以现有三入口为基准，使用 SwiftUI、Swift Charts、AVFoundation 与现有播放服务。保留系统字号和外观设置，长内容允许垂直滚动，主要操作不能因压缩而消失。控件复用 CoachTheme 与现有组件。报告有固定高度图表，优先核对大字号下图例和文字替代内容。文件名允许中间截短，完整原句与必要操作必须可达。

## Frameworks and permissions

沿用 Info.plist 的 NSCameraUsageDescription、NSMicrophoneUsageDescription 和 NSSpeechRecognitionUsageDescription，无新增权限。以相册和朗读文件完成模拟器流程。

## Concurrency and fallback

@MainActor 管理导航与播放状态，离页时停止本页播放并取消不再使用的 Task。保持已有入口各自的返回规则。使用替身验证取消和过期回调，图标回退与配色对比由单测覆盖。网络或识别不可用时检查提示和重试，无法观察的后续步骤单列未测。

## Assumptions

用户只需反馈通过、异常或未测，无需截图。自动测试不能代替布局与试听结论。复用已有数据和模拟器，不删库、不改用户系统设置。真实录音、拍照和设备中断单列未测。超范围问题登记后另开变更。
