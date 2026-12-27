## ADDED Requirements

### Requirement: Link saved mistakes to stable learning materials

新错题 SHALL 在保存独立内容的同时记录可确定的原资料标识、标题和目录快照。

#### Scenario: 同文不同资料

- **GIVEN** 两张题图题干相同或两条示范音频原句相同
- **WHEN** 学生从其中一条结果加入错题本
- **THEN** 错题 SHALL 关联该题或目标素材的稳定标识，不能依据文字匹配或关联临时朗读文件
- **AND** 重复加入同一结果不得产生重复记录

#### Scenario: 资料移动、改名或合并

- **GIVEN** 已保存带来源的错题
- **WHEN** 来源资料移动、更名、所属目录改名或题目合并
- **THEN** 列表与详情 SHALL 展示存续资料当前的标题和路径，重启后保持一致
- **AND** 错题原始内容、保存时间与复习进度保持不变

### Requirement: Filter saved mistakes by source folder

错题本最近记录 SHALL 支持按共用目录逐级筛选，默认全部。

#### Scenario: 单元内混合复习

- **GIVEN** 某单元及其子目录均有对应错题
- **WHEN** 学生选中该单元
- **THEN** 列表 SHALL 仅显示该范围的讲题和跟读错题，按保存时间倒序展示且数量准确
- **AND** 无结果时可清空筛选，切换目录不改变复习安排和报告

#### Scenario: 未归类与旧资料

- **GIVEN** 旧记录缺少稳定来源标识，新错题关联的资料未归类
- **WHEN** 学生分别筛选来源未关联或未归类
- **THEN** 两组 SHALL 分开展示，旧记录仍可查看，不根据相同文字推测来源

### Requirement: Preserve independent mistakes after source deletion

原资料删除后应用 SHALL 保留错题及可用来源说明。

#### Scenario: 删除源资料后重建同名资料

- **GIVEN** 学生删除已加入错题本的题目或跟读素材
- **WHEN** 再次打开错题本或新建同名资料
- **THEN** 原错题 SHALL 仍可独立查看，并能按原资料已删除筛选，显示加入时的标题和路径，不自动关联新资料
- **AND** 单独删除错题不得删除题库或跟读素材

#### Scenario: 读取失败

- **GIVEN** 来源资料库或目录暂不可用
- **WHEN** 学生查看错题
- **THEN** 应用 SHALL 保留原内容与来源快照，提示暂不可用，不得标记为已删除
