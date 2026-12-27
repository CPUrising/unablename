## ADDED Requirements

### Requirement: Choose sentence or phrase boundaries

应用 SHALL 允许用户在发送当前片段前选择整句或短语，默认使用整句，选择模式本身不发送请求或改变草稿。

#### Scenario: 同一长句按不同目标练习

- **GIVEN** 当前片段是一句带时间从句的完整长句
- **WHEN** 用户确认按整句拆且没有其他独立句子
- **THEN** 应用 SHALL 保留长句，不因长度强制拆分
- **AND** 改选短语并确认后，应用 SHALL 允许在从句与主句之间采用有效建议

#### Scenario: 保留手动修改

- **GIVEN** 用户已调整当前片段的外部切点
- **WHEN** 用户选择模式后取消或请求失败
- **THEN** 应用 SHALL 保留文字、勾选和切点
- **AND** 成功细分后撤销 SHALL 恢复本次操作前的片段
