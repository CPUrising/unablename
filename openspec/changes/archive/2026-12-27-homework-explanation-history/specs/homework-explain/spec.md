## ADDED Requirements

### Requirement: Reopen completed explanations offline

应用 SHALL 按题在本机保留每次完整讲解，允许离线打开最近和以往版本。

#### Scenario: 重启后回看

- **GIVEN** 已完成一次讲解且未加入错题本
- **WHEN** 重启后从「我的题目」选择「查看上次讲解」
- **THEN** 页面 SHALL 展示对应题干、时间、讲解方式与原正文，并支持朗读
- **AND** 回看 MUST NOT 联网、上传图片、更改提交时间或增加学习次数

#### Scenario: 同题重新生成

- **GIVEN** 该题已有成功讲解
- **WHEN** 用户点击「重新生成」并收到完整结果
- **THEN** 新讲解 SHALL 成为最近一版，先前版本可按时间打开，本次只记录一次完成

#### Scenario: 再次生成失败

- **GIVEN** 正在重新生成
- **WHEN** 用户停止、离页、请求失败或只收到不完整响应
- **THEN** 历史 SHALL 保持不变，用户仍可打开之前的完整讲解

#### Scenario: 原题或图片变化

- **GIVEN** 旧版本基于原题或原图生成
- **WHEN** 用户更改题干或换图
- **THEN** 应用 MUST NOT 把旧版本当作新题的讲解
- **AND** 缺少原图时 SHALL 提示重新选择图片才能再次读图，回看原讲解无需原图

#### Scenario: 删除题目

- **GIVEN** 题目已有多版讲解和独立错题收藏
- **WHEN** 用户确认删除题目
- **THEN** 关联讲解 SHALL 一并删除，独立收藏与报告不变
