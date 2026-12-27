## MODIFIED Requirements

### Requirement: Provide homework question image input

"拍照讲题"页面 SHALL 提供相机拍摄、相册选择两种题目图片来源；相机不可用或权限被拒绝时，用户 SHALL 仍能通过相册继续，列表有题目时也可直接打开。拍照与相册选题 SHALL 先进入四边形框选页，确认识别范围后再进入识别与校对。

#### Scenario: 使用相机拍摄题目

- **GIVEN** 用户在"拍照讲题"页面且已授予相机权限
- **WHEN** 用户选择拍照并完成拍摄
- **THEN** 应用 SHALL 先展示该照片的四边形框选页，而不是直接开始识别

#### Scenario: 从相册选择题目图片

- **GIVEN** 用户在"拍照讲题"页面
- **WHEN** 用户从相册选择一张图片
- **THEN** 应用 SHALL 先展示该图片的四边形框选页，而不是直接开始识别

#### Scenario: 框选并确认识别范围

- **GIVEN** 框选页已显示原图与自动检测的四边形（或默认内缩矩形）
- **WHEN** 用户拖拽角点调整范围并确认，或选择整页
- **THEN** 应用 SHALL 按所选四边形透视校正为矩形图片，并继续现有预处理、识别与校对流程

#### Scenario: 取消框选

- **GIVEN** 用户处于框选页
- **WHEN** 用户取消或重拍/重选
- **THEN** 应用 MUST NOT 创建题目或发起识别
- **AND** 应用 SHALL 允许重新选择图片

#### Scenario: 相机权限被拒绝或设备无可用相机

- **GIVEN** 相机权限被拒绝或设备没有可用相机
- **WHEN** 用户进入"拍照讲题"页面或尝试拍照
- **THEN** 应用 SHALL 提示相机不可用及处理方式
- **AND** 用户 SHALL 仍能通过相册提供图片，并可打开已有题目

#### Scenario: 使用内置示例题目

- **GIVEN** 测试夹具包含内置示例
- **WHEN** 用户打开个人题库
- **THEN** 应用 MUST NOT 自动加载示例或展示样题入口

### Requirement: Manage homework in one local list

首页 SHALL 提供「拍照识题」「从相册选择」和统一的「我的题目」。所有条目均可打开、校对、直接讲解和删除，不按来源分区或添加来源标签。

#### Scenario: 首次打开与重启

- **GIVEN** 用户第一次进入新版题目库
- **WHEN** 首页加载完成
- **THEN** 列表 SHALL 仅显示用户已保存的题目，无题时展示添加引导，现有错题记录保持不变
- **AND** 重启 MUST NOT 重复添加或恢复已删除的初始题

#### Scenario: 校对后保存

- **GIVEN** 用户拍照或从相册选择图片并校对了非空题干
- **WHEN** 用户点击「开始讲解」
- **THEN** 应用 SHALL 直接请求讲解并在本机保留校对后的题干，不持久化用户原图
- **AND** 即使联网讲解失败，已成功保存的题目 SHALL 仍能从列表打开
- **AND** 仅选图、空题干或校对时退出 MUST NOT 创建记录

#### Scenario: 重复提交与再次编辑

- **GIVEN** 列表已有相同题干
- **WHEN** 用户再次提交仅首尾空白不同的题目
- **THEN** 应用 SHALL 复用原条目并置顶，不新增副本
- **AND** 从列表打开旧题修改为新内容后再讲解 SHALL 更新当前条目，若与已有条目相同则合并，错题本保持不变

#### Scenario: 删除最后一题

- **GIVEN** 列表仅剩一题
- **WHEN** 用户确认删除该题
- **THEN** 页面 SHALL 显示空状态并保留拍照与相册入口，重新启动仍为空
- **AND** 用户取消删除时 MUST NOT 更改记录

#### Scenario: 本地保存失败

- **GIVEN** 题干已校对但本地存储写入失败
- **WHEN** 用户发起讲解
- **THEN** 应用 SHALL 提示题目未保存并保留本次讲解能力，不得虚报保存成功

### Requirement: Use official DeepSeek for chat and image explanations

应用 SHALL 通过用户配置的 DeepSeek 官方接口或兼容接口处理图文讲解和文字对话，语音转写沿用独立服务与凭据。

#### Scenario: 转写与讲解隔离

- **GIVEN** 配置了官方对话密钥且未提供语音转写密钥
- **WHEN** 用户尝试远程转写
- **THEN** 应用 MUST NOT 把对话密钥发往转写服务，仍可使用原有本机识别路径
