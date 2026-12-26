# speaking-practice Specification

## Purpose
把一次口语评测结果转化为孩子可独立完成的练习流程：分块跟读、重点词卡、慢速循环示范与可选家长话术，不依赖家长在场，也不新增评分判定。

## Requirements

### Requirement: Offer self-practice entry from assessment result

口语跟读展示评测结果后 SHALL 提供"开始练习"入口，并基于当前结果生成包含薄弱词与未确认词的练习计划；没有结果时 MUST NOT 提供入口。

#### Scenario: 从结果进入练习

- **GIVEN** 口语跟读已展示一次评测结果
- **WHEN** 用户点击"开始练习"
- **THEN** 应用 SHALL 进入练习页
- **AND** 练习计划 SHALL 包含本次读错/漏读词与未确认词（若存在）

#### Scenario: 没有结果时不提供入口

- **GIVEN** 尚未生成评测结果
- **WHEN** 用户查看口语跟读页
- **THEN** 页面 MUST NOT 出现可点击的"开始练习"动作

#### Scenario: 全部正确时的练习计划

- **GIVEN** 评测结果中所有词均为正确
- **WHEN** 用户点击"开始练习"
- **THEN** 练习 SHALL 以整句分块跟读为主
- **AND** 页面 MUST NOT 展示空的重点词卡

### Requirement: Practice sentence in chunks

练习页 SHALL 把目标句切分为语块并逐块引导"听示范 → 自己跟读 → 下一块"；分块跟读 MUST NOT 录音识别或判定对错，并支持回听与跳过。

#### Scenario: 无标点长句保留意群

- **GIVEN** 目标句包含「six years old I saw」及「a book called true stories from nature」
- **WHEN** 生成跟读语块
- **THEN** 系统 SHALL 在第二个 I 前断开，保持 I saw 和 called true stories from nature 各自完整

#### Scenario: 长句切成多个语块

- **GIVEN** 目标句为长句（超过长度阈值或含多个可断意群）
- **WHEN** 应用生成练习计划
- **THEN** 目标句 SHALL 被切成 2–3 个语块并逐块展示

#### Scenario: 短句作为整句块

- **GIVEN** 目标句为短句
- **WHEN** 应用生成练习计划
- **THEN** 目标句 SHALL 作为单个整句块展示

#### Scenario: 分块跟读不评分

- **GIVEN** 用户处于某个语块
- **WHEN** 用户点击"听示范"或"我再读"
- **THEN** 应用 MUST NOT 请求麦克风或语音识别权限
- **AND** 页面 MUST NOT 展示对错、分数或通过判定
- **AND** 用户 SHALL 能进入下一块或跳过当前块

#### Scenario: 回听与任意跳转

- **GIVEN** 用户已完成或跳过若干语块
- **WHEN** 用户选择上一块或任意语块
- **THEN** 应用 SHALL 回到该语块并允许重新听示范与继续后续块

### Requirement: Practice key word cards

练习计划 SHALL 为薄弱词（读错/漏读）与未确认词生成重点词卡并提供慢速示范发音；词卡 MUST NOT 判对错且可跳过，未确认词 MUST NOT 被表述为读错。

#### Scenario: 生成重点词卡

- **GIVEN** 评测结果包含读错/漏读词或未确认词
- **WHEN** 用户进入练习
- **THEN** 这些词 SHALL 出现在重点词卡中
- **AND** 未确认词 SHALL 标注为"没听清（本次未评）"并与薄弱词区分展示

#### Scenario: 词卡慢速示范

- **GIVEN** 用户位于某张词卡
- **WHEN** 用户点击"听示范"
- **THEN** 应用 SHALL 以慢速播放该词的发音

#### Scenario: 跳过或完成词卡不判定

- **GIVEN** 用户位于某张词卡
- **WHEN** 用户点击跳过或"我会读了"
- **THEN** 应用 SHALL 进入下一张词卡或下一阶段
- **AND** 页面 MUST NOT 展示对错或通过判定

### Requirement: Slow-loop demonstration playback

示范播放 SHALL 每次点击只慢速播放一遍，并在进入下一步、停止、离开练习页或应用进入后台时立即停止；同一时刻 SHALL 只播放一个音频。

#### Scenario: 慢速循环播放示范

