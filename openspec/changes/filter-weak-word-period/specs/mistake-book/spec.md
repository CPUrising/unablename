## ADDED Requirements

### Requirement: Filter weak words by recent days

学习报告 SHALL 提供最近 3 天、7 天、一个月的薄弱词筛选，默认最近 7 天。

#### Scenario: 切换时间范围

- **GIVEN** 不同日期存在跟读记录
- **WHEN** 用户切换薄弱词统计范围
- **THEN** 应用 SHALL 按包含今天的本地自然日筛选最近 3、7 或 30 天的记录，显示日期范围并同步更新薄弱词排名、次数、待观察词、陪练建议和每日读对占比曲线
- **AND** 累计学习次数和全部跟读记录 SHALL 保持不变

#### Scenario: 选定时段没有记录

- **GIVEN** 全部历史中存在跟读记录
- **WHEN** 所选时段内没有跟读
- **THEN** 应用 SHALL 提示该时段暂无跟读记录，保留切换入口，不显示其他时段的词、建议或趋势点
