## ADDED Requirements

### Requirement: Select a target before entering focused reading

口语主页 SHALL 在「我的句子」中统一提供所有可用目标句，不按来源分组或加来源标签。

#### Scenario: 选择并试听目标句

- **GIVEN** 列表包含初始句和自行添加的句子
- **WHEN** 孩子点击任一句子
- **THEN** 跟读准备页 SHALL 展示完整原句、示范播放与停止、开始录音和选择我的朗读文件
- **AND** 返回列表后 SHALL 保留当前选句，原有文件名与可用时长仍可查看

#### Scenario: 区分两种文件用途

- **GIVEN** 孩子已有目标句
- **WHEN** 从准备页选择自己的朗读文件
- **THEN** 文件 SHALL 仅用于当前评测，不能新增目标句
- **AND** 只有主页的添加跟读素材流程可保存新的示范句

### Requirement: Keep recording actions accessible while reading

录音时 SHALL 显示目标原句、已录时长、结束录音和取消，不显示未生成的评测标记。

#### Scenario: 录制长句

- **GIVEN** 孩子已开始录音
- **WHEN** 使用大字号滚动阅读长句
- **THEN** 结束与取消 SHALL 仍可操作，原句无判错标记
- **AND** 点击结束后 SHALL 进入处理中状态并阻止重复提交，成功后展示原有评测结果

#### Scenario: 中途退出

- **GIVEN** 麦克风正在录音
- **WHEN** 用户取消、返回列表或切换底部入口
- **THEN** 应用 SHALL 停止采集与计时，不提交该次评测，并保留目标句

#### Scenario: 录音不可用

- **GIVEN** 已选目标句但麦克风权限被拒绝
- **WHEN** 用户尝试录音
- **THEN** 页面 SHALL 提示处理方式，关闭提示后仍可选择自己的朗读文件
