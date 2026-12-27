# speaking-assessment Specification

## Purpose
为小学 3–6 年级学生家长提供口语跟读评测闭环：播放英文示范、录制孩子跟读、识别朗读内容并计算完整度/准确度/流利度评分、逐词标注与中文纠正建议。

## Requirements

### Requirement: Provide target sentences and demonstration playback

"口语跟读"页面 SHALL 提供至少 3 条适合小学 3–6 年级的英文目标句，并 SHALL 支持播放与停止示范朗读。

#### Scenario: 选择目标句

- **GIVEN** 用户进入"口语跟读"页面
- **WHEN** 页面完成加载
- **THEN** 页面 SHALL 展示可选的目标句列表与当前选中的目标句文本
- **AND** 可选目标句数量 SHALL 不少于 3 条

#### Scenario: 播放示范朗读

- **GIVEN** 已选中一条目标句
- **WHEN** 用户点击播放示范
- **THEN** 应用 SHALL 播放该目标句的示范朗读
- **AND** 页面 SHALL 显示正在播放状态并提供停止操作

#### Scenario: 停止示范朗读

- **GIVEN** 示范朗读正在播放
- **WHEN** 用户点击停止、切换目标句或离开"口语跟读"页面
- **THEN** 示范朗读 SHALL 停止

### Requirement: Record reading with microphone and handle permission

用户 SHALL 能录制一段跟读音频用于识别与评分；应用 SHALL 处理麦克风与语音识别权限，权限被拒绝时提示并引导处理。

#### Scenario: 开始与停止录音

- **GIVEN** 已选中目标句且麦克风与语音识别权限已授予
- **WHEN** 用户点击开始录音并再次点击停止录音
- **THEN** 应用 SHALL 允许回听该次录音或直接提交

#### Scenario: 达到最长录音时长自动停止

- **GIVEN** 正在录音
- **WHEN** 录音时长达到 60 秒上限
- **THEN** 应用 SHALL 自动停止录音，允许回听或直接提交

#### Scenario: 录音权限被拒绝

- **GIVEN** 麦克风或语音识别权限被拒绝或受限
- **WHEN** 用户尝试录音
- **THEN** 应用 SHALL 提示权限未开启及前往系统设置的方式
- **AND** 应用 MUST NOT 进入录音状态

#### Scenario: 演示播放与录音互斥

- **GIVEN** 示范朗读正在播放
- **WHEN** 用户开始录音
- **THEN** 应用 SHALL 先停止示范朗读

### Requirement: Provide reading audio from an existing audio file

"口语跟读"页面 SHALL 支持从系统文件选择器选择已有音频文件作为朗读输入，且选择文件 SHALL 不要求麦克风权限。

#### Scenario: 选择音频文件进入评测

- **GIVEN** 用户在"口语跟读"页面且已选中目标句
- **WHEN** 用户通过系统文件选择器选择一条有效音频文件
- **THEN** 应用 SHALL 允许回听所选朗读文件或直接提交
- **AND** 应用 MUST NOT 请求麦克风权限或进入录音状态

#### Scenario: 音频文件无效或无法读取

- **GIVEN** 用户在"口语跟读"页面
- **WHEN** 用户选择的文件无法作为音频读取
- **THEN** 应用 SHALL 提示文件无效并允许重新选择文件或录音
- **AND** 应用 MUST NOT 展示虚构的评分结果

#### Scenario: 处理音频文件时取消

- **GIVEN** 应用正在识别或评分所选音频文件
- **WHEN** 用户离开"口语跟读"页面、切换目标句或开始新的录音
- **THEN** 应用 SHALL 取消进行中的识别与建议生成任务并清理临时文件

### Requirement: Replay user's recorded or imported audio

录制或导入音频后，应用 SHALL 提供重播该音频与停止播放的操作，播放我的音频与示范朗读 SHALL 互斥。

#### Scenario: 播放与停止我的音频

- **GIVEN** 用户已录制或导入一段音频
- **WHEN** 用户点击播放我的音频
- **THEN** 应用 SHALL 播放该音频
- **AND** 页面 SHALL 显示正在播放状态并允许停止
- **WHEN** 用户再次点击停止
- **THEN** 播放 SHALL 停止

