# evanxlsx 0.6.0 本地验收

2026-12-12 在 macOS ARM、R 4.6.1 下验收。用 [README 的大文件示例](../README.md#lazy-guide) 练习从 gzip 文本读取、筛选、统计到导出。全部测试使用模拟数据。

本版基于 0.5.0（`ca2acf9`）。0.5.1（`706d2e9`）补充可选编号保护、Excel 类型检查和选列检查。0.6.0 加入多工作表、批量读取、按来源合并及 gzip 文本读写。两版各自通过本地 `R CMD check --no-manual`，0.5.1 通过 494 项核心断言。

## 0.6.0 检查结果

| 检查 | 实测结果 |
|---|---|
| R CMD check --no-manual | OK，534 项核心断言通过 |
| 数据处理、延迟读取和批量合并 | 409 项断言通过 |
| R、DuckDB 和 Polars 导出 | 287 项断言通过 |
| 百万行压缩文本和宽表导出 | 45 项断言通过 |
| README 用法 | 16 个标记代码块直接执行通过，另在新会话单独检查中英文大文件示例 |
| Tidy 操作 | 10 组通过 |
| 本地源码包 | 用 R CMD INSTALL 装入隔离库后运行 README 示例和 Tidy 检查 |

上述断言没有失败、警告或跳过。测试环境使用 openxlsx2 1.29、readr 2.2.0、polars 1.16.0、tidypolars 0.19.0。源码包中 R 文件、NAMESPACE、帮助文件和 README 与测试源文件逐字节一致。R 构建时会重新排版 DESCRIPTION 的依赖并补充打包信息，原有字段按字段值核对。

### 两组可复核的结果

- 两个压缩文件共 6 份样本。明细 Parquet 回读后保留 0001、0004 和 0005，各自的行均值为 3、7 和 9。Excel 回读结果中，A 组 1 份样本，均值 3，样本标准差缺失。B 组 2 份样本，均值 8，样本标准差为 √2。
- 100 万行 TSV.GZ 按 `x >= 6` 筛选，直接写出 Parquet，再延迟读取。A、B 组各 20 万行，均值分别为 8 和 7，两个样本标准差均为 √(200000/199999)。核对了首尾 18 位文本编号。本测试验证正确性，未测量峰值内存和速度。

## 复现

在具备上述依赖的全新检出目录运行。核心检查会生成源码包。后续脚本需要将这个源码包装入独立测试库，以免误用其他版本。

```sh
Rscript --vanilla tools/check.R
test_lib=$(mktemp -d)
R CMD INSTALL --library="$test_lib" validation/local-*/evanxlsx_0.6.0.tar.gz
export R_LIBS="$test_lib${R_LIBS:+:$R_LIBS}"
Rscript --vanilla tools/data_check.R
Rscript --vanilla tools/integration_check.R
Rscript --vanilla tools/integration_check.R --large
Rscript --vanilla tools/readme_check.R
Rscript --vanilla tools/tidy_smoke.R
```

最初的回归测试复现了 Excel 非法值变成缺失、文本日期解析失败及读入器对异常选列的处理差异。0.5.1 首轮打包时，旧 NEWS 标题被 R 当成无版本号的条目，改为子标题后复验通过。gzip 覆盖测试最初因行切片产生自定义行名警告，显式移除模拟表的行名后复验，保留了原来的行名提醒和测试。

本记录限于本地验收。未测试 Polars 2.x、Windows、Linux 或远端安装。XLSX 不能延迟读取。跨文件的列名、顺序和类型不一致时合并会报错。自动编号保护只覆盖约定列名，已丢失的数字不能恢复。
