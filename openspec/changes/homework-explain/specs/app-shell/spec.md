# Spec Delta

## MODIFIED Requirements

### Requirement: App launches into three-feature navigation

应用冷启动后 SHALL 展示"拍照讲题""口语跟读""错题本"三个功能入口，且默认选中"拍照讲题"。

#### Scenario: 首次启动展示三个功能入口

- **GIVEN** 应用处于冷启动状态
- **WHEN** 应用完成启动并显示主界面
- **THEN** 界面 SHALL 展示"拍照讲题""口语跟读""错题本"三个入口
- **AND** "拍照讲题"入口 SHALL 处于选中状态
- **AND** 主内容区 SHALL 显示"拍照讲题"的功能页面

#### Scenario: 切换功能入口

- **GIVEN** 主界面已展示三个功能入口
- **WHEN** 用户点击"口语跟读"入口
- **THEN** 主内容区 SHALL 切换为"口语跟读"的说明性占位内容
- **AND** 选中状态 SHALL 转移到"口语跟读"入口

#### Scenario: 占位内容说明功能尚未开放

- **GIVEN** 尚在开发中的功能入口（口语跟读、错题本）处于选中状态
- **WHEN** 用户查看主内容区
- **THEN** 该入口的占位内容 SHALL 说明对应功能尚在开发中
- **AND** 占位内容 MUST NOT 出现可点击但无响应的操作控件
