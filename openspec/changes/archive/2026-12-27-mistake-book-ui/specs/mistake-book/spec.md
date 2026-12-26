## ADDED Requirements

### Requirement: Separate review and reporting in one tab

错题本 SHALL 提供「错题记录」与「学习报告」两个分段，默认打开错题记录，切换时保留当前数据。

#### Scenario: 孩子查看到期内容

- **GIVEN** 有到期的复习词
- **WHEN** 用户打开错题记录
- **THEN** 页面 SHALL 在最近记录上方显示到期词数、复习词和对应原句，并提供已复习及已掌握操作
- **AND** 操作后 SHALL 更新到期数量与列表，不改变已有调度间隔

#### Scenario: 没有到期内容

- **GIVEN** 有保存记录但无到期词
- **WHEN** 用户查看错题记录
- **THEN** 页面 SHALL 说明今日没有到期复习，仍可打开记录详情和确认删除

#### Scenario: 删除后切换报告

- **GIVEN** 某条记录是唯一含某薄弱词的记录
- **WHEN** 用户确认删除并切换到报告
- **THEN** 该词 MUST NOT 再出现在薄弱词、复习计划或陪练建议中

### Requirement: Explain the scope of saved learning records

学习报告 SHALL 说明只统计用户已保存的记录。使用初始素材完成并手动保存的结果 SHALL 正常计入。预填演示记录 MUST NOT 混入个人统计、建议与复习计划。

#### Scenario: 只有讲题收藏

- **GIVEN** 用户只保存过讲解
- **WHEN** 家长打开报告
- **THEN** 页面 SHALL 展示收藏数量和暂无已保存跟读记录的说明，不得判定孩子做错或没有学习

#### Scenario: 陪练建议

- **GIVEN** 已保存口语记录中含漏读或替换词
- **WHEN** 家长查看学习报告
- **THEN** 页面 SHALL 依据实际薄弱词提供一条具体听读建议
- **AND** 同一句多次出现一个词 MUST NOT 被解释为多次独立练习

#### Scenario: 仅有未确认词

- **GIVEN** 已保存口语记录中仅有未确认词而没有薄弱词
- **WHEN** 家长查看报告
- **THEN** 页面 SHALL 将其单列为待观察并提示可在安静环境重试，不得生成针对读错的结论

## MODIFIED Requirements

### Requirement: Show learning report charts

学习报告 SHALL 基于当前范围内的已保存记录用图表展示薄弱词分布与口语练习进步趋势；数据不足时 SHALL 展示说明而不是图表。

#### Scenario: 薄弱词分布图

- **GIVEN** 至少存在一条含薄弱词的口语记录
- **WHEN** 用户打开学习报告
- **THEN** 报告 SHALL 用柱状图展示薄弱词及其出现次数

#### Scenario: 进步趋势图

- **GIVEN** 存在两条及以上已评分口语记录
- **WHEN** 用户打开学习报告
- **THEN** 报告 SHALL 按时间展示口语练习的变化趋势（内部连续分或已确认正确词数）

#### Scenario: 数据不足时展示说明

- **GIVEN** 已评分口语记录少于两条
- **WHEN** 用户打开学习报告
- **THEN** 趋势区 SHALL 展示数据不足的说明
- **AND** 趋势区 MUST NOT 展示虚构曲线

#### Scenario: 报告口径排除未确认词

- **GIVEN** 口语记录中存在"没听清（本次未评）"的词
- **WHEN** 计算报告中的薄弱词与错误相关统计
- **THEN** 未确认词 MUST NOT 被计入薄弱词、错误率或扣分口径

### Requirement: Load sample mistake data for demo

错题本空态 SHALL 提供"载入示例数据"入口，载入内置的至少 3 条文本示例记录；重复载入 MUST NOT 产生重复示例。

#### Scenario: 载入示例数据

- **GIVEN** 错题本没有任何记录
- **WHEN** 用户点击"载入示例数据"
- **THEN** 应用 SHALL 保存至少 3 条示例记录（覆盖口语与讲题）
- **AND** 这些记录 SHALL 在独立的演示视图中展示列表、报告与复习计划，退出后不影响个人数据

#### Scenario: 重复载入不产生重复记录

- **GIVEN** 已载入过示例数据
- **WHEN** 用户再次触发载入示例数据
- **THEN** 应用 MUST NOT 新增重复的示例记录
- **AND** 应用 SHALL 提示示例数据已存在

#### Scenario: 示例数据只含文本

- **GIVEN** 示例数据已载入
- **WHEN** 检查示例记录内容
- **THEN** 示例记录 SHALL 只包含文本与数值摘要
- **AND** 示例数据 MUST NOT 包含音频或照片
