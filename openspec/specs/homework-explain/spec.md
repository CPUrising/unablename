# homework-explain Specification

## Purpose

为小学 3–6 年级学生家长提供"拍照讲题"闭环：从英语作业题图片中提取题目文字，经大模型生成可照着讲的中文分步讲解，并支持语音朗读与失败兜底。

## Requirements

### Requirement: Provide homework question image input

"拍照讲题"页面 SHALL 提供相机拍摄、相册选择、内置示例题目三种题目图片来源；相机不可用或权限被拒绝时，用户 SHALL 仍能通过相册继续，列表有题目时也可直接打开。拍照与相册选题 SHALL 先进入四边形框选页，确认识别范围后再进入识别与校对。

#### Scenario: 使用相机拍摄题目

- **GIVEN** 用户在"拍照讲题"页面且已授予相机权限
- **WHEN** 用户选择拍照并完成拍摄
- **THEN** 应用 SHALL 先展示该照片的四边形框选页，而不是直接开始识别

#### Scenario: 从相册选择题目图片

- **GIVEN** 用户在"拍照讲题"页面
- **WHEN** 用户从相册选择一张图片
- **THEN** 应用 SHALL 先展示该图片的四边形框选页，而不是直接开始识别

#### Scenario: 框选并确认识别范围

- **GIVEN** 框选页已显示原图与自动检测的四边形（或默认内缩矩形）
- **WHEN** 用户拖拽角点调整范围并确认，或选择整页
- **THEN** 应用 SHALL 按所选四边形透视校正为矩形图片，并继续现有预处理、识别与校对流程

#### Scenario: 取消框选

- **GIVEN** 用户处于框选页
- **WHEN** 用户取消或重拍/重选
- **THEN** 应用 MUST NOT 创建题目或发起识别
- **AND** 应用 SHALL 允许重新选择图片

#### Scenario: 使用内置示例题目

- **GIVEN** 用户在"拍照讲题"页面
- **WHEN** 用户从「我的题目」首次打开一条尚未识别的初始题目
- **THEN** 应用 SHALL 使用对应的示例图片作为待识别题目图片

#### Scenario: 相机权限被拒绝或设备无可用相机

- **GIVEN** 相机权限被拒绝或设备没有可用相机
- **WHEN** 用户进入"拍照讲题"页面或尝试拍照
- **THEN** 应用 SHALL 提示相机不可用及处理方式
- **AND** 用户 SHALL 仍能通过相册提供图片，并可打开已有题目

### Requirement: Recognize and confirm question text

选定图片后，应用 SHALL 在本地识别图片中的中文与英文题目文字，并在发起讲解前展示可编辑的识别结果。

#### Scenario: 识别成功后展示可编辑文本

- **GIVEN** 已选定包含文字的题目图片
- **WHEN** 文字识别完成
- **THEN** 页面 SHALL 展示识别出的题目文本
- **AND** 该文本 SHALL 允许用户编辑

#### Scenario: 识别不到文字

- **GIVEN** 已选定题目图片
- **WHEN** 识别结果为空或仅含空白字符
- **THEN** 应用 SHALL 提示未识别到题目文字，并引导用户重新选图或手动输入
- **AND** 题目文本为空时应用 MUST NOT 发起讲解

#### Scenario: 使用修订后的文本发起讲解

- **GIVEN** 识别结果已展示且用户已修改文本
- **WHEN** 用户确认开始讲解
- **THEN** 讲解请求 SHALL 使用用户修订后的题目文本

### Requirement: Generate step-by-step explanation with cancellation and retry

题目文本确认后，应用 SHALL 请求大模型生成面向家长的中文分步讲解并逐步展示；讲解进行中用户 SHALL 能停止生成，失败时 SHALL 能重试。

#### Scenario: 流式展示分步讲解

- **GIVEN** 题目文本非空且大模型配置可用
- **WHEN** 用户开始讲解
- **THEN** 应用 SHALL 展示讲解进行中状态
- **AND** 讲解内容 SHALL 随生成逐步展示
- **AND** 讲解 SHALL 覆盖题目大意、解题步骤、答案与给家长的辅导提示

#### Scenario: 停止生成

- **GIVEN** 讲解正在生成中
- **WHEN** 用户点击停止
- **THEN** 应用 SHALL 取消正在进行的讲解请求
- **AND** 不再追加新的讲解内容
- **AND** 已生成的讲解内容 SHALL 保留展示

#### Scenario: 生成失败后可重试

