# Spec Delta

## Purpose

为小学 3–6 年级学生家长提供口语跟读评测闭环：播放英文示范、录制孩子跟读、识别朗读内容并计算完整度/准确度/流利度评分、逐词标注与中文纠正建议。

## ADDED Requirements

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
- **THEN** 应用 SHALL 使用该次录音进入识别与评分流程

#### Scenario: 达到最长录音时长自动停止

- **GIVEN** 正在录音
- **WHEN** 录音时长达到 60 秒上限
- **THEN** 应用 SHALL 自动停止录音并进入识别与评分流程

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
- **THEN** 应用 SHALL 使用该文件作为朗读输入进入识别与评分流程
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

停止录音后，应用 SHALL 识别英文朗读文本并基于词级文本对齐与音频流利度计算完整度、准确度、流利度与总分（0–100），同时展示逐词标注。

#### Scenario: 评分完成展示结果

- **GIVEN** 录音包含可识别的英语语音
- **WHEN** 语音识别与评分完成
- **THEN** 页面 SHALL 展示 0–100 总分以及完整度、准确度、流利度三个分项
- **AND** 页面 SHALL 展示逐词标注（正确、读错、漏读）及多读词

#### Scenario: 无法识别或识别为空

- **GIVEN** 录音不含有效语音或语音识别失败
- **WHEN** 识别结束
- **THEN** 应用 SHALL 提示未识别到有效朗读或失败原因，并允许重新录音
- **AND** 应用 MUST NOT 展示虚构的评分结果

#### Scenario: 重新录音

- **GIVEN** 页面已展示一次评分结果
- **WHEN** 用户选择重新录音
- **THEN** 应用 SHALL 清除上一次评分结果并回到可录音状态

#### Scenario: 离开页面或切换目标句时取消任务

- **GIVEN** 录音、识别或评分正在进行
- **WHEN** 用户离开"口语跟读"页面、切换目标句或点击重新录音
- **THEN** 应用 SHALL 取消进行中的录音、识别与建议生成任务

### Requirement: Show correction suggestions with fallback

评分完成后，应用 SHALL 提供针对漏读、读错、多读与语速的中文纠正建议；优先由大模型生成，AI 不可用时回退本地规则建议并明确提示。

#### Scenario: AI 生成纠正建议

- **GIVEN** 评分结果已生成且大模型配置可用
- **WHEN** 评分完成
- **THEN** 应用 SHALL 流式展示中文纠正建议

#### Scenario: AI 不可用时回退本地建议

- **GIVEN** 评分结果已生成但大模型未配置或建议请求失败
- **WHEN** 评分完成
- **THEN** 应用 SHALL 展示基于评分结果的本地纠正建议
- **AND** 应用 SHALL 提示 AI 建议暂不可用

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
