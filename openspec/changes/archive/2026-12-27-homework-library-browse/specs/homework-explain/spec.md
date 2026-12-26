## ADDED Requirements

### Requirement: Classify homework regardless of input source

每题 SHALL 归入一个题型。所有题目使用同一套分类与更正入口。

#### Scenario: 校对题目时确认分类

- **GIVEN** 用户拍照、从相册选题或打开初始题目
- **WHEN** 题干识别完成
- **THEN** 校对区 SHALL 展示可修改的题型建议，无法判断时显示「待分类」
- **AND** 不选题型也可开始讲解，未提交的新题 MUST NOT 写入题库

#### Scenario: 手动更正与重复提交

- **GIVEN** 已有题目被手动指定题型
- **WHEN** 用户重新讲解、重复拍摄同一题或从列表修改分类
- **THEN** 人工选择 SHALL 优先于自动建议，本次明确更正优先，重启后保留
- **AND** 只修改分类 MUST NOT 改变讲解时间、重新请求讲解或新增题目

### Requirement: Browse homework by type and calendar date

「我的题目」 SHALL 默认展示全部题目，选择题型后仅显示该类题的非空时间分组与对应数量。

#### Scenario: 本月和历史浏览

- **GIVEN** 所选题型含本月、今年早些月份和往年记录
- **WHEN** 用户浏览或展开历史分组
- **THEN** 本月 SHALL 按日倒序直接展示题目，今年其他月份按月展开到日期，往年按年展开到月和日
- **AND** 同日按最后提交时间倒序，返回列表保留筛选与展开位置

#### Scenario: 初始题与已有数据

- **GIVEN** 用户升级前已有题目和未提交的初始题
- **WHEN** 打开题库
- **THEN** 旧题 SHALL 保留原题干及真实提交时间，未提交的题目归入「未练习」，不得显示占位年份或来源标签
- **AND** 已删除的初始题 MUST NOT 重新出现

#### Scenario: 筛选中新增其他类型

- **GIVEN** 用户正筛选阅读理解
- **WHEN** 用户提交新填空题后返回
- **THEN** 列表 SHALL 切回全部并显示该题，不能因原筛选而隐藏新题
