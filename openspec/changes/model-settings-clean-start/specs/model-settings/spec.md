## ADDED Requirements

### Requirement: Configure model services on device
应用 SHALL 允许从拍照讲题和口语跟读进入同一设置页，分别配置对话与可选转写服务。

#### Scenario: 保存配置
- **GIVEN** 已输入有效 HTTPS 服务地址、模型名及密钥
- **WHEN** 用户保存后发起新请求或重启
- **THEN** 对应服务 SHALL 采用保存值，密钥只在 Keychain 持久化

#### Scenario: 修改失败
- **GIVEN** 用户更换主机但未提供新密钥，或配置无效
- **WHEN** 点击保存
- **THEN** 应用 SHALL 拒绝保存并保留旧值，MUST NOT 向新主机发送旧密钥

#### Scenario: 清除凭据
- **GIVEN** 已配置服务
- **WHEN** 用户清除该服务配置
- **THEN** 后续远程调用 SHALL 提示前往配置，本地识别、评分和历史查看仍可用

#### Scenario: 测试连接
- **GIVEN** 已填写对话服务参数
- **WHEN** 用户主动测试连接
- **THEN** 应用 SHALL 只发送固定测试文本并显示结果，不发送学习数据或显示密钥

### Requirement: Start with empty personal libraries
应用 SHALL 在首次启动和空库重启时展示真实空态。

#### Scenario: 没有学习记录
- **GIVEN** 无用户数据
- **WHEN** 打开各首页和学习报告
- **THEN** 应用 MUST NOT 自动添加或显示样题、示例句、演示文件夹、历史、错题或模拟统计

#### Scenario: 旧库升级
- **GIVEN** 已有个人素材和学习记录
- **WHEN** 升级启动
- **THEN** 应用 SHALL 保留已有数据，不追加演示数据
