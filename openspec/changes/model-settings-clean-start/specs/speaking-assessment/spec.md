## MODIFIED Requirements

### Requirement: Provide target sentences and demonstration playback

"口语跟读"页面 SHALL 展示用户保存的英文目标句，并 SHALL 支持播放与停止示范朗读。

#### Scenario: 选择目标句

- **GIVEN** 用户进入"口语跟读"页面
- **WHEN** 已有用户素材且页面完成加载
- **THEN** 页面 SHALL 展示可选的目标句列表与当前选中的目标句文本
- **AND** 页面 MUST NOT 自动追加示例句

#### Scenario: 播放示范朗读

- **GIVEN** 已选中一条目标句
- **WHEN** 用户点击播放示范
- **THEN** 应用 SHALL 播放该目标句的示范朗读
- **AND** 页面 SHALL 显示正在播放状态并提供停止操作

#### Scenario: 停止示范朗读

- **GIVEN** 示范朗读正在播放
- **WHEN** 用户点击停止、切换目标句或离开"口语跟读"页面
- **THEN** 示范朗读 SHALL 停止
