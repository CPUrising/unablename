# app-shell Specification

## Purpose

定义应用启动后的三功能入口导航，以及应用在系统授权弹窗中展示的相机、麦克风、语音识别权限用途说明，作为后续三个 MVP 功能接入的稳定外壳。

## Requirements

### Requirement: Privacy usage descriptions present

应用的 Info.plist SHALL 提前声明相机、麦克风、语音识别三项权限用途文案，内容为中文且能说明用途。

#### Scenario: 三项权限用途文案齐全

- **WHEN** 检查构建产物中的 Info.plist
- **THEN** `NSCameraUsageDescription`、`NSMicrophoneUsageDescription`、`NSSpeechRecognitionUsageDescription` 三个键 SHALL 全部存在
- **AND** 每个键的值 MUST 为非空中文文案

#### Scenario: 系统授权弹窗展示应用提供的用途说明

- **GIVEN** 应用安装在 iOS 真机上
- **WHEN** 应用首次请求相机或麦克风或语音识别权限
- **THEN** 系统授权弹窗 SHALL 展示 Info.plist 中对应的中文用途文案

### Requirement: App launches into three implemented features

应用冷启动后 SHALL 展示"拍照讲题""口语跟读""错题本"三个功能入口，且默认选中"拍照讲题"。

#### Scenario: 首次启动展示三个功能入口

- **GIVEN** 应用处于冷启动状态
- **WHEN** 应用完成启动并显示主界面
- **THEN** 界面 SHALL 展示"拍照讲题""口语跟读""错题本"三个入口
- **AND** "拍照讲题"入口 SHALL 处于选中状态
- **AND** 主内容区 SHALL 显示"拍照讲题"的功能页面

#### Scenario: 切换功能入口

- **GIVEN** 主界面已展示三个功能入口
- **WHEN** 用户点击"口语跟读"入口
- **THEN** 主内容区 SHALL 切换为"口语跟读"的功能页面
- **AND** 选中状态 SHALL 转移到"口语跟读"入口

#### Scenario: 错题本入口展示真实功能

- **GIVEN** 主界面已展示三个功能入口
- **WHEN** 用户点击"错题本"入口
- **THEN** 主内容区 SHALL 展示错题本功能页面（今日待复习、记录列表与学习报告）
- **AND** 选中状态 SHALL 转移到"错题本"入口
- **AND** 主内容区 MUST NOT 再展示"功能开发中"的占位内容

### Requirement: Keep navigation recognizable across appearances

应用 SHALL 在浅色与深色外观下保持相同的三入口导航，选中项使用蓝紫强调色与可辨识的选中状态。

#### Scenario: 切换外观时保留当前位置

- **GIVEN** 用户正在口语跟读页
- **WHEN** 系统从浅色切到深色
- **THEN** 口语跟读 SHALL 仍为选中项，三个入口的名称和图标保持清晰
- **AND** 切换外观 MUST NOT 重置当前页面或新增入口

### Requirement: Present accessible shared controls and feedback

共享组件 SHALL 清晰区分主要动作、次要动作和不可用状态，信息表达不单独依赖颜色或插画。

#### Scenario: 大字下阅读长内容

- **GIVEN** 用户使用窄屏和辅助功能大字号
- **WHEN** 卡片同时包含长英文句子、中文提示及主次按钮
- **THEN** 文本 SHALL 可换行且不遮挡操作，按钮触控区域至少为 44 × 44 点
- **AND** 主次操作 SHALL 可通过布局或填充样式区分

#### Scenario: 加载失败后重试

- **GIVEN** 主要操作正在加载
- **WHEN** 用户重复点击该操作
- **THEN** 组件 MUST NOT 重复触发相同操作
- **AND** 加载失败后 SHALL 显示可读的原因与可用的重试操作

#### Scenario: 空状态插画不可用

- **GIVEN** 空状态的装饰图标无法加载
- **WHEN** 用户浏览该状态
- **THEN** 页面 SHALL 保留文字说明与可执行操作并展示备用图标
- **AND** 辅助朗读 MUST NOT 重复播报装饰图案

### Requirement: Keep primary journeys usable across tabs and text sizes

应用 SHALL 在三入口间切换及改变外观、字号后保持主要操作可达，离开播放页面时停止该页音频。

#### Scenario: 小屏与辅助字号

- **GIVEN** 在窄屏上启用辅助功能大字号
- **WHEN** 浏览长题、长句、跟读结果或学习报告
- **THEN** 用户 SHALL 能读到详情正文并操作主要按钮，必要时可滚动
- **AND** 图表 SHALL 提供可读的文字或对应记录入口

#### Scenario: 回听时切换入口

- **GIVEN** 正在回听尚未提交的朗读
- **WHEN** 用户切换到其他底部入口
- **THEN** 原音频 SHALL 停止，应用 MUST NOT 自动评测或增加练习次数

#### Scenario: 逐级返回学习报告

- **GIVEN** 用户从学习报告打开跟读历史与详情
- **WHEN** 用户逐级返回
- **THEN** 应用 SHALL 依次返回历史和学习报告，保留报告分段

#### Scenario: 辅助朗读关键状态

- **GIVEN** 用户启用辅助朗读
- **WHEN** 依次聚焦播放、停止、评测、删除及反馈内容
- **THEN** 用户 SHALL 能了解动作、必要的操作对象与评测状态，且无需根据颜色猜测含义
