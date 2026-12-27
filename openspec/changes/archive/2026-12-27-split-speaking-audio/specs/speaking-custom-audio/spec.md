## ADDED Requirements

### Requirement: Suggest sentence boundaries for demonstration audio

示范音频确认页 SHALL 支持按句拆分，保留原有单条保存入口，不改变评测用朗读文件流程。

#### Scenario: 自动建议分句

- **GIVEN** 学生选择不超过 300 秒的有效教材音频
- **WHEN** 选择按句拆分
- **THEN** 应用 SHALL 利用可用的时间信息、停顿和文字断句生成按时间排序的候选，展示各段文本和起止时间
- **AND** 无可靠时间信息的估算片段 SHALL 标记需试听，不能直接作为已确认结果保存

#### Scenario: 转写不可用

- **GIVEN** 识别失败、不可用或没有可靠切点
- **WHEN** 学生进入校对
- **THEN** 应用 SHALL 保留原音频并提供手动输入和切分，不虚构文本
- **AND** 未确认使用模型时 MUST NOT 上传音频

### Requirement: Preview and edit sentence clips before saving

用户 SHALL 能逐句试听、修改文字、调整切点、拆分、合并相邻片段及选择保存范围。

#### Scenario: 修改误切位置

- **GIVEN** 某句话被切成两段或切点落在单词中间
- **WHEN** 用户合并相邻段、修改共享边界或重新切分
- **THEN** 应用 SHALL 保持文字顺序和时间范围合法，修改后可重新试听，各段不重叠且不越界
- **AND** 切换试听或退出时 SHALL 停止之前的播放

#### Scenario: 检查保存条件

- **GIVEN** 用户已经勾选要保存的句子
- **WHEN** 所选片段为空、缺少英文、边界无效、超过 60 秒或超过 30 词，或估算片段尚未试听确认
- **THEN** 应用 SHALL 指明需处理的句子并阻止提交，保留校对内容

### Requirement: Save independent speaking materials as a batch

应用 SHALL 将确认的片段按原顺序保存为独立跟读素材，并保留原文件名、句序和时间范围。

#### Scenario: 保存到单元

- **GIVEN** 学生完成试听校对并选择目录
- **WHEN** 确认保存多句
- **THEN** 每句 SHALL 具有独立标识、对应原声片段、确认文字和独立评测记录，导入本身不增加练习次数
- **AND** 疑似重复时 SHALL 允许取消、跳过重复或保留两份，删除一条不影响其他句或原文件

#### Scenario: 取消或导出失败

- **GIVEN** 批量保存尚未提交清单
- **WHEN** 用户取消或任一片段导出、写入失败
- **THEN** 应用 SHALL 保留原文件和既有资料，不留下部分可见记录，失败时可从草稿重试

#### Scenario: 目录写入失败

- **GIVEN** 本批素材清单已完整提交
- **WHEN** 共用目录归类失败
- **THEN** 应用 SHALL 提示素材已保存，支持整批重新归类，不重复生成素材
