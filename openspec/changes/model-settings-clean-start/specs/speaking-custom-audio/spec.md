## MODIFIED Requirements

### Requirement: Persist and manage custom target sentences

确认后的自定义目标句 SHALL 持久化到 App 沙盒（音频文件、原始文件名与 JSON 索引），应用重启后仍可列出、选择与使用；用户 SHALL 能删除任意自定义句；删除当前选中句时 SHALL 选择剩余首项或在删空时取消选择并重置该页状态。

#### Scenario: 重启后出现在统一目标句列表

- **GIVEN** 已保存至少一个自定义目标句
- **WHEN** 用户重新进入"口语跟读"页面
- **THEN** 自定义句 SHALL 出现在列表中，新添加的在前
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
- **AND** 删空时 SHALL 显示添加入口，不自动补充素材

#### Scenario: 索引损坏或写入失败

- **GIVEN** 索引文件无法解析或沙盒写入失败
- **WHEN** 应用加载或保存
- **THEN** 应用 SHALL 给出中文提示并保留当前可用目标句与评测结果
- **AND** 应用 MUST NOT 展示半保存或虚构的自定义目标句

### Requirement: Present a unified target sentence list with file name labels

口语跟读页 SHALL 用单一纵向列表展示所有目标句，不展示"内置/我的音频"分组或来源徽章；每个条目 SHALL 显示目标句文本、音频文件名标签与可得时长，且仅用户添加的条目可删除。

#### Scenario: 统一列表展示

- **GIVEN** 口语跟读页存在用户添加的目标句
- **WHEN** 用户查看目标句区域
- **THEN** 所有目标句 SHALL 在同一个纵向列表中按条目展示，新添加的在前
- **AND** 每个条目 SHALL 显示目标句文本、文件名标签（如 `傲慢0.m4a`、`demo-01.m4a`）以及可得时的时长
- **AND** 页面 MUST NOT 出现"内置目标句"或"我的音频"分组标题及"上传"来源徽章

#### Scenario: 删除按钮仅出现在自定义条目

- **GIVEN** 统一列表中存在自定义目标句
- **WHEN** 用户查看各条目
- **THEN** 仅自定义目标句条目 SHALL 显示删除按钮
- **AND** 点击删除 SHALL 先弹出删除确认

#### Scenario: 旧记录缺少原始文件名

- **GIVEN** 历史保存的自定义记录没有原始文件名
- **WHEN** 应用加载统一目标句列表
- **THEN** 该条目 SHALL 以"未命名音频"作为文件名标签展示
- **AND** 该条目 SHALL 仍可选中、评测与删除

#### Scenario: 预置条目只读
- **GIVEN** 旧版本的历史记录引用预置素材
- **WHEN** 用户查看历史
- **THEN** 旧引用 SHALL 保持只读，不将预置句重新加入个人列表