- **GIVEN** 讲解请求因网络异常、服务端错误或超时失败
- **WHEN** 请求结束
- **THEN** 应用 SHALL 展示失败提示与重试入口
- **AND** 用户重试时 SHALL 使用当前题目文本重新发起讲解

#### Scenario: 未配置大模型凭据

- **GIVEN** 应用未配置可用的接口地址、模型或 API 密钥
- **WHEN** 用户开始讲解
- **THEN** 应用 SHALL 提示需要先完成大模型配置
- **AND** 应用 MUST NOT 展示伪造的讲解内容

### Requirement: Speak explanation aloud

讲解生成后，应用 SHALL 支持使用设备语音朗读讲解内容，并允许用户随时停止。

#### Scenario: 播放讲解朗读

- **GIVEN** 页面存在已生成的讲解内容
- **WHEN** 用户点击朗读
- **THEN** 应用 SHALL 开始朗读讲解文本
- **AND** 页面 SHALL 显示正在朗读状态并提供停止操作

#### Scenario: 停止朗读

- **GIVEN** 讲解正在朗读
- **WHEN** 用户点击停止朗读、开始新的讲解或离开"拍照讲题"页面
- **THEN** 朗读 SHALL 停止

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

### Requirement: Manage homework in one local list

首页 SHALL 提供「拍照识题」「从相册选择」和统一的「我的题目」。所有条目均可打开、校对、直接讲解和删除，不按来源分区或添加来源标签。

#### Scenario: 首次打开与重启

- **GIVEN** 用户第一次进入新版题目库
- **WHEN** 首页加载完成
- **THEN** 列表 SHALL 包含三道初始题，现有错题记录保持不变
- **AND** 重启 MUST NOT 重复添加或恢复已删除的初始题

#### Scenario: 校对后保存

- **GIVEN** 用户拍照或从相册选择图片并校对了非空题干
- **WHEN** 用户点击「开始讲解」
- **THEN** 应用 SHALL 直接请求讲解并在本机保留校对后的题干，不持久化用户原图
- **AND** 即使联网讲解失败，已成功保存的题目 SHALL 仍能从列表打开
- **AND** 仅选图、空题干或校对时退出 MUST NOT 创建记录

#### Scenario: 重复提交与再次编辑

- **GIVEN** 列表已有相同题干
- **WHEN** 用户再次提交仅首尾空白不同的题目
- **THEN** 应用 SHALL 复用原条目并置顶，不新增副本
- **AND** 从列表打开旧题修改为新内容后再讲解 SHALL 更新当前条目，若与已有条目相同则合并，错题本保持不变

#### Scenario: 删除最后一题

- **GIVEN** 列表仅剩一题
- **WHEN** 用户确认删除该题
- **THEN** 页面 SHALL 显示空状态并保留拍照与相册入口，重新启动仍为空
- **AND** 用户取消删除时 MUST NOT 更改记录

#### Scenario: 本地保存失败

- **GIVEN** 题干已校对但本地存储写入失败
- **WHEN** 用户发起讲解
- **THEN** 应用 SHALL 提示题目未保存并保留本次讲解能力，不得虚报保存成功

### Requirement: Read the current explanation in a focused detail view

详情页 SHALL 展示可校对题目和当前讲解。所有题目沿用相同的直接讲解与朗读流程。

#### Scenario: 查看分步讲解

- **GIVEN** 用户从列表打开已有题目
- **WHEN** 用户校对后点击开始讲解
- **THEN** 页面 SHALL 逐步展示本题讲解，不强制先看提示或提交答案
- **AND** 无法可靠区分答案和步骤时 SHALL 完整展示原始讲解，不猜测答案
- **AND** 返回列表 SHALL 停止朗读与未完成的请求，迟到内容不得混入下一题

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

### Requirement: Import a checked written worksheet locally

题库 SHALL 支持本次经核对的七道笔试大题，保留题图和文字，排除听力。

#### Scenario: 首次导入与重启

- **GIVEN** 模拟器已有题目和学习记录
- **WHEN** 导入本地笔试题包并重启
- **THEN** 七题 SHALL 各出现一次，跨页题完整，原有记录不变且不增加学习次数
- **AND** 打开及讲解后再次查看 SHALL 保留题包中的题图，删除后不自动恢复

#### Scenario: 导入失败

- **GIVEN** 题包有损坏或缺少图片
- **WHEN** 导入
- **THEN** 应用 MUST NOT 部分入库或覆盖旧数据

### Requirement: Explain an image with explicit consent

拍照、相册与题包的题目 SHALL 允许用户选择结合原图讲解。

