## ADDED Requirements

### Requirement: Browse speaking materials by shared folder

跟读目标选择页 SHALL 在共用目录中仅展示跟读素材，支持全部、未归类和逐级浏览。

#### Scenario: 从单元开始跟读

- **GIVEN** 单元和下级目录同时有题目和跟读素材
- **WHEN** 学生进入单元并选择一句跟读
- **THEN** 列表 SHALL 包含本级和下级的不同跟读素材，排除题目，显示路径和子目录
- **AND** 返回时 SHALL 保留目录、搜索和排序，支持返回上级

#### Scenario: 目录不可用

- **GIVEN** 当前目录被删除或目录服务不可用
- **WHEN** 学生返回列表
- **THEN** 应用 SHALL 提示并回到全部素材，仍可开始跟读

### Requirement: Find and resume speaking materials

应用 SHALL 提供最近练习、目录内搜索和排序。

#### Scenario: 继续最近练习

- **GIVEN** 多条素材已有可关联的评测记录
- **WHEN** 学生在全部素材页未输入搜索词
- **THEN** 最近区 SHALL 按最后完成评测时间倒序展示最多三条不同且仍存在的素材
- **AND** 试听、导入、回看和取消评测 MUST NOT 更新练习时间或增加报告次数

#### Scenario: 搜索与排序

- **GIVEN** 当前目录存在未练习或缺少原文件名的素材
- **WHEN** 学生输入关键词并切换排序
- **THEN** 应用 SHALL 去除首尾空格，忽略大小写匹配标题、原句或原文件名，支持练习时间、添加时间和名称排序
- **AND** 无匹配时 SHALL 提供清空搜索入口并保留目录，空目录提供导入提示

### Requirement: Choose a destination for demonstration audio

导入示范音频 SHALL 支持保存前选择归属。

#### Scenario: 在单元内导入

- **GIVEN** 学生从单元或全部素材发起导入
- **WHEN** 学生确认保存
- **THEN** 素材 SHALL 默认归入当前单元或在根页保持未归类，主动选择优先，保存后可找到该素材
- **AND** 取消导入或仅上传本次评测用的朗读文件 MUST NOT 新增素材或目录归属

#### Scenario: 保存归属失败

- **GIVEN** 素材已保存但目录写入失败
- **WHEN** 学生重新选择目录并重试
- **THEN** 系统 SHALL 保留可用音频并只重试归类，不得重复导入或丢失历史
