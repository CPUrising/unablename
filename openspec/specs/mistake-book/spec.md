# mistake-book Specification

## Purpose
把拍照讲题与口语跟读的结果保存为本地错题记录，聚合薄弱词与观察项，展示学习报告图表，并给出面向家长的简单间隔复习闭环。

## Requirements

### Requirement: Save assessment results to mistake book

口语跟读与拍照讲题的结果区 SHALL 提供"加入错题本"动作，保存对应的文本记录并给出成功反馈；同一结果重复加入 MUST NOT 产生重复记录。

#### Scenario: 保存口语评测结果

- **GIVEN** 口语跟读已展示一次评测结果
- **WHEN** 用户点击"加入错题本"
- **THEN** 应用 SHALL 保存一条包含目标句、等级或未评分状态、已确认与目标词数、逐词差异、时间的记录
- **AND** 应用 SHALL 提示已保存
- **AND** 用户再次点击同一结果的"加入错题本" MUST NOT 新增重复记录

#### Scenario: 保存讲题结果

- **GIVEN** 拍照讲题已生成讲解文本
- **WHEN** 用户点击"加入错题本"
- **THEN** 应用 SHALL 保存一条包含题目文本、讲解文本与时间的记录
- **AND** 应用 SHALL 提示已保存

#### Scenario: 保存失败时保留当前结果

- **GIVEN** 本地存储写入失败
- **WHEN** 用户点击"加入错题本"
- **THEN** 应用 SHALL 提示保存失败并保留当前结果
- **AND** 应用 MUST NOT 声称已保存

#### Scenario: 未生成结果时不提供保存动作

- **GIVEN** 用户尚未生成讲解或评测结果
- **WHEN** 查看所在页面
- **THEN** 页面 MUST NOT 出现可点击的"加入错题本"动作

#### Scenario: 只保存文本不保存媒体

- **GIVEN** 用户分别保存口语评测结果与讲题结果
- **WHEN** 检查已保存记录
- **THEN** 记录 SHALL 只包含文本与数值摘要
- **AND** 记录 MUST NOT 包含音频或照片内容

### Requirement: Browse, view detail and delete saved records

错题本页 SHALL 按时间倒序列出已保存记录并展示类别与摘要，用户 SHALL 能查看详情并删除记录；没有记录时展示空态引导。

#### Scenario: 列表按时间倒序展示

- **GIVEN** 已保存多条记录
- **WHEN** 用户打开错题本
- **THEN** 列表 SHALL 按时间从新到旧展示每条记录的类别、摘要与时间

#### Scenario: 查看记录详情

- **GIVEN** 列表中存在记录
- **WHEN** 用户点开一条记录
- **THEN** 口语记录详情 SHALL 展示目标句、等级或未评分、已确认词数、逐词差异与观察项
- **AND** 讲题记录详情 SHALL 展示题目文本与讲解文本

#### Scenario: 删除记录

- **GIVEN** 列表中存在记录
- **WHEN** 用户确认删除一条记录
- **THEN** 该记录 SHALL 从列表与本地存储中移除
- **AND** 薄弱词、观察项、复习计划与报告 SHALL 随之更新

#### Scenario: 空态引导

- **GIVEN** 尚未保存任何记录
- **WHEN** 用户打开错题本
- **THEN** 页面 SHALL 展示空态说明与保存入口引导（如去口语跟读、拍照讲题保存，或载入示例数据）
- **AND** 页面 MUST NOT 展示虚构的统计或图表

### Requirement: Aggregate weak words and observation items

错题本 SHALL 从已保存的口语记录聚合"读错/漏读"词为薄弱词并按出现次数降序展示；"没听清（本次未评）"的词 SHALL 单列为待观察，MUST NOT 计入薄弱词或读错数量。

#### Scenario: 薄弱词按出现次数聚合

- **GIVEN** 多条口语记录中同一个目标词被读错或漏读
- **WHEN** 计算薄弱词
- **THEN** 该词 SHALL 以聚合后的出现次数展示
- **AND** 薄弱词列表 SHALL 按出现次数从多到少排序

#### Scenario: 未确认词仅作为观察项

