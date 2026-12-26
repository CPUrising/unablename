## ADDED Requirements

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
