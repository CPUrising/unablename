# Spec Delta

## MODIFIED Requirements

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
