## Why
用户需要在应用中自行配置模型。首次启动时自动加入题目和跟读素材会混淆个人学习记录与演示内容。

## What Changes
- 在拍照讲题和口语跟读首页提供同一个设置页，支持自行配置对话模型和可选的独立音频转写服务。
- 新安装从空库开始，默认路径不加载演示内容。保留已有学习数据，不执行清库。
- 不修改 PPT、评测公式和本机语音识别。

## Capabilities
### New Capabilities
- model-settings

### Modified Capabilities
- homework-explain
- speaking-assessment
- speaking-custom-audio
- mistake-book

## Impact
影响设置存储、请求创建、题库初始化、目标句选择、报告空态与测试。
