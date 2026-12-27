## Frameworks

SwiftUI 原句逐词交互，AVFoundation 英文语音，无新增权限。

## Assumptions

仅有差异的旧记录保留原文并提供已保存词的入口，不推断缺失词状态。多读词不对应原文，单独保留提示。

## Concurrency

主线程管理选择、改判和试听，关闭反馈或离开时停止播放，不重新识别。
