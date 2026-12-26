## ADDED Requirements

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
