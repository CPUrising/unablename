## ADDED Requirements

### Requirement: Preserve usable timing for natural speech

分句 SHALL 保留可验证的语音时间信息，并对不能可靠定位的部分提示试听。

#### Scenario: 多词共用时间

- **GIVEN** 一组相邻词共用时间，其他词段时间有效
- **WHEN** 生成切点
- **THEN** 应用 SHALL 保留其他有效边界，不能把共用时间内部的位置标成精确切点

#### Scenario: 原文件识别为空

- **GIVEN** 用户允许本机识别且立体声音频在本机时限内
- **WHEN** 初次识别为空
- **THEN** 应用 SHALL 提供有限本地重试，仍失败时允许手动校对，不自动上传音频
- **AND** 用户取消后不再继续重试，不修改原文件

### Requirement: Suggest semantic boundaries without rewriting

语义分句 SHALL 只在用户确认后发送校对文字和词序号，保留原文及原声。

#### Scenario: 语义建议合法

- **GIVEN** 用户选择语义分句
- **WHEN** 收到有效的词间位置
- **THEN** 应用 SHALL 按原顺序展示可编辑的建议片段，保留原词、标点和顺序，不增加练习次数

#### Scenario: 请求失败或建议无效

- **GIVEN** 已有可编辑草稿
- **WHEN** 模型不可用、请求取消、返回改写文本或无效位置
- **THEN** 应用 SHALL 保留当前草稿与手动切点，允许继续试听和编辑

### Requirement: Refine clip boundaries within word gaps

应用 SHALL 仅在合法词间范围内自动微调，不能越过相邻词的时间边界。

#### Scenario: 间隔不足或静音收益有限

- **GIVEN** 相邻词无安全间隔或中点已经足够安静
- **WHEN** 应用处理建议切点
- **THEN** 应用 SHALL 避免无依据的偏移，无法可靠定位时标记需试听
- **AND** 用户手动调整的切点 SHALL 优先保留