- **GIVEN** 某目标词在口语记录中的状态为"没听清（本次未评）"
- **WHEN** 用户查看薄弱词与观察项
- **THEN** 该词 SHALL 只出现在待观察列表并展示出现次数
- **AND** 该词 MUST NOT 出现在薄弱词排行中，也 MUST NOT 计入读错次数

#### Scenario: 正确词不进入薄弱词

- **GIVEN** 口语记录中所有词均为正确
- **WHEN** 用户查看薄弱词
- **THEN** 页面 SHALL 显示暂无薄弱词的说明
- **AND** 页面 MUST NOT 展示空图表或虚构薄弱词

### Requirement: Show learning report charts

学习报告 SHALL 基于已保存记录用图表展示薄弱词分布与口语练习进步趋势；数据不足时 SHALL 展示说明而不是图表。

#### Scenario: 薄弱词分布图

- **GIVEN** 至少存在一条含薄弱词的口语记录
- **WHEN** 用户打开学习报告
- **THEN** 报告 SHALL 用柱状图展示薄弱词及其出现次数

#### Scenario: 进步趋势图

- **GIVEN** 存在两条及以上口语记录
- **WHEN** 用户打开学习报告
- **THEN** 报告 SHALL 按时间展示口语练习的变化趋势（内部连续分或已确认正确词数）

#### Scenario: 数据不足时展示说明

- **GIVEN** 口语记录少于两条
- **WHEN** 用户打开学习报告
- **THEN** 趋势区 SHALL 展示数据不足的说明
- **AND** 趋势区 MUST NOT 展示虚构曲线

#### Scenario: 报告口径排除未确认词

- **GIVEN** 口语记录中存在"没听清（本次未评）"的词
- **WHEN** 计算报告中的薄弱词与错误相关统计
- **THEN** 未确认词 MUST NOT 被计入薄弱词、错误率或扣分口径

### Requirement: Schedule spaced review for weak words

错题本 SHALL 为薄弱词生成简单间隔复习计划（首次 1 天后、之后 3 天、7 天），首页展示今日待复习，并允许标记"已复习"或"已掌握"；只在应用内提示，不发系统通知。

#### Scenario: 新薄弱词进入复习计划

- **GIVEN** 用户保存了一条含薄弱词的口语记录
- **WHEN** 应用生成复习计划
- **THEN** 该薄弱词 SHALL 以 1 天后为首次复习日期进入计划

#### Scenario: 首页展示今日待复习

- **GIVEN** 存在已到复习日期的薄弱词
- **WHEN** 用户打开错题本
- **THEN** 首页 SHALL 展示这些待复习词及其所属目标句
- **AND** 未到复习日期的词 MUST NOT 出现在今日待复习中

#### Scenario: 标记已复习后顺延

- **GIVEN** 某个薄弱词处于今日待复习
- **WHEN** 用户标记"已复习"
- **THEN** 该词的下次复习日期 SHALL 按下一间隔（3 天，再到 7 天）顺延
- **AND** 该词 SHALL 不再出现在今日待复习中

#### Scenario: 标记已掌握后移出待复习

- **GIVEN** 某个薄弱词处于待复习计划中
- **WHEN** 用户标记"已掌握"
- **THEN** 该词 SHALL 不再出现在今日待复习与后续复习计划中
- **AND** 其历史记录与薄弱词统计 SHALL 保留

#### Scenario: 已掌握的词再次读错

- **GIVEN** 某个已标记"已掌握"的词在后续口语记录中再次被读错或漏读
- **WHEN** 保存新的口语记录
- **THEN** 该词 SHALL 重新进入复习计划并重新从首次间隔开始

### Requirement: Load sample mistake data for demo

错题本空态 SHALL 提供"载入示例数据"入口，载入内置的至少 3 条文本示例记录；重复载入 MUST NOT 产生重复示例。

#### Scenario: 载入示例数据

- **GIVEN** 错题本没有任何记录
- **WHEN** 用户点击"载入示例数据"
- **THEN** 应用 SHALL 保存至少 3 条示例记录（覆盖口语与讲题）
- **AND** 这些记录 SHALL 出现在列表、报告与复习计划中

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