#### Scenario: 我的音频播放完毕

- **GIVEN** 我的音频正在播放
- **WHEN** 音频播放结束
- **THEN** 页面 SHALL 恢复为未播放状态

#### Scenario: 新的尝试或离开页面时清理音频

- **GIVEN** 页面存在上一段我的音频
- **WHEN** 用户重新录音、重新选择音频文件、切换目标句或离开"口语跟读"页面
- **THEN** 应用 SHALL 停止播放并清理该临时音频
- **AND** 页面 MUST NOT 再提供该音频的播放入口

#### Scenario: 示范朗读与我的音频互斥

- **GIVEN** 我的音频正在播放
- **WHEN** 用户播放示范朗读或开始录音
- **THEN** 应用 SHALL 先停止播放我的音频
- **AND** 示范朗读正在播放时播放我的音频 SHALL 先停止示范朗读

### Requirement: Recognize recording and score

用户提交当前音频后，应用 SHALL 识别英文朗读并基于词级文本对齐与音频流利度评估，仅将已确认词计入评分；结果 SHALL 以等级（很棒/不错/待加强）、已确认词数与逐词清单呈现，不展示百分制精确分数；已确认词数为 0 或不足目标句词数一半时不评分。

#### Scenario: 评分完成展示结果

- **GIVEN** 录音或音频文件包含可识别的英语朗读，且已确认词数达到目标句词数的一半以上
- **WHEN** 语音识别与评分完成
- **THEN** 页面 SHALL 展示等级评价（很棒 / 不错 / 待加强）、已确认词数（如"已确认 5/6 词"）与逐词标注（正确、读错、漏读、没听清）
- **AND** 页面 SHALL 展示多读词
- **AND** 页面 MUST NOT 展示百分制总分或分项百分比

#### Scenario: 确认词数不足时不评分

- **GIVEN** 一次朗读中已确认词数为 0 或不足目标句词数的一半
- **WHEN** 识别与评分完成
- **THEN** 应用 SHALL 不展示等级与分数，并提示本次没听清内容过多、建议重录或重新选择更清晰的音频
- **AND** 应用 MUST NOT 展示虚构的评分结果

#### Scenario: 无法识别或识别为空

- **GIVEN** 录音不含有效语音或语音识别失败
- **WHEN** 识别结束
- **THEN** 应用 SHALL 提示未识别到有效朗读或失败原因，并允许重新录音
- **AND** 应用 MUST NOT 展示虚构的评分结果

#### Scenario: 重新录音

- **GIVEN** 页面已展示一次评分结果
- **WHEN** 用户选择重新录音
- **THEN** 应用 SHALL 清除上一次评分结果与尝试次数并回到可录音状态

#### Scenario: 离开页面或切换目标句时取消任务

- **GIVEN** 录音、识别或评分正在进行
- **WHEN** 用户离开"口语跟读"页面、切换目标句或点击重新录音
- **THEN** 应用 SHALL 取消进行中的录音、识别与建议生成任务

### Requirement: Show correction suggestions with fallback

评分完成后，应用 SHALL 基于已确认的差异（漏读、读错、多读、语速停顿）与未确认词给出中文建议；优先由大模型生成，AI 不可用时回退本地规则建议并提示；未确认词 MUST 表述为"没听清/本次未评"，MUST NOT 表述为读错或要求家长确认后才能继续。

#### Scenario: AI 生成纠正建议

- **GIVEN** 评分结果已生成且大模型配置可用
- **WHEN** 评分完成
- **THEN** 应用 SHALL 流式展示中文纠正建议
- **AND** 建议 SHALL 把未确认词作为"没听清/本次未评"处理或跳过，MUST NOT 将其描述为读错

#### Scenario: AI 不可用时回退本地建议

- **GIVEN** 评分结果已生成但大模型未配置或建议请求失败
- **WHEN** 评分完成
- **THEN** 应用 SHALL 展示基于评分结果的本地纠正建议
- **AND** 应用 SHALL 提示 AI 建议暂不可用

