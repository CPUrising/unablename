## ADDED Requirements

### Requirement: Select and move multiple materials

题库与跟读素材库 SHALL 在列表标题旁提供选择入口，并按稳定标识去重。

#### Scenario: 一次整理七道笔试题

- **GIVEN** 筛选结果恰有七道题，其中部分日期组已折叠
- **WHEN** 用户全选并确认移入一个单元
- **THEN** 确认页 SHALL 显示七道题与完整目标路径，成功后七题归属一起更新，题型、讲解与报告保持不变
- **AND** 同一操作 SHALL 支持跟读素材及移回未归类，保留音频与评测记录

#### Scenario: 范围变化或移动失败

- **GIVEN** 已选多条资料
- **WHEN** 用户修改筛选或切换目录
- **THEN** 系统 SHALL 清空选择，避免操作隐藏资料
- **AND** 若确认移动时目录失效或保存失败，系统 SHALL 保留原归属和选择并提示重新选择目标

### Requirement: Rename and favorite learning materials

用户 SHALL 能修改和恢复显示标题，并独立收藏题目或跟读素材。

#### Scenario: 按原内容找回资料

- **GIVEN** 用户重命名并收藏一条资料
- **WHEN** 重启后在所属目录启用只看收藏
- **THEN** 用户 SHALL 能用新标题、原题干、原句或适用的原文件名找到该项
- **AND** 恢复默认标题或取消收藏 SHALL 保留原文件和学习历史，不改变错题本

### Requirement: Warn before importing potential duplicates

系统 SHALL 在提交前提醒已匹配的文字题和可能重复的示范音频。

#### Scenario: 同句不同音频

- **GIVEN** 新示范音频与已有素材的确认原句相同
- **WHEN** 用户尝试保存
- **THEN** 系统 SHALL 允许查看原素材或继续另存，取消时不写入新记录
- **AND** 仅因文字相同 MUST NOT 覆盖不同录音或不同题图

#### Scenario: 已有文字题

- **GIVEN** 新拍文字题匹配已有题目
- **WHEN** 用户准备开始讲解
- **THEN** 应用 SHALL 提示复用已有题目，取消不发起请求，继续时保留讲解历史和原归属，主动更改归属除外

### Requirement: Confirm deletion with history impact

批量删除 SHALL 在确认前明确资料数量和关联记录的影响。

#### Scenario: 按资料类型确认

- **GIVEN** 用户选择了可删除的资料
- **WHEN** 点击删除
- **THEN** 题库 SHALL 提示历次讲解随题删除，独立错题和报告保留
- **AND** 跟读库 SHALL 提示音频和对应评测记录将移除并影响报告，取消时不做修改

#### Scenario: 受保护资料和部分失败

- **GIVEN** 用户选择了多条跟读素材
- **WHEN** 选择含受保护素材或部分删除失败
- **THEN** 含受保护素材时 SHALL 阻止删除并提示取消勾选
- **AND** 部分失败时 SHALL 显示成功和失败数量，仅保留失败项供重试
