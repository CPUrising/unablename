# speaking-custom-audio Specification

## Purpose
让用户上传自己的示范音频（老师范读、教材配套音频、家长录音等），经校验、本机或大模型识别、可编辑确认后成为持久化的自定义目标句，并作为口语评测参考句与示范音频复用既有评测口径。

## Requirements

### Requirement: Upload demonstration audio from the speaking page

口语跟读页 SHALL 提供独立的"上传示范音频"入口，用于选择音频作为示范与目标句来源；该入口 MUST NOT 请求麦克风权限或进入录音状态，并 SHALL 与"选择录音文件（评测我的朗读）"在文案与用途上明确区分。

#### Scenario: 上传入口与录音评测入口区分

- **GIVEN** 用户在"口语跟读"页面
- **WHEN** 用户查看音频相关入口
- **THEN** 页面 SHALL 分别展示"上传示范音频"与"选择录音文件"入口
- **AND** 文案 SHALL 说明前者作为示范/目标句来源、后者作为"我的朗读"输入进行评测

#### Scenario: 选择音频文件上传

- **GIVEN** 用户打开"上传示范音频"入口
- **WHEN** 用户选择一个有效音频文件
- **THEN** 应用 SHALL 复制到临时目录并进入校验与识别流程
- **AND** 应用 MUST NOT 请求麦克风权限或进入录音状态

#### Scenario: 取消上传

- **GIVEN** 上传、校验或识别正在进行
- **WHEN** 用户取消、切换目标句或离开"口语跟读"页面
- **THEN** 应用 SHALL 取消进行中的任务并清理临时音频
- **AND** 应用 MUST NOT 新增自定义目标句

### Requirement: Validate uploaded audio before recognition

识别前应用 SHALL 校验音频可读并检查音频质量；文件不可读、音频过短、音量过低或大部分时间为静音时 MUST NOT 进入识别、MUST NOT 保存，并 SHALL 给出中文提示与重新选择入口；超过最大时长上限 MUST NOT 导入。

#### Scenario: 文件无法读取

- **GIVEN** 用户选择了无法作为音频读取的文件
- **WHEN** 应用校验该文件
- **THEN** 应用 SHALL 提示文件无效并允许重新选择或取消
- **AND** 应用 MUST NOT 保存自定义目标句或展示虚构识别文本

#### Scenario: 音频质量不合格

- **GIVEN** 上传音频过短、整体音量过低或大部分时间为静音
- **WHEN** 应用在识别前检查音频质量
- **THEN** 应用 SHALL 提示音频太短、音量太低或大段无声，并允许重新选择
- **AND** 应用 MUST NOT 进入识别或保存

#### Scenario: 音频时长超过上限

- **GIVEN** 上传音频可读但时长超过 300 秒
- **WHEN** 校验完成
- **THEN** 应用 SHALL 提示音频过长并拒绝导入
- **AND** 用户 SHALL 能重新选择更短的音频

### Requirement: Recognize uploaded audio locally first

时长不超过 60 秒且质量合格的音频 SHALL 优先使用设备端英文语音识别；识别请求 MUST NOT 携带偏置的目标句上下文提示；识别文本超过 30 词时 MUST NOT 直接保存，SHALL 提示可改用大模型识别或编辑精简。

#### Scenario: 本机识别成功

- **GIVEN** 上传音频时长不超过 60 秒且质量合格
- **WHEN** 本机语音识别完成
- **THEN** 应用 SHALL 展示识别文本供用户确认
- **AND** 本机识别请求 MUST NOT 携带目标句上下文提示

#### Scenario: 超出本机时长限制

- **GIVEN** 上传音频时长超过 60 秒但不超过 300 秒
- **WHEN** 应用准备识别
- **THEN** 应用 MUST NOT 使用本机语音识别
- **AND** 应用 SHALL 提示改用大模型识别或重新选择更短的音频

#### Scenario: 本机识别结果词数超出

- **GIVEN** 本机识别得到的英文文本超过 30 词
- **WHEN** 应用准备展示确认界面
- **THEN** 应用 MUST NOT 直接保存该识别结果
- **AND** 应用 SHALL 提示词数超出上限，并允许改用大模型识别或编辑精简

#### Scenario: 本机识别为空或失败

- **GIVEN** 本机识别返回空文本、识别失败或设备语音识别不可用
- **WHEN** 识别结束
- **THEN** 应用 SHALL 提示原因并允许重试、改用大模型识别或手动输入
- **AND** 应用 MUST NOT 保存虚构文本

### Requirement: Use remote transcription when local recognition is insufficient

