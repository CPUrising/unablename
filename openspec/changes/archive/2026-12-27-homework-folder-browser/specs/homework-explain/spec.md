## ADDED Requirements

### Requirement: Browse homework folders and recent submissions

「我的题目」 SHALL 支持按共用目录逐级浏览，根页默认显示全部题目。

#### Scenario: 进入单元

- **GIVEN** 题库含未归类题和多级目录
- **WHEN** 用户进入一个目录
- **THEN** 页面 SHALL 显示路径和下级目录，列表包含本级与后代题目，每题只计一次
- **AND** 返回上级可继续浏览，根页的未归类入口只列无目录题目

#### Scenario: 继续最近练习

- **GIVEN** 根页未应用筛选
- **WHEN** 打开题库
- **THEN** 最近区 SHALL 按最后提交时间倒序展示最多三道不同的已提交题目，不增加列表计数
- **AND** 回看讲解不得改变顺序，未提交题不得占用最近位置

### Requirement: Combine homework search and filters

题库 SHALL 在当前目录范围内取题干关键词、题型和日期条件的交集。

#### Scenario: 组合查询与返回

- **GIVEN** 学生在某单元内选择题型和日期范围
- **WHEN** 输入带首尾空格的英文关键词
- **THEN** 列表 SHALL 去除查询首尾空格并忽略大小写匹配题干，按最后提交日期含首尾日筛选，沿用原时间分组
- **AND** 打开题目再返回保留路径、条件和展开位置

#### Scenario: 空结果与未练习

- **GIVEN** 当前目录中只有未提交题目
- **WHEN** 用户筛选本月
- **THEN** 页面 SHALL 提示无匹配，可一键清空条件并留在当前目录，空目录单独显示添加提示
- **AND** 日期选项支持单独查看未练习题，无日期限制时也保留这些题

### Requirement: Assign captured homework during review

拍照和相册导入 SHALL 在校对时允许选择文件夹，题型与归属独立。

#### Scenario: 在目录中新建

- **GIVEN** 用户在某单元添加新题
- **WHEN** 校对完成并提交
- **THEN** 新题 SHALL 默认归入当前目录，根页默认未归类，主动选择优先，取消校对不得新增题目
- **AND** 返回时若筛选隐藏新题，切回全部并显示该题

#### Scenario: 重复拍题

- **GIVEN** 匹配到已有题目
- **WHEN** 再次提交
- **THEN** 系统 SHALL 保留原归属与历次讲解，只有主动选择归属才改变目录，不新增重复题

#### Scenario: 目录失效或写入失败

- **GIVEN** 当前目录已删除或归属无法写入
- **WHEN** 用户浏览或提交
- **THEN** 系统 SHALL 提示失败并提供返回全部或重新选择的入口，保留已保存题目与讲解，重试归类不重复讲解
