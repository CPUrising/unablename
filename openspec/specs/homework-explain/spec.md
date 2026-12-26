# homework-explain Specification

## Purpose

为小学 3–6 年级学生家长提供"拍照讲题"闭环：从英语作业题图片中提取题目文字，经大模型生成可照着讲的中文分步讲解，并支持语音朗读与失败兜底。

## Requirements

### Requirement: Provide homework question image input

"拍照讲题"页面 SHALL 提供相机拍摄、相册选择、内置示例题目三种题目图片来源；相机不可用或权限被拒绝时，用户 SHALL 仍能通过相册或示例题目继续。

#### Scenario: 使用相机拍摄题目

- **GIVEN** 用户在"拍照讲题"页面且已授予相机权限
- **WHEN** 用户选择拍照并完成拍摄
- **THEN** 应用 SHALL 使用该照片作为待识别题目图片

#### Scenario: 从相册选择题目图片

- **GIVEN** 用户在"拍照讲题"页面
- **WHEN** 用户从相册选择一张图片
- **THEN** 应用 SHALL 使用该图片作为待识别题目图片

#### Scenario: 使用内置示例题目

- **GIVEN** 用户在"拍照讲题"页面
- **WHEN** 用户选择一个内置示例题目
- **THEN** 应用 SHALL 使用对应的示例图片作为待识别题目图片

#### Scenario: 相机权限被拒绝或设备无可用相机

- **GIVEN** 相机权限被拒绝或设备没有可用相机
- **WHEN** 用户进入"拍照讲题"页面或尝试拍照
- **THEN** 应用 SHALL 提示相机不可用及处理方式
- **AND** 用户 SHALL 仍能通过相册或示例题目提供图片

### Requirement: Recognize and confirm question text

选定图片后，应用 SHALL 在本地识别图片中的中文与英文题目文字，并在发起讲解前展示可编辑的识别结果。

#### Scenario: 识别成功后展示可编辑文本

- **GIVEN** 已选定包含文字的题目图片
- **WHEN** 文字识别完成
- **THEN** 页面 SHALL 展示识别出的题目文本
- **AND** 该文本 SHALL 允许用户编辑

#### Scenario: 识别不到文字

- **GIVEN** 已选定题目图片
- **WHEN** 识别结果为空或仅含空白字符
- **THEN** 应用 SHALL 提示未识别到题目文字，并引导用户重新选图或手动输入
- **AND** 题目文本为空时应用 MUST NOT 发起讲解

#### Scenario: 使用修订后的文本发起讲解

- **GIVEN** 识别结果已展示且用户已修改文本
- **WHEN** 用户确认开始讲解
- **THEN** 讲解请求 SHALL 使用用户修订后的题目文本

### Requirement: Generate step-by-step explanation with cancellation and retry

题目文本确认后，应用 SHALL 请求大模型生成面向家长的中文分步讲解并逐步展示；讲解进行中用户 SHALL 能停止生成，失败时 SHALL 能重试。

#### Scenario: 流式展示分步讲解

- **GIVEN** 题目文本非空且大模型配置可用
- **WHEN** 用户开始讲解
- **THEN** 应用 SHALL 展示讲解进行中状态
- **AND** 讲解内容 SHALL 随生成逐步展示
- **AND** 讲解 SHALL 覆盖题目大意、解题步骤、答案与给家长的辅导提示

#### Scenario: 停止生成

- **GIVEN** 讲解正在生成中
- **WHEN** 用户点击停止
- **THEN** 应用 SHALL 取消正在进行的讲解请求
- **AND** 不再追加新的讲解内容
- **AND** 已生成的讲解内容 SHALL 保留展示

#### Scenario: 生成失败后可重试

- **GIVEN** 讲解请求因网络异常、服务端错误或超时失败
- **WHEN** 请求结束
- **THEN** 应用 SHALL 展示失败提示与重试入口
- **AND** 用户重试时 SHALL 使用当前题目文本重新发起讲解

#### Scenario: 未配置大模型凭据

- **GIVEN** 应用未配置可用的接口地址、模型或 API 密钥
- **WHEN** 用户开始讲解
- **THEN** 应用 SHALL 提示需要先完成大模型配置
- **AND** 应用 MUST NOT 展示伪造的讲解内容

### Requirement: Speak explanation aloud

讲解生成后，应用 SHALL 支持使用设备语音朗读讲解内容，并允许用户随时停止。

#### Scenario: 播放讲解朗读

- **GIVEN** 页面存在已生成的讲解内容
- **WHEN** 用户点击朗读
- **THEN** 应用 SHALL 开始朗读讲解文本
- **AND** 页面 SHALL 显示正在朗读状态并提供停止操作

#### Scenario: 停止朗读

- **GIVEN** 讲解正在朗读
- **WHEN** 用户点击停止朗读、开始新的讲解或离开"拍照讲题"页面
- **THEN** 朗读 SHALL 停止

### Requirement: Keep homework explanations bound to the current question

页面 SHALL 仅展示、朗读和保存与当前题干相符的讲解。比较时忽略首尾空白及换行。

#### Scenario: 编辑或清空已讲解的题目

- **GIVEN** 题目 A 已生成讲解，可能正在朗读或已加入错题本
- **WHEN** 用户将题目改为 B 或清空输入
- **THEN** 应用 SHALL 停止朗读，清除旧讲解及页面已保存标记
- **AND** 用户 MUST NOT 再播放或保存旧讲解，已存记录保持不变
- **AND** 页面 SHALL 提示重新讲解，且 MUST NOT 自动发起请求

#### Scenario: 只调整首尾空白

- **GIVEN** 当前题目已有讲解
- **WHEN** 用户只调整题目首尾空白或换行
- **THEN** 页面 SHALL 保留讲解和原有保存状态

#### Scenario: 新题重新讲解并保存

- **GIVEN** 题目 A 已改为 B
- **WHEN** 用户生成 B 的讲解并连续两次尝试保存
- **THEN** 应用 SHALL 只新增一条题目 B 与讲解 B 匹配的记录

#### Scenario: 停止后保留当前题的部分内容

- **GIVEN** 题目 A 已生成部分讲解
- **WHEN** 用户停止生成且未改题
- **THEN** 页面 SHALL 保留已生成内容，改题后该内容立即失效

#### Scenario: 旧请求晚于重试返回

- **GIVEN** 用户停止一次讲解后已重新开始讲解当前题目或另一题
- **WHEN** 旧请求随后返回片段、完成或报错
- **THEN** 旧请求 MUST NOT 改变当前讲解内容、生成状态、错误提示或保存状态