当音频超出本机限制、本机不可用或失败、或用户主动选择时，应用 SHALL 允许调用配置的音频转写端点（当前网关为 `/nonstandard/asr/whisper`，OpenAI 兼容服务为 `/audio/transcriptions`）进行更大规模识别；发送前 SHALL 告知音频将上传到配置的大模型服务；未配置或失败时 SHALL 中文提示并保留其他路径。

#### Scenario: 用户选择大模型识别

- **GIVEN** 上传音频需要或用户希望使用大模型识别，且大模型音频转写配置可用
- **WHEN** 用户确认使用大模型识别
- **THEN** 应用 SHALL 将音频发送到配置的转写端点并展示返回文本供确认
- **AND** 发送前应用 SHALL 告知音频将上传到配置的大模型服务

#### Scenario: 大模型识别未配置

- **GIVEN** 未配置大模型音频转写模型或配置不完整
- **WHEN** 流程需要或用户请求大模型识别
- **THEN** 应用 SHALL 提示该能力未配置
- **AND** 用户 SHALL 能重新选择更短的音频或手动输入目标句

#### Scenario: 大模型识别失败

- **GIVEN** 大模型转写请求网络失败、返回非成功状态或文本为空
- **WHEN** 请求结束
- **THEN** 应用 SHALL 提示失败原因并允许重试、改用本机识别（若可用）或手动输入
- **AND** 应用 MUST NOT 保存虚构文本

#### Scenario: 大模型识别结果词数超出

- **GIVEN** 大模型识别返回文本超过 120 词
- **WHEN** 应用准备展示确认界面
- **THEN** 应用 MUST NOT 直接保存
- **AND** 应用 SHALL 提示词数超出上限，并允许编辑精简或重新选择音频

#### Scenario: 语音识别权限被拒

- **GIVEN** 本机语音识别权限被拒绝或受限
- **WHEN** 应用尝试本机识别
- **THEN** 应用 SHALL 提示权限未开启及前往系统设置的方式
- **AND** 应用 MUST NOT 进入本机识别
- **AND** 用户 SHALL 仍可使用大模型识别或手动输入目标句

### Requirement: Confirm and edit target text before saving

识别结果 SHALL 以可编辑文本展示，用户 MUST 确认后才保存；保存内容 SHALL 包含最终确认文本、原始识别文本与分析记录；文本去除空白后为空时 MUST NOT 保存；识别失败时 SHALL 允许手动输入目标句文本后保存。

#### Scenario: 编辑后确认保存

- **GIVEN** 流程已展示识别文本
- **WHEN** 用户修改文本并点击"保存为我的目标句"
- **THEN** 应用 SHALL 以最终文本与上传音频创建自定义目标句并选中
- **AND** 保存记录 SHALL 同时包含原始识别文本与最终确认文本

#### Scenario: 空文本不可保存

- **GIVEN** 确认文本去除首尾空白后为空
- **WHEN** 用户尝试保存
- **THEN** 应用 MUST NOT 创建自定义目标句
- **AND** 应用 SHALL 提示输入目标句文本

#### Scenario: 取消确认

- **GIVEN** 用户位于文本确认界面
- **WHEN** 用户取消或关闭界面
- **THEN** 应用 SHALL 清理临时音频并恢复到导入前状态
- **AND** 应用 MUST NOT 新增自定义目标句

#### Scenario: 识别失败时手动输入

- **GIVEN** 本机与大模型识别均失败或均不可用
- **WHEN** 用户手动输入英文目标句并保存
- **THEN** 应用 SHALL 以该文本与上传音频保存自定义目标句
- **AND** 分析记录 SHALL 标明识别未成功且文本为手动输入

### Requirement: Persist and manage custom target sentences

确认后的自定义目标句 SHALL 持久化到 App 沙盒（音频文件、原始文件名与 JSON 索引），应用重启后仍可与预置目标句一起列出、选择与使用；用户 SHALL 能删除任意自定义句；删除当前选中句时 SHALL 回退到统一列表的第一项并重置该页状态。

#### Scenario: 重启后出现在统一目标句列表

- **GIVEN** 已保存至少一个自定义目标句
- **WHEN** 用户重新进入"口语跟读"页面
- **THEN** 自定义句 SHALL 与预置目标句出现在同一个目标句列表中（新添加的在前，预置目标句在后）
- **AND** 用户 SHALL 能选中该句并看到其确认文本

#### Scenario: 删除未选中的自定义句

- **GIVEN** 存在一个非当前选中的自定义目标句
- **WHEN** 用户确认删除
- **THEN** 应用 SHALL 从列表、索引与沙盒目录移除该句音频和分析记录
- **AND** 应用 MUST NOT 改变当前选中目标句与已有评测结果

