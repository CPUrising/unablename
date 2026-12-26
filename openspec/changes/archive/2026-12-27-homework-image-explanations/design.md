# Design

## Decisions

PDF 在本地逐大题渲染并人工核对，两道跨页题合并。仅模拟器调试版读取应用 Documents 中明确指定的本地题包，整包校验后单事务插入 SwiftData，用包标识防止重复导入，保留题图和校对文本。题图随题目删除。试卷内容不进入应用资源或仓库。普通拍照和相册仍只持久化题干。

## Frameworks and permissions

使用 SwiftUI、SwiftData、UIKit、Vision、URLSession。沿用 NSCameraUsageDescription，不新增权限。仅点击开始讲解后发送文字及可选压缩题图，去除照片元数据，提醒用户检查个人信息。

## Concurrency and fallback

@MainActor 管理状态，沿用 Task 取消与请求标识。OCR 空时允许手动填写或采用可见读图指令。图像编码或接口错误要提示，不暗中退回纯文字或编造答案。

## Assumptions

用户本次只要求笔试七道大题。默认不发送图片，用户每次打开时自行选择。按用户确认沿用当前 DeepSeek 模型、服务地址及认证。

按用户后续确认，对话改用 DeepSeek 官方 deepseek-flash，原语音转写服务独立配置凭据。真实题图测试只使用已授权的笔试题。
