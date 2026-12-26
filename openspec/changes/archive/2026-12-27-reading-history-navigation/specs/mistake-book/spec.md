## ADDED Requirements

### Requirement: Browse reading history from the learning report

学习报告 SHALL 提供「查看全部跟读记录」入口，打开独立页面。

#### Scenario: 查看所有跟读

- **GIVEN** 当前报告至少有一次跟读，含未评分记录
- **WHEN** 点击查看全部跟读记录
- **THEN** 页面 SHALL 按本地日期分组、从新到旧显示时间、原句、等级或未评分及读对词数
- **AND** 列表范围与当前报告一致，演示数据与个人记录隔离

#### Scenario: 查看逐词详情

- **GIVEN** 用户在跟读历史页面
- **WHEN** 点击某次跟读
- **THEN** 详情 SHALL 展示该次记录保存的逐词结果，未听清单独标识，旧记录缺少原文时说明可用数据范围
- **AND** 用户 SHALL 能逐级返回历史和原报告

## MODIFIED Requirements

### Requirement: Show learning report charts

学习报告 SHALL 基于当前范围内的已保存记录用图表展示薄弱词分布与口语练习进步趋势；数据不足时 SHALL 展示说明而不是图表。

#### Scenario: 薄弱词分布图

- **GIVEN** 至少存在一条含薄弱词的口语记录
- **WHEN** 用户打开学习报告
- **THEN** 报告 SHALL 用柱状图展示薄弱词及其出现次数

#### Scenario: 进步趋势图

- **GIVEN** 存在两条及以上总词数有效的已评分口语记录
- **WHEN** 用户打开学习报告
- **THEN** 报告 SHALL 按时间展示每次读对词数除以原句总词数的占比，纵轴固定为 0% 至 100%。没听清的词保留在原句总词数中，不标为读错

#### Scenario: 数据不足时展示说明

- **GIVEN** 总词数有效的已评分口语记录少于两条
- **WHEN** 用户打开学习报告
- **THEN** 趋势区 SHALL 展示数据不足的说明
- **AND** 趋势区 MUST NOT 展示虚构曲线

#### Scenario: 报告口径排除未确认词

- **GIVEN** 口语记录中存在"没听清（本次未评）"的词
- **WHEN** 计算报告中的薄弱词与错误相关统计
- **THEN** 未确认词 MUST NOT 被计入薄弱词、错误率或扣分口径