#### Scenario: 删除当前选中的自定义句

- **GIVEN** 当前选中的是自定义目标句
- **WHEN** 用户确认删除
- **THEN** 应用 SHALL 取消进行中的任务、停止播放、清理评测临时音频、清空当前结果与尝试状态
- **AND** 应用 SHALL 选中统一目标句列表中的第一项

#### Scenario: 音频文件缺失

- **GIVEN** 索引中存在记录但其音频文件已被移除
- **WHEN** 应用加载目标句列表
- **THEN** 应用 MUST NOT 提供该句作为可评测目标句且 MUST NOT 崩溃
- **AND** 预置目标句 SHALL 仍可用

#### Scenario: 索引损坏或写入失败

- **GIVEN** 索引文件无法解析或沙盒写入失败
- **WHEN** 应用加载或保存
- **THEN** 应用 SHALL 给出中文提示并保留当前可用目标句与评测结果
- **AND** 应用 MUST NOT 展示半保存或虚构的自定义目标句

### Requirement: Present a unified target sentence list with file name labels

口语跟读页 SHALL 用单一纵向列表展示所有目标句（预置与用户添加），不展示"内置/我的音频"分组或来源徽章；每个条目 SHALL 显示目标句文本、音频文件名标签与可得时长，且仅用户添加的条目可删除。

#### Scenario: 统一列表展示

- **GIVEN** 口语跟读页存在预置目标句与用户添加的目标句
- **WHEN** 用户查看目标句区域
- **THEN** 所有目标句 SHALL 在同一个纵向列表中按条目展示，新添加的在前、预置的在后
- **AND** 每个条目 SHALL 显示目标句文本、文件名标签（如 `傲慢0.m4a`、`demo-01.m4a`）以及可得时的时长
- **AND** 页面 MUST NOT 出现"内置目标句"或"我的音频"分组标题及"上传"来源徽章

#### Scenario: 预置条目只读

- **GIVEN** 统一列表中的条目为预置目标句
- **WHEN** 用户查看该条目
- **THEN** 该条目 SHALL 与其他条目一样可选中并显示真实文件名标签
- **AND** 该条目 MUST NOT 提供删除操作

#### Scenario: 删除按钮仅出现在自定义条目

- **GIVEN** 统一列表中同时存在预置目标句与自定义目标句
- **WHEN** 用户查看各条目
- **THEN** 仅自定义目标句条目 SHALL 显示删除按钮
- **AND** 点击删除 SHALL 先弹出删除确认

#### Scenario: 旧记录缺少原始文件名

- **GIVEN** 历史保存的自定义记录没有原始文件名
- **WHEN** 应用加载统一目标句列表
- **THEN** 该条目 SHALL 以"未命名音频"作为文件名标签展示
- **AND** 该条目 SHALL 仍可选中、评测与删除

### Requirement: Persist analysis records and evaluation history

每个自定义目标句 SHALL 持久化保存上传分析记录（音频质量指标、每次识别尝试的引擎、原始文本、候选与失败原因）与用户编辑信息；每次用该句完成评测后 SHALL 追加评测历史；历史只保留最近 50 条；评测历史 MUST NOT 自动写入错题本。

#### Scenario: 保存上传分析记录

- **GIVEN** 用户保存一个自定义目标句
- **WHEN** 保存完成
- **THEN** 该句记录 SHALL 包含音频质量指标（时长、整体音量、静音占比、质量结论）、识别引擎与原始识别文本或失败原因
- **AND** 该句记录 SHALL 保留用户编辑前的原始识别文本与最终确认文本

#### Scenario: 评测完成后追加历史

- **GIVEN** 用户选中自定义目标句并完成一次评测
- **WHEN** 评测结果生成
- **THEN** 该句评测历史 SHALL 追加一条包含时间、等级或未评分、已确认词数、逐词状态与是否人工改判的记录

#### Scenario: 人工改判更新历史

- **GIVEN** 同一次评测结果中的未确认词被人工改判
- **WHEN** 评测结果重算
- **THEN** 该次评测历史记录 SHALL 更新为改判后的等级与逐词状态
- **AND** 应用 MUST NOT 追加重复记录

#### Scenario: 错题本写入规则不变

- **GIVEN** 自定义目标句完成评测、生成历史或更新历史
- **WHEN** 用户查看错题本
- **THEN** 错题本 MUST NOT 新增或修改记录，除非用户主动点击"加入错题本"

#### Scenario: 历史超出上限

