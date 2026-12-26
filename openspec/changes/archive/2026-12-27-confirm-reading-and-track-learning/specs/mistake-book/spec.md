## MODIFIED Requirements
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
- **THEN** 该词 SHALL 从个人复习计划移除，报告中的薄弱词和建议仍依据实际学习历史生成


### Requirement: Explain the scope of saved learning records

学习报告 SHALL 自动统计完成的跟读评测和成功讲题，明确说明统计范围。预填演示、试听、未确认、失败和取消 MUST NOT 计入。错题收藏和复习计划独立于学习报告。

#### Scenario: 只有讲题收藏

- **GIVEN** 用户只有旧讲题收藏，无可靠完成历史
- **WHEN** 打开报告
- **THEN** 页面 SHALL 说明暂无完成记录及统计起点，不用收藏数推断学习次数

#### Scenario: 陪练建议

- **GIVEN** 已评分跟读含读错或漏读
- **WHEN** 打开报告
- **THEN** 页面 SHALL 根据实际薄弱词提供一条听读建议，同句重复词不增加练习次数

#### Scenario: 仅有未确认词

- **GIVEN** 仅有未确认词
- **WHEN** 打开报告
- **THEN** 页面 SHALL 单列待观察并建议安静环境重试，不计入薄弱词和评分趋势

#### Scenario: 自动更新与收藏独立

- **GIVEN** 用户未收藏任何错题
- **WHEN** 完成一次跟读评测或取得完整讲解
- **THEN** 报告 SHALL 自动增加对应次数，同轮改判或纠正重试只更新原结果，独立新练习另计
- **AND** 添加或删除错题收藏 MUST NOT 改变报告次数，自动记录 MUST NOT 创建复习项

#### Scenario: 既有跟读历史

- **GIVEN** 存在有效的自定义句历史及可能重叠的旧错题
- **WHEN** 多次打开报告或重启
- **THEN** 报告 SHALL 按历史记录标识去重，缺失的分数不得编造，删除自定义句后同步移除其历史
