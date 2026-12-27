# Spec Delta

## MODIFIED Requirements

### Requirement: Save assessment results to mistake book

口语跟读与拍照讲题的结果区 SHALL 提供"加入错题本"动作，保存对应的学习记录并给出成功反馈；同一结果重复加入 MUST NOT 产生重复记录。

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

#### Scenario: 保存带题图的讲题结果

- **GIVEN** 当前题目具有拍照、相册选择或题库恢复的题目图片，且已生成讲解文本
- **WHEN** 用户点击"加入错题本"
- **THEN** 应用 SHALL 将当前题目图片快照与该条错题一并保存
- **AND** 图片是否随讲解发送给大模型 MUST NOT 改变题目图片随错题保存的行为

#### Scenario: 保存拆图后的单题结果

- **GIVEN** 一张题图已拆成多道各自带裁剪图的题目，当前小题已生成讲解文本
- **WHEN** 用户将当前小题加入错题本
- **THEN** 该条错题 SHALL 保存当前小题对应的裁剪图片
- **AND** 应用 MUST NOT 使用拆图前整页或其他小题的裁剪图代替

#### Scenario: 保存无图讲题结果

- **GIVEN** 当前题目没有可用图片，但已生成讲解文本
- **WHEN** 用户点击"加入错题本"
- **THEN** 应用 SHALL 正常保存题目文本、讲解文本与时间
- **AND** 应用 MUST NOT 虚构图片或阻止保存

#### Scenario: 保存失败时保留当前结果

- **GIVEN** 题目图片处理或本地存储写入失败
- **WHEN** 用户点击"加入错题本"
- **THEN** 应用 SHALL 提示保存失败并保留当前结果
- **AND** 应用 MUST NOT 声称已保存

#### Scenario: 未生成结果时不提供保存动作

- **GIVEN** 用户尚未生成讲解或评测结果
- **WHEN** 查看所在页面
- **THEN** 页面 MUST NOT 出现可点击的"加入错题本"动作

#### Scenario: 只保存文本不保存媒体

- **GIVEN** 用户保存口语评测结果
- **WHEN** 检查已保存的口语记录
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
- **AND** 带题图的讲题记录详情 SHALL 在题干前展示该条错题保存的题目图片，并展示题目文本与讲解文本

#### Scenario: 查看无图或旧讲题记录

- **GIVEN** 讲题记录未保存图片，包括本功能上线前创建的旧记录
- **WHEN** 用户查看记录详情
- **THEN** 页面 SHALL 正常展示题目文本与讲解文本
- **AND** 页面 MUST NOT 展示占位图、按文字匹配图片或声称存在题图

#### Scenario: 删除记录

- **GIVEN** 列表中存在记录
- **WHEN** 用户确认删除一条记录
- **THEN** 该记录及其题目图片快照 SHALL 从列表与本地存储中移除
- **AND** 薄弱词、观察项、复习计划与报告 SHALL 随之更新
- **AND** 来源资料及其图片 MUST NOT 被删除

#### Scenario: 空态引导

- **GIVEN** 尚未保存任何记录
- **WHEN** 用户打开错题本
- **THEN** 页面 SHALL 展示空态说明与保存入口引导（如去口语跟读、拍照讲题保存，或载入示例数据）
- **AND** 页面 MUST NOT 展示虚构的统计或图表

### Requirement: Preserve independent mistakes after source deletion

原资料删除后应用 SHALL 保留错题、已保存题目图片及可用来源说明。

#### Scenario: 删除源资料后重建同名资料

- **GIVEN** 学生删除已加入错题本的题目或跟读素材
- **WHEN** 再次打开错题本或新建同名资料
- **THEN** 原错题 SHALL 仍可独立查看，带题图的讲题记录 SHALL 展示原保存图片，并能按原资料已删除筛选，显示加入时的标题和路径，不自动关联新资料
- **AND** 单独删除错题不得删除题库或跟读素材

#### Scenario: 读取失败

- **GIVEN** 来源资料库或目录暂不可用
- **WHEN** 学生查看错题
- **THEN** 应用 SHALL 保留原内容、已保存题目图片与来源快照，提示暂不可用，不得标记为已删除