#### Scenario: 本地建议区分未确认词

- **GIVEN** 结果中存在未确认词且使用本地建议
- **WHEN** 应用生成本地建议
- **THEN** 本地建议 SHALL 将未确认词单列为"没听清、本次未评"，MUST NOT 混入读错建议
- **AND** 本地建议 MUST NOT 出现要求家长或教师先确认才能继续的措辞

#### Scenario: 停止建议生成

- **GIVEN** AI 纠正建议正在生成
- **WHEN** 用户离开页面、重新录音、重新选择音频文件或切换目标句
- **THEN** 应用 SHALL 取消建议生成

### Requirement: Bypass system proxy for LLM requests in simulator

应用运行在 iOS 模拟器时 SHALL 让大模型请求直连目标地址而不经过系统代理，避免因代理出口被网关拒绝而导致 AI 建议不可用。

#### Scenario: 模拟器请求大模型不走系统代理

- **GIVEN** 应用运行在 iOS 模拟器且大模型配置可用
- **WHEN** 应用发起大模型请求
- **THEN** 应用 MUST NOT 使用系统 HTTP/HTTPS/SOCKS 代理
- **AND** 请求 SHALL 直接连接配置的 `LLMBaseURL`

#### Scenario: 真实设备保持系统网络设置

- **GIVEN** 应用运行在 iOS 真实设备
- **WHEN** 应用发起大模型请求
- **THEN** 应用 SHALL 沿用系统默认网络设置

### Requirement: Treat uncertain recognition as unconfirmed rather than wrong

语音识别存在歧义时，应用 SHALL 将该词标记为"没听清（本次未评）"而非读错：任一识别候选命中目标词，或替换词与目标词发音相近，均降级为未确认；未确认词 MUST NOT 计为读错、扣分或进入薄弱词记录，并以区别于读错/漏读的符号、颜色与文案展示。

#### Scenario: 多候选命中目标词

- **GIVEN** 语音识别返回多个候选转写，且其中某个候选在某目标词上与目标句一致
- **WHEN** 对齐与评分完成
- **THEN** 该词 SHALL 标记为"没听清（本次未评）"而不是读错

#### Scenario: 替换词发音相近

- **GIVEN** 某目标词被识别为发音相近的词
- **WHEN** 对齐与评分完成
- **THEN** 该词 SHALL 降级为"没听清（本次未评）"

#### Scenario: 差异明显的替换词仍判读错

- **GIVEN** 某目标词被识别为发音差异明显、且所有候选都未命中的词
- **WHEN** 对齐与评分完成
- **THEN** 该词 SHALL 标记为读错并展示所听到的词

#### Scenario: 未确认词的展示区分

- **GIVEN** 结果中存在未确认词
- **WHEN** 页面展示逐词标注
- **THEN** 未确认词 SHALL 以区别于读错/漏读的符号、颜色与文案（如问号与"没听清"）展示
- **AND** 未确认词 MUST NOT 计入读错数量或负面建议

### Requirement: Converge unclear words after limited retries

出现未确认词时，应用 SHALL 至多提供一次整句重录并自动收敛：首次提示重录（也可先看当前结果继续），第二次尝试仍为未确认则取确认正确词更多的一次作为最终结果（并列取较晚一次）；未确认词保持"本次未评"，不计错、不扣分；流程 MUST NOT 出现等待家长或教师确认的挂起状态。

#### Scenario: 首次出现未确认词时提示重录

- **GIVEN** 一次朗读结果中存在未确认词且尚未重录
- **WHEN** 结果展示
- **THEN** 页面 SHALL 提示有若干词没听清，并提供重录整句入口
- **AND** 用户 SHALL 也可先查看当前结果继续，未确认词标为"本次未评"

#### Scenario: 第二次尝试后自动收敛

- **GIVEN** 用户已重录一次，第二次结果仍存在未确认词
- **WHEN** 第二次识别与评分完成
- **THEN** 应用 SHALL 不再要求重录，自动以确认正确词更多的一次尝试作为最终结果
- **AND** 未确认词 SHALL 保持"本次未评"，不计错、不扣分
- **AND** 应用 MUST NOT 出现等待家长或教师确认的挂起状态

