# app-shell Specification

## Purpose

定义应用启动后的三功能入口导航，以及应用在系统授权弹窗中展示的相机、麦克风、语音识别权限用途说明，作为后续三个 MVP 功能接入的稳定外壳。

## Requirements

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

### Requirement: Privacy usage descriptions present

应用的 Info.plist SHALL 提前声明相机、麦克风、语音识别三项权限用途文案，内容为中文且能说明用途。

#### Scenario: 三项权限用途文案齐全

- **WHEN** 检查构建产物中的 Info.plist
- **THEN** `NSCameraUsageDescription`、`NSMicrophoneUsageDescription`、`NSSpeechRecognitionUsageDescription` 三个键 SHALL 全部存在
- **AND** 每个键的值 MUST 为非空中文文案

#### Scenario: 系统授权弹窗展示应用提供的用途说明

- **GIVEN** 应用安装在 iOS 真机上
- **WHEN** 应用首次请求相机或麦克风或语音识别权限
- **THEN** 系统授权弹窗 SHALL 展示 Info.plist 中对应的中文用途文案
