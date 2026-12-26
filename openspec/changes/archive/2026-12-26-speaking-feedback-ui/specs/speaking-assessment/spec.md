## ADDED Requirements

### Requirement: Present reading feedback in sentence order

结果页 SHALL 优先展示本次评测反馈与下一步操作，保留原有等级、已确认词数、识别文本、回放、纠正建议与手动收藏入口。

#### Scenario: 混合结果

- **GIVEN** 十个目标词中八个正确，一个漏读，一个没听清，另有一个多读词
- **WHEN** 孩子查看有效评测结果
- **THEN** 页面 SHALL 展示读对了 8、需练习 1、没听清 1 和已确认 9/10
- **AND** 多读词 SHALL 单列，没听清词 MUST NOT 计入需练习

#### Scenario: 长句和重复词

- **GIVEN** 目标句含标点和重复词
- **WHEN** 孩子放大字号或改判某一次出现的未确认词
- **THEN** 页面 SHALL 按原句自然换行，保留大小写与标点
- **AND** 逐词状态 SHALL 可通过颜色以外的标志辨识，改判只影响对应位置，摘要同步更新

#### Scenario: 根据结果选择下一步

- **GIVEN** 本轮已经完成评测
- **WHEN** 显示主操作
- **THEN** 确认不足时 SHALL 提示本次未评分并提供重录和选文件，不展示等级
- **AND** 首次出现未确认词 SHALL 保留重录和先看结果两种选择，重试收敛后不再要求重录
- **AND** 可评分且已处理重录提示后，有读错或漏读时 SHALL 优先进入练习，全对且无多读时 SHALL 优先返回选句，保留可选练习