#### Scenario: 可选的人工改判通道

- **GIVEN** 结果中存在未确认词
- **WHEN** 用户选择将某个未确认词改判为读对或读错
- **THEN** 应用 SHALL 按改判后的逐词状态重算等级与逐词结果
- **AND** 应用 SHALL 标注该词结果来源为人工改判（区别于系统判定）
- **AND** 不改判时用户 SHALL 仍可完成并保留本次结果

#### Scenario: 切换目标句或离开页面重置尝试

- **GIVEN** 已进行一次尝试并提示重录
- **WHEN** 用户切换目标句、选择重新录音或离开"口语跟读"页面
- **THEN** 应用 SHALL 取消进行中的任务并重置重录次数与结果状态

### Requirement: Use target sentence context and check audio quality before scoring

应用 SHALL 在语音识别时以当前目标句文本作为识别上下文提示，并在评分前检查音频质量；音频过短、音量过低或大部分时间为静音时 SHALL 提示重新朗读或重新选择文件，MUST NOT 进入评分，也 MUST NOT 消耗重录次数。

#### Scenario: 以目标句提示识别

- **GIVEN** 用户录制或选择了一段朗读音频
- **WHEN** 应用发起语音识别
- **THEN** 识别请求 SHALL 携带当前目标句文本作为识别上下文提示

#### Scenario: 音频质量不合格时不评分

- **GIVEN** 音频时长过短、整体音量过低或大部分时间为静音
- **WHEN** 应用在评分前检查音频质量
- **THEN** 应用 SHALL 提示靠近手机或在安静环境重新朗读（或重新选择更清晰的音频文件）
- **AND** 应用 MUST NOT 进入识别评分流程或展示等级/分数
- **AND** 应用 MUST NOT 消耗有限重录次数

#### Scenario: 音频质量合格进入识别评分

- **GIVEN** 音频时长与音量满足要求
- **WHEN** 音频质量检查通过
- **THEN** 应用 SHALL 继续语音识别、对齐与评分

### Requirement: Select a target before entering focused reading

口语主页 SHALL 在「我的句子」中统一提供所有可用目标句，不按来源分组或加来源标签。

#### Scenario: 选择并试听目标句

- **GIVEN** 列表包含初始句和自行添加的句子
- **WHEN** 孩子点击任一句子
- **THEN** 跟读准备页 SHALL 展示完整原句、示范播放与停止、开始录音和选择我的朗读文件
- **AND** 返回列表后 SHALL 保留当前选句，原有文件名与可用时长仍可查看

#### Scenario: 区分两种文件用途

- **GIVEN** 孩子已有目标句
- **WHEN** 从准备页选择自己的朗读文件
- **THEN** 文件 SHALL 仅用于当前评测，不能新增目标句
- **AND** 只有主页的添加跟读素材流程可保存新的示范句

### Requirement: Keep recording actions accessible while reading

录音时 SHALL 显示目标原句、已录时长、结束录音和取消，不显示未生成的评测标记。

#### Scenario: 录制长句

- **GIVEN** 孩子已开始录音
- **WHEN** 使用大字号滚动阅读长句
- **THEN** 结束与取消 SHALL 仍可操作，原句无判错标记
- **AND** 点击结束后 SHALL 进入可选回听状态，确认后才提交评测

#### Scenario: 中途退出

- **GIVEN** 麦克风正在录音
- **WHEN** 用户取消、返回列表或切换底部入口
- **THEN** 应用 SHALL 停止采集与计时，不提交该次评测，并保留目标句

#### Scenario: 录音不可用

- **GIVEN** 已选目标句但麦克风权限被拒绝
- **WHEN** 用户尝试录音
- **THEN** 页面 SHALL 提示处理方式，关闭提示后仍可选择自己的朗读文件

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

### Requirement: Submit current reading with optional playback

应用 SHALL 提供可选回听，默认不播放，仅在用户提交后开始识别与评测。

#### Scenario: 无需回听直接提交

