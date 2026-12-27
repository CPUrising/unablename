## ADDED Requirements

### Requirement: Inspect a word in speaking-assessment

用户 SHALL 点击标注单词查看反馈，不在下方重复列出逐词问题。

#### Scenario: 查看反馈

- **GIVEN** 原句有逐词记录
- **WHEN** 点击某一次出现的单词
- **THEN** 应用 SHALL 显示对应的状态、可用识别结果与发音试听，允许关闭
- **AND** 当前未确认词 SHALL 可按位置改判并更新摘要