#### Scenario: 图文讲解

- **GIVEN** 已选有效图片且用户勾选结合原图讲解
- **WHEN** 用户确认题干并点击开始讲解
- **THEN** 模型 SHALL 收到当前题图与校对文字，保留题号、下划线、选项和图形关系
- **AND** 切换读图模式 SHALL 清理过期讲解

#### Scenario: 默认或失败

- **GIVEN** 尚未勾选或图片发送失败
- **WHEN** 用户请求讲解
- **THEN** 未勾选时 MUST NOT 上传图片，读图失败时 SHALL 提示重试且不得假装已看图

### Requirement: Use official DeepSeek for chat and image explanations

应用 SHALL 通过 DeepSeek 官方兼容接口处理图文讲解和文字对话，语音转写沿用独立服务与凭据。

#### Scenario: 转写与讲解隔离

- **GIVEN** 配置了官方对话密钥且未提供语音转写密钥
- **WHEN** 用户尝试远程转写
- **THEN** 应用 MUST NOT 把对话密钥发往转写服务，仍可使用原有本机识别路径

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

拍照和相册导入 SHALL 在校对时允许选择文件夹，题型与归属独立；讲解详情页右上角 SHALL 提供 `…` 菜单，含「选择文件夹」。

#### Scenario: 在目录中新建

- **GIVEN** 用户在某单元添加新题
- **WHEN** 校对完成并提交
- **THEN** 新题 SHALL 默认归入当前目录，根页默认未归类，主动选择优先，取消校对不得新增题目
- **AND** 返回时若筛选隐藏新题，切回全部并显示该题

#### Scenario: 新草稿在讲解前保存并归类

- **GIVEN** 用户已拍照或从相册选题并完成校对，但尚未生成讲解
- **WHEN** 用户通过详情页右上角 `…` 菜单的「选择文件夹」选定目录（含未归类）
- **THEN** 应用 SHALL 将当前题目保存到题库并按所选目录归类
- **AND** 保存后该题 SHALL 可在题库中找到，无需先生成讲解

#### Scenario: 空草稿不创建题目

- **GIVEN** 当前题目文字为空或仅含空白
- **WHEN** 用户尝试通过详情页菜单选择文件夹
- **THEN** 应用 MUST NOT 新增题目或目录归属
- **AND** 应用 SHALL 提示先输入或确认识别到的题目文字

#### Scenario: 已入库题目改归属

- **GIVEN** 题目已在题库中，可能已有历次讲解
- **WHEN** 用户在讲解前或讲解后通过详情页菜单改选目录或移回未归类
- **THEN** 归属 SHALL 立即生效并在题库列表同步显示
- **AND** 题干、题型、讲解版本与提交时间 MUST NOT 因改归属而改变

#### Scenario: 重复拍题

- **GIVEN** 匹配到已有题目
- **WHEN** 再次提交
- **THEN** 系统 SHALL 保留原归属与历次讲解，只有主动选择归属才改变目录，不新增重复题

#### Scenario: 目录失效或写入失败

- **GIVEN** 当前目录已删除或归属无法写入
- **WHEN** 用户浏览或提交
- **THEN** 系统 SHALL 提示失败并提供返回全部或重新选择的入口，保留已保存题目与讲解，重试归类不重复讲解

### Requirement: Review multiple questions from one photo

应用 SHALL 在拍照与相册校对页提供可选拆题，保存前允许检查题目文字、题图范围和分类。

#### Scenario: 一页多道题

- **GIVEN** 一页包含两道独立题和一篇带小题的阅读理解
- **WHEN** 用户选择拆题
- **THEN** 应用 SHALL 将阅读材料与关联小题保留在同一组，允许调整、合并、勾选和分类
- **AND** 每题题图范围 SHALL 支持在原图上框选调整，确认后按框选区域裁剪
- **AND** 用户可主动按框选区域更新题目文字，未触发时不得覆盖已编辑文字
- **AND** 确认保存后仅选中题进入我的题目，各自保留题图和讲解记录，不自动生成讲解

#### Scenario: 边界不清或用户取消

- **GIVEN** 用户已有校对草稿
- **WHEN** 无法可靠确定题目范围或用户取消拆题
- **THEN** 应用 SHALL 保留原图和已校对文字，允许继续整题讲解，不上传图片或新增题目

#### Scenario: 批量保存失败

- **GIVEN** 用户选中多道题
- **WHEN** 保存过程中发生写入错误
- **THEN** 应用 SHALL 保留可重试草稿，不留下部分新增题目
