# M-06D 模拟器验证

在独立的 iPhone 16 模拟器测试应用中导入合成英文 M06D-Modes.wav，使用同一段无标点识别文字请求 DeepSeek。

- 默认按整句拆。选择短语后取消，仍为一段。再次打开默认整句。
- 按整句拆保留 When I was six years old I saw a magnificent picture in a book，显示 0 至 4.1 秒。
- 按短语拆得到 When I was six years old 和 I saw a magnificent picture in a book，显示 0 至 1.5 秒和 1.5 至 4.1 秒。两段均要求试听，从第二段撤销后恢复一段。
- 分段时间按界面显示记录。未验证真机或听感。单次模型结果不保证其余文本均能正确断句。

XcodeGen、构建、严格规范校验、54 组 297 项测试及上述界面流程通过。
