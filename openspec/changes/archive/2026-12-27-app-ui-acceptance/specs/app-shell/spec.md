## ADDED Requirements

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