- **GIVEN** 用户处于某个语块或整句块
- **WHEN** 用户点击「慢速播放」
- **THEN** 应用 SHALL 慢速播放该段示范一次
- **AND** 播完后 SHALL 自动停止并恢复「慢速播放」，再次点击才重播

#### Scenario: 缺少示范音频时回退语音合成

- **GIVEN** 当前语块没有对应的示范音频文件
- **WHEN** 用户播放该块示范
- **THEN** 应用 SHALL 以慢速语音合成播放该块文本

#### Scenario: 进入下一步或离开页面停止播放

- **GIVEN** 示范正在播放
- **WHEN** 用户进入下一步、点击停止、离开练习页或应用进入后台
- **THEN** 播放 SHALL 立即停止

#### Scenario: 播放互斥

- **GIVEN** 某段示范或词卡发音正在播放
- **WHEN** 用户播放另一段示范或词卡发音
- **THEN** 应用 SHALL 先停止正在播放的音频再开始新的播放

### Requirement: Show child task and optional parent script

练习页每一步 SHALL 同时提供"孩子任务"说明与可折叠的"家长话术"；家长不在场 MUST NOT 阻塞或挂起流程，话术 MUST NOT 把未确认词说成读错或要求家长确认后才能继续。

#### Scenario: 默认展示孩子任务

- **GIVEN** 用户位于练习页任一步骤
- **WHEN** 查看页面
- **THEN** 页面 SHALL 展示面向孩子的简短任务提示（如"听示范，再读一遍"）
- **AND** 家长话术 SHALL 默认折叠且可展开

#### Scenario: 家长不在场也能完成

- **GIVEN** 家长话术从未展开
- **WHEN** 用户依次完成或跳过所有步骤
- **THEN** 流程 SHALL 正常到达练习完成页
- **AND** 页面 MUST NOT 出现等待家长或教师确认才能继续的提示

#### Scenario: 家长话术口径

- **GIVEN** 当前步骤涉及未确认词
- **WHEN** 用户展开该步家长话术
- **THEN** 话术 MUST NOT 把该词说成读错
- **AND** 话术 MUST NOT 要求家长先确认才能继续

### Requirement: Finish practice and optionally retake full sentence

练习完成后 SHALL 展示完成摘要并提供"整句再测一次"与结束返回；再测 SHALL 复用既有口语评测流程与口径，练习过程 MUST NOT 写入错题本。

#### Scenario: 完成练习展示摘要

- **GIVEN** 用户已完成或跳过最后一步
- **WHEN** 用户结束练习
- **THEN** 页面 SHALL 展示完成摘要（如已练语块数与词卡数）
- **AND** 页面 SHALL 提供"整句再测一次"与"返回口语跟读"入口

#### Scenario: 整句再测复用既有评测

- **GIVEN** 用户位于练习完成页
- **WHEN** 用户点击"整句再测一次"
- **THEN** 应用 SHALL 进入既有口语评测流程（录音或选择音频文件）
- **AND** 质量前置、重录收敛、等级与逐词口径 SHALL 保持不变

#### Scenario: 练习不写入错题本

- **GIVEN** 用户完成一轮练习
- **WHEN** 用户查看错题本
- **THEN** 练习过程 MUST NOT 新增错题记录或修改既有记录

#### Scenario: 中途退出保留评测结果

- **GIVEN** 练习进行中
- **WHEN** 用户返回或关闭练习页
- **THEN** 应用 SHALL 立即停止播放并回到口语跟读结果页
- **AND** 当前评测结果 SHALL 保持展示不丢失

### Requirement: Keep practice progress and playback controls readable

练习页 SHALL 清晰展示当前步骤、练习内容和主操作，并允许独立跳过。

#### Scenario: 大字跟读并切换语块

- **GIVEN** 孩子在大字号下慢速听长语块
- **WHEN** 查看当前语块并选择下一块或跳过
- **THEN** 文本 SHALL 完整换行，播放期间可找到停止操作，切步时停止示范
- **AND** 进度 SHALL 随步骤更新，家长话术默认折叠，跳过不计入已练

#### Scenario: 完成后返回

- **GIVEN** 孩子已到达练习摘要
- **WHEN** 选择返回口语跟读
- **THEN** 页面 SHALL 保留原评测结果与可用的回放入口
- **AND** 选择整句再测时 SHALL 回到同一目标句的准备状态
