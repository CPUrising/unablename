## MODIFIED Requirements

### Requirement: Provide homework question image input

"拍照讲题"页面 SHALL 提供相机拍摄、相册选择、内置示例题目三种题目图片来源；相机不可用或权限被拒绝时，用户 SHALL 仍能通过相册继续，列表有题目时也可直接打开。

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
- **WHEN** 用户从「我的题目」首次打开一条尚未识别的初始题目
- **THEN** 应用 SHALL 使用对应的示例图片作为待识别题目图片

#### Scenario: 相机权限被拒绝或设备无可用相机

- **GIVEN** 相机权限被拒绝或设备没有可用相机
- **WHEN** 用户进入"拍照讲题"页面或尝试拍照
- **THEN** 应用 SHALL 提示相机不可用及处理方式
- **AND** 用户 SHALL 仍能通过相册提供图片，并可打开已有题目


## ADDED Requirements

### Requirement: Manage homework in one local list

首页 SHALL 提供「拍照识题」「从相册选择」和统一的「我的题目」。所有条目均可打开、校对、直接讲解和删除，不按来源分区或添加来源标签。

#### Scenario: 首次打开与重启

- **GIVEN** 用户第一次进入新版题目库
- **WHEN** 首页加载完成
- **THEN** 列表 SHALL 包含三道初始题，现有错题记录保持不变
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

### Requirement: Read the current explanation in a focused detail view

详情页 SHALL 展示可校对题目和当前讲解。所有题目沿用相同的直接讲解与朗读流程。

#### Scenario: 查看分步讲解

- **GIVEN** 用户从列表打开已有题目
- **WHEN** 用户校对后点击开始讲解
- **THEN** 页面 SHALL 逐步展示本题讲解，不强制先看提示或提交答案
- **AND** 无法可靠区分答案和步骤时 SHALL 完整展示原始讲解，不猜测答案
- **AND** 返回列表 SHALL 停止朗读与未完成的请求，迟到内容不得混入下一题