- **GIVEN** 某自定义目标句的评测历史达到 50 条
- **WHEN** 再追加一条新记录
- **THEN** 应用 SHALL 丢弃最旧记录并保留最近 50 条

### Requirement: Use custom target sentence for assessment and demonstration

选中自定义目标句时，口语评测 SHALL 以上传音频的确认文本为参考句、以上传音频为示范音频，并沿用既有识别上下文、对齐、等级、未确认收敛、人工改判与建议口径；示范音频无法播放时 SHALL 回退语音合成；切换目标句与离开页面沿用既有取消与清理行为。

#### Scenario: 以确认文本评测

- **GIVEN** 当前选中自定义目标句
- **WHEN** 用户录音或选择音频文件评测
- **THEN** 识别上下文提示、参考句、逐词标注与建议 SHALL 基于该自定义句的确认文本
- **AND** 等级、已确认词数、未确认词收敛与人工改判口径 MUST 保持不变

#### Scenario: 播放上传音频作为示范

- **GIVEN** 当前选中自定义目标句
- **WHEN** 用户点击听示范
- **THEN** 应用 SHALL 播放该句保存的上传音频
- **AND** 当音频无法加载或播放时，应用 SHALL 回退为语音合成朗读确认文本

#### Scenario: 与我的音频及录音互斥

- **GIVEN** 自定义句示范、我的音频播放或录音正在进行
- **WHEN** 用户开始其中另一种播放或录音
- **THEN** 应用 SHALL 先停止当前播放再开始新的动作，沿用既有互斥行为

#### Scenario: 切换目标句清理

- **GIVEN** 用户在自定义目标句上已有评测结果或任务进行中
- **WHEN** 用户切换到内置目标句或其他自定义目标句
- **THEN** 应用 SHALL 取消进行中的任务、停止播放、清理评测临时音频并重置尝试次数与结果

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

### Requirement: Preserve usable timing for natural speech

分句 SHALL 保留可验证的语音时间信息，并对不能可靠定位的部分提示试听。

#### Scenario: 多词共用时间

- **GIVEN** 一组相邻词共用时间，其他词段时间有效
- **WHEN** 生成切点
- **THEN** 应用 SHALL 保留其他有效边界，不能把共用时间内部的位置标成精确切点

#### Scenario: 原文件识别为空

- **GIVEN** 用户允许本机识别且立体声音频在本机时限内
- **WHEN** 初次识别为空
- **THEN** 应用 SHALL 提供有限本地重试，仍失败时允许手动校对，不自动上传音频
- **AND** 用户取消后不再继续重试，不修改原文件

### Requirement: Suggest semantic boundaries without rewriting

语义分句 SHALL 只在用户确认后发送校对文字和词序号，保留原文及原声。

#### Scenario: 语义建议合法

- **GIVEN** 用户选择语义分句
- **WHEN** 收到有效的词间位置
- **THEN** 应用 SHALL 按原顺序展示可编辑的建议片段，保留原词、标点和顺序，不增加练习次数

#### Scenario: 请求失败或建议无效

- **GIVEN** 已有可编辑草稿
- **WHEN** 模型不可用、请求取消、返回改写文本或无效位置
- **THEN** 应用 SHALL 保留当前草稿与手动切点，允许继续试听和编辑

### Requirement: Refine clip boundaries within word gaps

应用 SHALL 仅在合法词间范围内自动微调，不能越过相邻词的时间边界。

#### Scenario: 间隔不足或静音收益有限

- **GIVEN** 相邻词无安全间隔或中点已经足够安静
- **WHEN** 应用处理建议切点
- **THEN** 应用 SHALL 避免无依据的偏移，无法可靠定位时标记需试听
- **AND** 用户手动调整的切点 SHALL 优先保留

### Requirement: Choose sentence or phrase boundaries

应用 SHALL 允许用户在发送当前片段前选择整句或短语，默认使用整句，选择模式本身不发送请求或改变草稿。

#### Scenario: 同一长句按不同目标练习

- **GIVEN** 当前片段是一句带时间从句的完整长句
- **WHEN** 用户确认按整句拆且没有其他独立句子
- **THEN** 应用 SHALL 保留长句，不因长度强制拆分
- **AND** 改选短语并确认后，应用 SHALL 允许在从句与主句之间采用有效建议

#### Scenario: 保留手动修改

- **GIVEN** 用户已调整当前片段的外部切点
- **WHEN** 用户选择模式后取消或请求失败
- **THEN** 应用 SHALL 保留文字、勾选和切点
- **AND** 成功细分后撤销 SHALL 恢复本次操作前的片段
