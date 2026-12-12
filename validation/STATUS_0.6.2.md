# evanxlsx 0.6.2 本地验收

本版以 0.6.1（`cc5ad4a`）为基础，增加 5 个 tidyr 函数和 2 个 stringr 函数。使用方法见 [样本编号与长宽转换](../README.md#reshape) 和 README 第 4.6 节。普通表只需加载 evanxlsx，tidyr 和 stringr 由可选依赖改为必需依赖。

## 验收结果

2026-12-12 在 macOS ARM 和 R 4.6.1 下验收，使用 tidyr 1.3.2、stringr 1.6.0、dplyr 1.2.1、polars 1.16.0 和 tidypolars 0.19.0。输入都是模拟数据。

| 检查 | 结果 |
|---|---|
| `Rscript --vanilla tools/check.R` | R CMD check --no-manual 为 OK，581 项核心断言通过 |
| `Rscript --vanilla tools/data_check.R` | 425 项断言通过 |
| `Rscript --vanilla tools/integration_check.R` | 287 项断言通过 |
| `Rscript --vanilla tools/integration_check.R --large` | 45 项断言通过，包括百万行压缩文本 |
| `Rscript --vanilla tools/readme_check.R` | 20 个中文示例代码块全部通过，另验英文拆列和长宽转换示例 |
| `Rscript --vanilla tools/tidy_smoke.R` | 10 组操作通过，延迟拆列有一条上游弃用提醒 |

先用 0.6.1 复现 `pivot_longer()` 未导出和 `str_detect()` 找不到的问题，再核对 0.6.2 的 7 个新增函数与来源包中的函数对象相同。只附加 evanxlsx 时，支持直接使用的外部函数共有 33 个。另有本包原有的 8 个函数。

普通表测试未加载 Polars，也未安装 tidypolars 到该测试库。3 份样本、每份 2 次测量转为 6 行，去掉缺失测量后为 5 行。转回宽表时使用完整的 6 行，保留了编号 001、002、003 和 002 的缺失值，注释填充没有改变测量值。压缩文本查询经显式选列、排序后与普通表逐项一致。

## 兼容性与复现

- 在上述版本下，tidypolars 对延迟查询执行 `separate()` 会提示上游 `list$to_struct()` 的旧参数已弃用。本次直接调用核对了拆列结果，未屏蔽提醒。README 第 4.6 节使用 `separate_strict()` 显式检查固定分隔符的字段数。
- 延迟查询上的 `pivot_wider()` 需要预先获取列名的不同取值。宽表与长表的默认行列顺序可因读取方式不同而变化。
- 在独立测试库安装本版，再按表中命令复验。R 源文件、NAMESPACE、帮助文件、中文 README、NEWS 和本轮核心测试文件与打包内容逐字节一致。源码包 SHA-256 为 `0f3a76279b2362cdadec9a574f499e23df20687aac17de9bcffe39df4ca2305b`。
- 本次更新了最小依赖检查与 GitHub Actions 的安装清单。尚未运行远端、Windows、Linux 或最低 R 版本检查。未更改日常 R 库。
