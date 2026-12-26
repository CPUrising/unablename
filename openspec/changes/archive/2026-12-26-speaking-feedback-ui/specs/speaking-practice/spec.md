## ADDED Requirements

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

## MODIFIED Requirements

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
