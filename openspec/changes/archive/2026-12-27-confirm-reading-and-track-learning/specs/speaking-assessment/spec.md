## ADDED Requirements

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

## MODIFIED Requirements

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
