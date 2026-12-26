# Spec Delta

## REMOVED Requirements

### Requirement: App launches into three-feature navigation

**Reason**: 错题本已从"功能开发中"占位页变为真实功能页面，原需求中的"占位内容说明功能尚未开放"场景不再成立，需整体替换为三功能均已落地后的导航需求。

**Migration**: 由本文件中新增的 "App launches into three implemented features" 承接；冷启动默认选中与切换入口的场景保持一致，"占位内容说明功能尚未开放"替换为"错题本入口展示真实功能"。

## ADDED Requirements

### Requirement: App launches into three implemented features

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
- **THEN** 主内容区 SHALL 切换为"口语跟读"的功能页面
- **AND** 选中状态 SHALL 转移到"口语跟读"入口

#### Scenario: 错题本入口展示真实功能

- **GIVEN** 主界面已展示三个功能入口
- **WHEN** 用户点击"错题本"入口
- **THEN** 主内容区 SHALL 展示错题本功能页面（今日待复习、记录列表与学习报告）
- **AND** 选中状态 SHALL 转移到"错题本"入口
- **AND** 主内容区 MUST NOT 再展示"功能开发中"的占位内容
