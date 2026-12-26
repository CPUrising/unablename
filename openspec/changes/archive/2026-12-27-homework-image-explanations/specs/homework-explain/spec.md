## ADDED Requirements

### Requirement: Import a checked written worksheet locally

题库 SHALL 支持本次经核对的七道笔试大题，保留题图和文字，排除听力。

#### Scenario: 首次导入与重启

- **GIVEN** 模拟器已有题目和学习记录
- **WHEN** 导入本地笔试题包并重启
- **THEN** 七题 SHALL 各出现一次，跨页题完整，原有记录不变且不增加学习次数
- **AND** 打开及讲解后再次查看 SHALL 保留题包中的题图，删除后不自动恢复

#### Scenario: 导入失败

- **GIVEN** 题包有损坏或缺少图片
- **WHEN** 导入
- **THEN** 应用 MUST NOT 部分入库或覆盖旧数据

### Requirement: Explain an image with explicit consent

拍照、相册与题包的题目 SHALL 允许用户选择结合原图讲解。

#### Scenario: 图文讲解

- **GIVEN** 已选有效图片且用户勾选结合原图讲解
- **WHEN** 用户确认题干并点击开始讲解
- **THEN** 模型 SHALL 收到当前题图与校对文字，保留题号、下划线、选项和图形关系
- **AND** 切换读图模式 SHALL 清理过期讲解

#### Scenario: 默认或失败

- **GIVEN** 尚未勾选或图片发送失败
- **WHEN** 用户请求讲解
- **THEN** 未勾选时 MUST NOT 上传图片，读图失败时 SHALL 提示重试且不得假装已看图

### Requirement: Use official DeepSeek for chat and image explanations

应用 SHALL 通过 DeepSeek 官方兼容接口处理图文讲解和文字对话，语音转写沿用独立服务与凭据。

#### Scenario: 转写与讲解隔离

- **GIVEN** 配置了官方对话密钥且未提供语音转写密钥
- **WHEN** 用户尝试远程转写
- **THEN** 应用 MUST NOT 把对话密钥发往转写服务，仍可使用原有本机识别路径
