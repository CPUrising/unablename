## Design

使用 Foundation Calendar 按本地自然日分组，以当日读对词数之和除以总词数之和。Swift Charts 仅绘制有有效记录的日期，横轴用 M/d，跨年补年份，按可用宽度减少标签。单日展示日期和占比。保留逐次历史入口。

## Concurrency and failure

沿用 @MainActor 视图和纯计算，不新增权限、网络或存储。排除未评分和无效词数，不为缺失日补零。

## Assumptions

按日期划分理解为每天一个点，按词数加权。单日也可查看结果。
