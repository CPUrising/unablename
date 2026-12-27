## ADDED Requirements

### Requirement: Group split audio by source

拆分保存 SHALL 默认使用音频名称作为可编辑子目录名。

#### Scenario: 同名目录

- **GIVEN** 父目录已有同名文件夹
- **WHEN** 查看保存位置
- **THEN** 应用 SHALL 提示复用并只检查该文件夹直接包含的素材，允许改名新建

#### Scenario: 批量归类

- **GIVEN** 用户已确认分句及保存位置
- **WHEN** 保存成功
- **THEN** 应用 SHALL 打开实际目标目录，按添加时间和句序展示本批
- **AND** 归类失败时 SHALL 保留目标和已保存片段，重试不重复导出，不自动改成未归类