- **GIVEN** 本次录音或导入的朗读音频有效，包括纠正重试
- **WHEN** 音频就绪
- **THEN** 页面 SHALL 允许直接点击「开始评测」、回听或换文件
- **AND** 确认前 MUST NOT 识别、评分、生成建议、增加尝试次数或写入学习历史

#### Scenario: 回听失败或被中断

- **GIVEN** 当前音频尚未完整播放过
- **WHEN** 播放失败、中断或用户停止播放
- **THEN** 应用 SHALL 允许重听、重录、重新选择或取消，且 SHALL 允许直接提交

#### Scenario: 替换与退出

- **GIVEN** 正在回听或等待确认
- **WHEN** 用户放弃、替换、切句或离开页面
- **THEN** 应用 SHALL 停播并清理旧临时音频，旧回调不得影响当前音频

#### Scenario: 明确提交

- **GIVEN** 当前音频就绪或正在播放
- **WHEN** 用户连续点击确认
- **THEN** 应用 SHALL 停止重播并仅对当前音频启动一次评测

### Requirement: Browse speaking materials by shared folder

跟读目标选择页 SHALL 在共用目录中仅展示跟读素材，支持全部、未归类和逐级浏览。

#### Scenario: 从单元开始跟读

- **GIVEN** 单元和下级目录同时有题目和跟读素材
- **WHEN** 学生进入单元并选择一句跟读
- **THEN** 列表 SHALL 包含本级和下级的不同跟读素材，排除题目，显示路径和子目录
- **AND** 返回时 SHALL 保留目录、搜索和排序，支持返回上级

#### Scenario: 目录不可用

- **GIVEN** 当前目录被删除或目录服务不可用
- **WHEN** 学生返回列表
- **THEN** 应用 SHALL 提示并回到全部素材，仍可开始跟读

### Requirement: Find and resume speaking materials

应用 SHALL 提供最近练习、目录内搜索和排序。

#### Scenario: 继续最近练习

- **GIVEN** 多条素材已有可关联的评测记录
- **WHEN** 学生在全部素材页未输入搜索词
- **THEN** 最近区 SHALL 按最后完成评测时间倒序展示最多三条不同且仍存在的素材
- **AND** 试听、导入、回看和取消评测 MUST NOT 更新练习时间或增加报告次数

#### Scenario: 搜索与排序

- **GIVEN** 当前目录存在未练习或缺少原文件名的素材
- **WHEN** 学生输入关键词并切换排序
- **THEN** 应用 SHALL 去除首尾空格，忽略大小写匹配标题、原句或原文件名，支持练习时间、添加时间和名称排序
- **AND** 无匹配时 SHALL 提供清空搜索入口并保留目录，空目录提供导入提示

### Requirement: Choose a destination for demonstration audio

导入示范音频 SHALL 支持保存前选择归属；跟读练习详情页右上角 SHALL 提供 `…` 菜单，含「选择文件夹」，可调整当前句归属（含内置句与自定义素材）。

#### Scenario: 在单元内导入

- **GIVEN** 学生从单元或全部素材发起导入
- **WHEN** 学生确认保存
- **THEN** 素材 SHALL 默认归入当前单元或在根页保持未归类，主动选择优先，保存后可找到该素材
- **AND** 取消导入或仅上传本次评测用的朗读文件 MUST NOT 新增素材或目录归属

#### Scenario: 练习详情页调整归属

- **GIVEN** 学生已进入任一句子的跟读练习页（内置示范句或自定义素材）
- **WHEN** 学生通过右上角 `…` 菜单的「选择文件夹」改选目录或移回未归类
- **THEN** 当前句归属 SHALL 立即生效并在素材列表同步显示
- **AND** 改归属 MUST NOT 重置选句、录音、评测结果、建议或练习状态

#### Scenario: 保存归属失败

- **GIVEN** 素材已保存但目录写入失败，或目录服务不可用
- **WHEN** 学生重新选择目录并重试
- **THEN** 系统 SHALL 保留可用音频并只重试归类，不得重复导入或丢失历史
- **AND** 目录服务不可用时详情页归类入口 SHALL 禁用并说明，不影响录音与评测
