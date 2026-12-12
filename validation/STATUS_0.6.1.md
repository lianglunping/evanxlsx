# evanxlsx 0.6.1 本地验收

本版从 0.6.0（`8ecef54`）增加了 [常用函数](../README.md#table-verbs)。加载 `evanxlsx` 后，可直接调用原版 `vroom()` 和 25 个 dplyr 函数。dplyr 与 vroom 现在是必需依赖。时间序列滤波请使用 `stats::filter()`。

## 单包加载和延迟处理

- 0.6.0 的新增测试首先复现了 `mutate` 未导出、`vroom` 找不到的问题。0.6.1 逐一核对 26 个函数与来源包的函数对象相同。
- 在全新 R 会话中只执行 `library(evanxlsx)`，直接使用 vroom、筛选、计算、选列、排序、分组和汇总。检查调用前后的 `search()`，均未附加 dplyr、vroom、polars 或 tidypolars。
- 用 4 条合成记录分别测试普通表和 gzip 延迟查询。筛选与排序后样本依次为 0003、0002、0001，均值为 7、5、3。按组汇总后 A 组 2 份样本，均值 4，B 组 1 份样本，均值 7。
- 关闭 tidypolars 回退到 R 的选项后，筛选和汇总的结果都保持为 LazyFrame。暂时移走合成源文件后 `collect()` 按预期报错，复原后成功取回 tibble。另测 `collect(q, int64 = "character")` 保留两个末位不同的 18 位编号。
- 在没有安装 tidypolars 的测试库组合中，普通 R 表的 dplyr 流程和原生 Polars 查询均正常。要在延迟对象上用 dplyr 语法，需要兼容的 tidypolars，具体表达式受其支持范围限制。

## 复验范围

2026-12-12，macOS ARM，R 4.6.1，dplyr 1.2.1，vroom 1.7.1，readr 2.2.0，polars 1.16.0，tidypolars 0.19.0。用独立库安装源码和 R 构建的安装包，未修改日常 R 库。

| 命令 | 结果 |
|---|---|
| `Rscript --vanilla tools/check.R` | R CMD check --no-manual 为 OK，核心断言 568 项通过 |
| `Rscript --vanilla tools/readme_check.R` | 18 个代码块通过，执行时只附加 evanxlsx |
| `Rscript --vanilla tools/data_check.R` | 417 项通过 |
| `Rscript --vanilla tools/integration_check.R` | 287 项通过 |
| `Rscript --vanilla tools/integration_check.R --large` | 45 项通过，包括百万行压缩文本 |
| `Rscript --vanilla tools/tidy_smoke.R` | 10 组通过 |

运行后五项之前，先在独立库安装第一项生成的 evanxlsx_0.6.1.tar.gz 并确保该库优先。所有断言均无失败、警告或跳过。安装包中的 R 文件、NAMESPACE、帮助文件、NEWS 和中文 README 与受测源码逐字节一致。安装包 SHA-256 为 `282ed685e02bfedd558b3260acf3824ef9c57297c0b3cc00cbd520f8ac453dd2`。

本次更新了最小依赖检查和 GitHub Actions 的安装清单。未在远端、Windows、Linux 或最低 R 版本上复验，未发布到 GitHub。
