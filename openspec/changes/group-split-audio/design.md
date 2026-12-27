## Frameworks

沿用 SwiftUI、SwiftData、AVFoundation 与现有共享目录，无新增权限。

## Assumptions

默认以去扩展名的文件名建目录。父目录为空表示顶层。同一父目录有同名文件夹时明确提示将复用，允许改名。查重只检查直接归属，不含子目录。单条保存位置和批量草稿独立。

## Concurrency and failure

沿用可取消音频导出，提交清单后在 @MainActor 一次写入建目录与归属。写入失败保留原选择及已生成记录，重试只写目录；只有明确选择才留在未归类。
