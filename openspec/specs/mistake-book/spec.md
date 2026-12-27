# mistake-book Specification

## Purpose
把拍照讲题与口语跟读的结果保存为本地错题记录，聚合薄弱词与观察项，展示学习报告图表，并给出面向家长的简单间隔复习闭环。

## Requirements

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
