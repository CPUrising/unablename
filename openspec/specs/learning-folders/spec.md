# learning-folders Specification

## Purpose
让学生按教材和单元统一整理题目与跟读素材，在调整目录时保留资料和学习记录。学生可在两处使用同一套目录，并能继续访问尚未归类的旧资料。

## Requirements

### Requirement: Share one folder hierarchy across learning libraries

题库与跟读素材库 SHALL 使用同一目录树，保留现有三个主入口。

#### Scenario: 跨入口创建和修改

- **GIVEN** 孩子在题库建立「五年级上册 / Unit 1」
- **WHEN** 切换到跟读素材库并修改该单元名称或移动至另一本教材
- **THEN** 两处 SHALL 显示一致的完整路径，重启后仍然一致

#### Scenario: 拒绝无效目录

- **GIVEN** 已存在父目录和子目录
- **WHEN** 输入空名、同级重名或试图移入自身或后代
- **THEN** 应用 SHALL 提示原因，原目录和资料归属保持不变

### Requirement: Organize existing items without changing learning content

题目和跟读素材 SHALL 均可单独归入一个文件夹或移回未归类，初始资料与自行添加的资料遵循相同的整理规则。

#### Scenario: 旧资料首次打开

- **GIVEN** 已有题目、音频及评测历史
- **WHEN** 首次打开支持目录的版本
- **THEN** 旧资料 SHALL 默认未归类，原题型、日期、音频与历史不变

#### Scenario: 修改归属

- **GIVEN** 某资料已归入一个单元
- **WHEN** 选择另一单元或未归类
- **THEN** 仅该资料的归属 SHALL 改变，不得复制资料或产生学习次数

#### Scenario: 同题合并

- **GIVEN** 修改题干触发现有题目合并规则
- **WHEN** 题库保留一条记录
- **THEN** 保留条目已有目录 SHALL 优先，无目录时继承被合并条目的目录，原条目不得重复显示

### Requirement: Protect materials during folder changes

删除文件夹 MUST NOT 删除学习资料、错题或评测历史。

#### Scenario: 删除非空目录

- **GIVEN** 目录下有直接资料与子目录
- **WHEN** 用户确认删除且上移子目录没有重名冲突
- **THEN** 直接资料 SHALL 回到未归类，子目录连同其内容上移一级

#### Scenario: 取消或上移重名

- **GIVEN** 已打开删除确认
- **WHEN** 用户取消或上移会造成同级重名
- **THEN** 应用 SHALL 保留原目录和全部归属，发生冲突时说明原因

#### Scenario: 目录服务失败

- **GIVEN** 目录不可读取或写入
- **WHEN** 用户打开资料列表或尝试整理
- **THEN** 应用 SHALL 提示失败，原有学习入口仍可使用，不得显示虚假的保存成功
