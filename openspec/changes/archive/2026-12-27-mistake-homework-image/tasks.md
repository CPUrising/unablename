# Tasks

## 1. 错题图片模型与持久化

- [x] 1.1 为 `MistakeRecord` 和讲题记录工厂增加可选 `questionImageData`，并添加工厂单测验证讲题图片写入、口语与示例记录图片保持 `nil`。
- [x] 1.2 扩展 `MistakeBookSaving`、`MistakeBookStore` 与测试替身的图片参数，新增持久容器重开测试验证带图、无图及既有无图构造路径均可读取。

## 2. 当前题目图片保存链路

- [x] 2.1 在 `saveToMistakeBook()` 中编码并传递当前 `selectedImage`，添加 ViewModel 单测验证 `includeImage` 开关不影响保存、编码失败时不写入或标记成功。
- [x] 2.2 新增拆图小题与源题删除集成测试，重开错题库验证不同小题各持对应裁剪图，且删除源题后错题图片仍可解码。

## 3. 错题详情展示

- [x] 3.1 在讲题错题详情的题干前展示可解码的自有题图，无图或解码失败时保留纯文本详情；通过工程构建确认视图分支编译无误。

## 4. 集成验证与屏测

- [x] 4.1 运行 `xcodegen generate`、通用 iOS 构建、完整模拟器测试及 `openspec validate mistake-homework-image --strict`，确认全部通过且无回归。
- [x] 4.2 请用户屏测拍照/相册题、至少两道拆图小题、关闭读图后保存、重启回看、删除源题和旧无图记录，确认题图对应正确且文本详情不回归。

## Workflow follow-up

- 用户屏测通过后归档 change，并核对主规范只保留一套一致的媒体保存边界。
