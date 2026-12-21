# evanxlsx

读入用 `import()`，输出用 `export()`。支持 Excel、CSV、TSV、TXT、gzip 压缩文本和 Parquet，格式由扩展名决定。

[自动选择读取方式](#auto-import) · [常用函数](#table-verbs) · [拆列与长宽转换](#reshape) · [大文件从读取到导出](#lazy-guide) · [批量读取](#batch-guide) · [更新记录](NEWS.md)

## 1、包的安装

```r
install.packages("remotes")
remotes::install_github("lianglunping/evanxlsx", dependencies = NA, upgrade = "never")
library(evanxlsx)
```

上面的命令安装 GitHub 默认分支。请用 `packageVersion("evanxlsx")` 确认版本。批量导入和 gzip 读写从 0.6.0 开始支持，下列 33 个常用函数从 0.6.2 起全部可用。**自动选择读取方式需要 0.7.0 或以上**。如果默认分支尚未更新，请先装好 DESCRIPTION 中的必需依赖，再用 `install.packages("evanxlsx_0.7.0.tar.gz", repos = NULL, type = "source")` 安装手头的源码包。

普通 Excel 和文本读写无需 Polars。延迟读取、行首注释和 Parquet 需要 Polars，当前支持 1.16.0 至 2.0.0 之前的版本。本包统计函数还用到 rlang 和 tidyselect。下面的大文件示例用原生 Polars 和本包函数即可运行。普通表的常用函数依赖 dplyr、tidyr、stringr 和 vroom，安装本包时请同时安装这些必需依赖。若要对 Polars 查询使用 Tidy 语法，还需安装 tidypolars。

<a id="install-polars"></a>

**需要延迟读取时，在新的 R 会话中安装以下已验证的组合。** 请用 R 4.3 及以上版本。Polars 2.x 超出了本版的支持范围。下面固定使用 [R-multiverse 的历史版本](https://r-multiverse.org/production.html) 和 tidypolars 0.19.0。若其他项目依赖 Polars 2.x，请在独立的 R 包库中安装。源码安装需要本机编译工具，Windows 需要与 R 版本匹配的 Rtools。

```r
options(timeout = max(600, getOption("timeout")))
install.packages(c("remotes", "rlang", "tidyselect", "dplyr", "tidyr", "ps"))
# S7 1.x 与 rlang 同时导出 :=，使用已验证的 S7 版本可避免加载提醒
install.packages("https://cran.r-project.org/src/contrib/Archive/S7/S7_0.2.2.tar.gz",
                 repos = NULL, type = "source")
Sys.setenv(NOT_CRAN = "true")
install.packages("polars", repos = "https://production.r-multiverse.org/2026-09-15",
                 dependencies = FALSE,
                 type = if (.Platform$OS.type == "windows") "binary" else "source")
stopifnot(packageVersion("polars") == "1.16.0")
remotes::install_github("etiennebacher/tidypolars@e79dda50194dfd00a43d66afedd57072cab2ef54",
                        upgrade = "never", dependencies = FALSE)
stopifnot(packageVersion("tidypolars") == "0.19.0")
```

不在函数运行中安装软件。`?import`、`?export` 查看完整参数；同名函数冲突时用 `evanxlsx::import()`。

<a id="table-verbs"></a>

### 只加载 evanxlsx 就能用的常用函数

运行 `library(evanxlsx)` 后可以直接使用下列 33 个常用函数。它们沿用原包的参数和返回值，输入 `?table_verbs` 可查看说明。

| 用途 | 可直接调用的函数 |
|---|---|
| 读取分隔文本 | `vroom()` |
| 长宽转换、拆列 | `pivot_longer()`、`pivot_wider()`、`separate()` |
| 缺失值处理 | `drop_na()`、`replace_na()` |
| 字符串匹配和替换 | `str_detect()`、`str_replace_all()` |
| 筛选、选列和排序 | `filter()`、`select()`、`rename()`、`arrange()`、`desc()`、`distinct()` |
| 计算和条件赋值 | `mutate()`、`across()`、`if_else()`、`case_when()`、`na_if()`、`coalesce()` |
| 按名称选列 | `all_of()`、`starts_with()` |
| 分组和统计 | `group_by()`、`ungroup()`、`summarise()`、`summarize()`、`count()`、`n()` |
| 合并和取回结果 | `left_join()`、`inner_join()`、`bind_rows()`、`pull()`、`collect()` |

下面用 4 份样本演示。每份样本有两次同单位的测量，先筛掉缺少第二次测量的样本，再计算平均值并降序排列。整段可以独立运行。

<!-- example: direct_verbs -->
```r
library(evanxlsx)

quick_file <- tempfile(fileext = ".tsv")
export(data.frame(
  Sample_ID = c("0001", "0002", "0003", "0004"),
  treatment = c("A", "A", "B", "B"),
  rep1 = c(2, 4, 6, 8),
  rep2 = c(4, 6, 8, NA)
), quick_file)

raw_table <- vroom(quick_file, delim = "\t", col_types = "ccdd",
                   na = "", show_col_types = FALSE)

score_samples <- function(x) {
  x |>
    filter(!is.na(rep2)) |>
    mutate(avg = (rep1 + rep2) / 2) |>
    select(Sample_ID, treatment, avg) |>
    arrange(desc(avg))
}

scores <- score_samples(raw_table)
print(scores)
```

预期依次得到 0003、0002、0001，均值分别为 7、5、3。`col_types = "ccdd"` 按顺序指定两列字符和两列双精度数，能保住编号的前导零。列顺序经常变化时，可以改用 `import(quick_file, text_cols = "Sample_ID")` 按列名指定。

- `vroom()` 适合已有 vroom 参数的分隔文本脚本，沿用它自己的缺失值规则。在这个示例中显式指定 `na = ""`。直接调用时不会经过 `import()` 的编号保护、严格解析检查和批量合并检查。
- `import()` 可按扩展名读取多种格式。当前测试的 readr 第二版读取器内部也调用 vroom。vroom 的按需解析与 Polars 的延迟查询用途不同，想把筛选和计算留在文件查询里时，用 `import(..., lazy = TRUE)`。
- 默认的 `filter()` 现在用于筛选数据。做时间序列滤波请写 `stats::filter()`。其他包若提供同名函数，可明确写 `evanxlsx::select()` 或 `evanxlsx::filter()`。

<a id="reshape"></a>

### 整理样本编号，转换宽表和长表

下面 3 份样本各测量两次。原表每份样本占一行，重复测量分放在 `rep1` 和 `rep2` 两列。做统计时可以把它们转成长表，让每次测量占一行。示例可独立运行。

<!-- example: reshape -->
```r
library(evanxlsx)
sample_wide <- data.frame(
  label = c("A-001", "A_002", "B-003"),
  note = c("ok", NA, "ok"),
  rep1 = c(2, 4, 6),
  rep2 = c(4, NA, 8)
)

# 先检查编号格式，发现异常就停下来核对
valid <- str_detect(sample_wide$label, "^[AB][_-][0-9]{3}$")
stopifnot(all(valid))

prepared <- sample_wide |>
  mutate(label = str_replace_all(label, "-", "_")) |>
  separate(label, into = c("batch", "Sample_ID"), sep = "_") |>
  replace_na(list(note = "unrecorded"))

sample_long <- prepared |>
  pivot_longer(c(rep1, rep2), names_to = "replicate", values_to = "value")
observed <- drop_na(sample_long, value)

# 确认每份样本的每次测量只有一条记录，再转回宽表
stopifnot(!anyDuplicated(sample_long[c("batch", "Sample_ID", "replicate")]))
restored <- sample_long |>
  pivot_wider(names_from = replicate, values_from = value)
print(restored)
```

`str_detect()` 在这里检查批次、连接符和三位编号，`str_replace_all()` 统一连接符。正则表达式中的 `[AB]` 和 `{3}` 是本例的编号规则。拆列后 `Sample_ID` 仍是字符，保留 `001` 的前导零。

`replace_na()` 只补注释。长表有 6 行，`observed` 保留 5 个有效测量值。转回宽表用的是保留全部记录的 `sample_long`，所以 002 的第二次测量仍为 `NA`。如果同一份样本的同一次测量有多条记录，先核对重复原因或增加区分列。

## 2、数据读取

<a id="auto-import"></a>

### 按文件大小和可用内存选择读取方式

**后面要直接操作 R 表格，沿用 `import(file)`。文件大小经常变化，希望超大文件先筛选再读回 R，用 `import(file, lazy = "auto")`。** 已经确定只要少量行或分组统计时，可以直接用 `lazy = TRUE`。

| 单文件调用 | 普通 CSV、TSV、TXT（含 gzip） | 拿到结果后 |
|---|---|---|
| `import(file)` | 估算小于 100 MB 用 readr，达到 100 MB 用 vroom | 始终是 tibble，可直接用 `mutate()` 等函数。超大文件仍可能耗尽内存 |
| `import(file, lazy = "auto")` | 达到延迟阈值用 Polars，否则按上行选择 | 可能是 tibble 或 LazyFrame，先看提示或检查类型 |
| `import(file, lazy = TRUE)` | 无论大小，直接构造 Polars 延迟查询 | 先选列、筛行或汇总，最后取回小结果或写出 Parquet |

下面的代码可以独立运行。换成自己的文件时，修改 `sample_file` 和列名即可。示例对两种返回值都只取前 5 行，编号 `001` 的前导零会保留。

<!-- example: auto_read -->
```r
library(evanxlsx)
sample_file <- tempfile(fileext = ".tsv")
export(data.frame(Sample_ID = sprintf("%03d", 1:8), value = 11:18), sample_file)

read_preview <- function(x) {
  if (inherits(x, "polars_lazy_frame")) {
    as.data.frame(x$head(5)$collect())
  } else {
    as.data.frame(head(x, 5))
  }
}
auto_table <- import(sample_file, lazy = "auto", protect_ids = TRUE,
                     cols = c("Sample_ID", "value"), types = c(value = "integer"))
auto_preview <- read_preview(auto_table)
print(auto_preview)
```

对于 LazyFrame，`x$head(5)$collect()` 先把结果限制到 5 行。写成 `head(x$collect(), 5)` 会先执行完整查询，可能把所有行读进内存。需要保留大量明细时，可用 `export(x, "detail.parquet", collect = TRUE)` 直接写盘。详见[从延迟查询到统计和导出](#lazy-guide)。

#### 自动判断的依据

- 文件大小用十进制 MB（1 MB = 1,000,000 字节）。普通文本按实际大小计算。gzip 取压缩大小的 4 倍与文件尾记录的解压大小中较大者。文件尾只记录最后一个压缩成员的大小，达到 4 GiB 会回绕。Parquet 暂按文件大小的 4 倍估算。压缩率高时仍可能低估，已知很大的压缩文件建议直接用 `lazy = TRUE`。
- `lazy = "auto"` 时，默认最迟在估算总量达到 5,000 MB 时改用 Polars。若可选包 ps 能取得系统可用内存，读全表时还会在总量达到可用内存的四分之一时提前切换。例如可用内存 8,000 MB 时，读一个 2,000 MB 的普通 TSV 就会用延迟查询。读不到可用内存时，延迟阈值最多为 1,000 MB。
- 同批文件按估算大小相加，一次决定是否延迟。多个输入用 `combine = TRUE` 合并时，内存预算再减半。指定 `cols` 时，程序最多检查每个文本文件开头 64 KiB 的简单表头。按文件估算大小加权计算保留列的比例 `p`，内存对应的阈值为 `可用内存 MB / (4 × (0.6 + 0.4 × p) × 合并系数)`，合并系数为 2 或 1。带引号的表头、行首注释、额外读取参数或无法判断列数时按全列计算。最终取内存阈值与大小上限中较小的一个。
- 这些阈值用于选择读取方式，无法保证峰值内存或速度。只选几列仍要解析文本，排序、连接和分组也可能占用大量内存。[本机对照测试](validation/STATUS_0.7.0.md)给出了 10 MB 到 10 GB 的实测结果。

#### 复现同一种读法

同一个文件在不同机器上可能走不同的路径。下面接着上例，分别固定两种文本读取器，并在一个局部代码块中演示如何把自动延迟的上限调低。上限在退出代码块后恢复。

<!-- example: fixed_readers -->
```r
fixed_readr <- import(sample_file, engine = "readr", protect_ids = TRUE)
fixed_vroom <- import(sample_file, engine = "vroom", protect_ids = TRUE, quiet = TRUE)
lazy_preview <- local({
  old <- options(evanxlsx.lazy_mb = 0)
  on.exit(options(old))
  q <- import(sample_file, lazy = "auto", protect_ids = TRUE,
              types = c(value = "integer"))
  stopifnot(inherits(q, "polars_lazy_frame"))
  read_preview(q)
})
stopifnot(identical(auto_preview, lazy_preview))
```

- 例中的 0 只为用小表演示延迟分支，需要安装 Polars。平时可在脚本中设 `options(evanxlsx.vroom_mb = 100, evanxlsx.lazy_mb = 5000)` 调整两个大小界限。`quiet = TRUE` 关闭选择提示，解析错误仍会报告。
- readr 第二版内部也使用 vroom。本包直接用 vroom 时通常按需解析字符列，数值等列在导入时检查。若进程自定义了 `VROOM_USE_ALTREP_*`，本包会立即解析各列以保留错误检查。按需解析期间和延迟查询执行完之前，都要保持源文件可用且内容不变。需覆盖源文件时，先把结果写到新路径。
- 要稳定复现实验，用 `types` 指定重要列，编号用 `protect_ids = TRUE` 或 `text_cols`。固定 readr 或 vroom 时保留 `lazy = FALSE`。读取器专用参数如 `n_max` 不会自动翻译成 Polars 参数。
- Excel 只能用 openxlsx2，`lazy = "auto"` 仍读成普通表，`lazy = TRUE` 会报错。Parquet 和设置了 `comment` 的文本始终用 Polars。若批次需要延迟查询，请将 Excel 分开读取。需要 Polars 但未安装时会报错，避免意外将整表载入 R。

### 普通读取：直接得到 tibble

<!-- example: read -->
```r
df <- import("data.xlsx", sheet = "var")
df1 <- import("data.xlsx", sheet = "id83")
df_csv <- import("data.csv")
df_tsv <- import("data.tsv")
df_txt <- import("data.txt")
df_parquet <- import("data.parquet")
```

CSV 默认逗号，TSV/TXT 默认制表符；其他分隔符用 `sep = ";"`。XLSX 可按 `sheet = "var"` 或 `sheet = 1` 读取。

### 只读取指定列、固定列类型、跳过注释行

<!-- example: select_types -->
```r
picked <- import("data.tsv",
  cols = c("Sample_ID", "rep1"),
  types = c(Sample_ID = "character", rep1 = "double"))

annotated <- import("annotated.tsv", comment = "#",
  cols = c("Sample_ID", "rep1"),
  types = c(Sample_ID = "character", rep1 = "double"))
```

| 参数 | 常用写法 | 含义 |
|---|---|---|
| `cols` | `c("Sample_ID", "rep1")` 或 `c(1, 3)` | 按名称或从 1 开始的位置选列，保持指定顺序，不允许重复 |
| `types` | `c(Sample_ID="character", rep1="double")` | 指定数据类型：character、double/numeric、integer、logical、date（ISO日期） |
| `protect_ids` | `TRUE` | 按列名保护编号，显式指定的类型优先，默认关闭 |
| `text_cols` | `"Sample_ID"` | 保留旧版便捷写法，等价于将指定列设为 character |
| `comment` | `"#"` | 只跳过行首以此字面前缀开头的注释记录；字段内部的 `gene#tag` 不截断，引用字段中的换行不自行拆分 |
| `na` | `c("", "NA")` | 只有明确列出的文本才当缺失；默认只有空白，文本 `"NA"` 默认保留 |
| `lazy` | `FALSE`、`"auto"`、`TRUE` | 默认返回普通表，自动判断，或固定返回 Polars LazyFrame |
| `engine` | `"auto"`、`"readr"`、`"vroom"`、`"polars"`、`"openxlsx2"` | 指定读取器，默认自动选择。显式指定 Polars 时仍由 lazy 决定是否立即取回结果 |
| `quiet` | `TRUE` | 关闭读取方式提示 |

开启 `protect_ids = TRUE` 后，`id`、`code`、以空格、点、短横线或下划线分隔并以 ID 或 code 结尾的列（不区分大小写），以及以“编号”结尾的列按文本读取。其他命名请用 `text_cols`。Excel 中已经丢失的数字和仅靠显示格式补出的前导零无法还原。Excel 的命名类型转换遇到非法值会报告列名、数据行号（首条数据为 1）和原值。

`types` 决定读入后的数据类型。Excel 的小数位显示由单元格格式控制。读取器会推断未指定的列，全缺失列的推断结果可能随格式而变。只对选中的列设置 `types` 或 `text_cols`。

### 单个大文件的读法

<!-- example: single_lazy -->
```r
q_base <- import("data.parquet", lazy = TRUE,
  cols = c("treatment", "rep1", "rep2"))
q_csv <- import("data.csv", lazy = TRUE,
  types = c(Sample_ID = "character", rep1 = "double", rep2 = "double"))
```

<a id="batch-guide"></a>

### 多工作表、批量读取和压缩文件

<!-- example: batch -->
```r
sheets <- import("data.xlsx", sheet = NULL)
variants <- sheets[["var"]]
selected <- import("data.xlsx", sheet = c("id83", "var"))

export(df, "part_a.tsv.gz")
export(df, "part_b.tsv.gz")
files <- c(A = "part_a.tsv.gz", B = "part_b.tsv.gz")
parts <- import(files, protect_ids = TRUE)
joined <- import(files, combine = TRUE, id = "batch", protect_ids = TRUE)
```

- 读单张表用 `sheet = "var"` 或 `sheet = 1`，直接得到 tibble。选多张表用名称或位置向量，读全部用 `sheet = NULL`。返回的列表按指定顺序排列，只有一张表时用 `NULL` 也会得到列表。`sheet = "all"` 专指名为 all 的工作表。
- 多个路径默认得到命名列表，`parts[["A"]]` 取第一批。示例为演示来源列将同一张表写了两份，实际分析请换成不同批次的文件。路径没有命名时使用文件名，遇到同名文件请像示例一样指定不同标签。多个 Excel 文件每个只选同一张工作表。
- `combine = TRUE` 按输入顺序纵向合并。列名、顺序和类型必须一致，需要时用 `cols` 排好顺序、用 `types` 统一类型。`id` 指定新增来源列的名称，不能覆盖已有列。合并同一工作簿的多张表时，来源是工作表名。不同结构的表留在列表里分别处理。
- `.csv.gz`、`.tsv.gz`、`.txt.gz` 可以直接读写。gzip 节省磁盘空间，按列筛选时仍可能需要解压大量数据。经常重复分析的明细建议先存为 Parquet。

<a id="lazy-guide"></a>

### 大文件读进来以后怎么做（lazy = TRUE）

**先把筛选和计算写进查询，最后只把需要查看的小表取回 R。** `lazy = TRUE` 返回 Polars 的 LazyFrame，它保存读取哪个文件、选哪些列和如何计算。此时还没有一张可以直接用 `df[1:10, ]` 取值的 R 表。

| 想做什么 | 对查询 `q` 的操作 | 什么时候读数据 |
|---|---|---|
| 查列名、类型和计算步骤 | `q$collect_schema()`、`q$explain()` | 可能读取文件头、元数据或部分记录 |
| 预览 5 行 | `q$head(5)$collect()` | 执行预览，最多返回 5 行 |
| 筛选、增加列、按组统计 | `q$filter(...)`、`mutate_row_stats()`、`summarise_numeric()` | 继续构造查询 |
| 只看行数 | `q$select(pl$len())$collect()` | 执行计数，只返回一个值，可能扫描全表 |
| 把小结果转成 R 表 | `as.data.frame(q$collect())` | 执行并把整个查询结果放进内存 |
| 保存大量明细 | `export(q, "detail.parquet", collect = TRUE)` | 直接由 Polars 写出，省去转换为整张 R 表的步骤 |

#### 第一步　准备能直接运行的例子

以下代码块按顺序运行。用两个压缩文件模拟六份样本，每份有两次同单位的测量。`keep` 表示该记录是否通过前期检查。目标是保留通过检查且两次测量均有效的样本，先求每份样本的均值，再比较处理组。临时目录中的示例文件仅供练习，正式结果请选择长期保存的目录。

<!-- example: lazy_setup -->
```r
library(evanxlsx)
pl <- polars::pl
folder <- tempfile("lazy_example_")
dir.create(folder)
paths <- c(first = file.path(folder, "first.tsv.gz"),
           second = file.path(folder, "second.tsv.gz"))

samples <- data.frame(
  Sample_ID = sprintf("%04d", 1:6),
  treatment = rep(c("A", "B"), each = 3),
  keep = c(TRUE, TRUE, FALSE, TRUE, TRUE, TRUE),
  rep1 = c(2, 4, 100, 6, 8, NA),
  rep2 = c(4, NA, 102, 8, 10, NA)
)
first <- samples[1:3, ]
second <- samples[4:6, ]
rownames(first) <- rownames(second) <- NULL
export(first, paths[[1]])
export(second, paths[[2]])
```

#### 第二步　指定列和类型，确认读到的内容

<!-- example: lazy -->
```r
q <- import(paths, lazy = TRUE, combine = TRUE, id = "batch",
            cols = c("Sample_ID", "treatment", "keep", "rep1", "rep2"),
            types = c(Sample_ID = "character", treatment = "character",
                      keep = "logical", rep1 = "double", rep2 = "double"))
q$collect_schema()
preview <- as.data.frame(q$head(3)$collect())
print(preview)
```

换成自己的文件时，单个路径也可以直接传给 `import()`。如果只需要一份文件，可以去掉 `combine` 和 `id`，后续选列也去掉 `batch`。多个文件若省略 `combine = TRUE`，则每个列表元素都是独立查询。先用 `parts_lazy <- import(paths, lazy = TRUE, protect_ids = TRUE)`，再用 `parts_lazy[["first"]]$head(3)$collect()` 查看第一批。

预览里应能看到 `0001`、`0002`、`0003`。样本编号明确为字符，两次测量明确为双精度数。否则某批次可能被推断为 Int64，或整列缺失时被推断为文本。统计函数要求普通数值列，直接把长编号当测量值转成 double 会丢失精度。

#### 第三步　筛选有效样本，计算每行均值

<!-- example: lazy_filter -->
```r
eligible <- q$filter(pl$col("keep"))
scored <- mutate_row_stats(eligible, c(rep1, rep2))
detail <- scored$filter(
  (pl$col("row_n") == 2L) & pl$col("row_mean")$is_finite()
)$select("Sample_ID", "treatment", "batch", "row_n", "row_mean")

cat(eligible$explain(), "\n")
n_kept <- as.data.frame(detail$select(pl$len()$alias("n"))$collect())
print(n_kept)
```

`row_n` 统计每行有限的测量值个数，`row_mean` 是这行测量值的均值。样本 0003 未通过检查，0002 只有一次测量，0006 两次均缺失。按本例的纳入条件，6 份样本中保留 3 份，均值依次为 3、7、9。实际分析请按实验设计确定至少需要几次有效测量。

`explain()` 用来查看选列、筛选、计算的执行计划。预览和计数各自会执行查询。只想导出时可以跳过这两步。

#### 第四步　把明细存为 Parquet，重新打开后按组统计

<!-- example: lazy_parquet -->
```r
detail_file <- file.path(folder, "detail.parquet")
export(detail, detail_file, collect = TRUE)
saved <- import(detail_file, lazy = TRUE)

by_treatment <- summarise_numeric(saved, row_mean, .by = treatment)
small <- as.data.frame(by_treatment$collect())
print(small[c("treatment", "row_mean__n_valid", "row_mean__mean", "row_mean__sd")])
export(small, file.path(folder, "summary.xlsx"))
print(folder)
```

这里统计的是**每组的样本均值**，每份样本贡献一个值。预期结果如下，组别顺序不影响数值。

| 处理组 | 有效样本数 | 均值 | 样本标准差 |
|---|---:|---:|---:|
| A | 1 | 3 | NA |
| B | 2 | 8 | 1.4142 |

只有一个样本的组无法估计样本标准差。写出的 Excel 还保留中位数、四分位数和缺失计数等列。若只需要汇总表，第三步后可直接对 `detail` 调用 `summarise_numeric()`，省去中间文件。

#### 哪些操作容易占满内存

- **先限制行数，再取回结果。** `q$head(5)$collect()` 只返回 5 行。`q$collect()$head(5)` 会先计算完整结果。先做全局排序、连接或分组时，即使最终只显示几行也可能消耗大量内存。
- **区分执行和转换。** `q$collect()` 得到内存中的 Polars DataFrame，`as.data.frame()` 才转为 R 表。`export(..., collect = TRUE)` 允许导出时执行查询。Parquet 可直接写盘，CSV、TSV、TXT、gzip 文本和 Excel 导出会把结果转到内存中。Excel 每张表最多容纳 1,048,575 行数据，另有一行表头。
- **重复分析时保留中间文件。** 多次 `collect()` 或导出可能重复扫描。原查询仍然依赖原文件，在最后一次执行完成前请勿修改、移动或删除它们。上例的 `saved` 只依赖新写出的 Parquet，原来的 `q` 和 `detail` 仍指向两个压缩文件。
- **检查在执行时才出现的错误。** 预览成功只说明前几行可读。后面的异常文本可能在完整统计或导出时才报错。先单独读出有问题的批次，把可疑列暂时声明为 `"character"` 来核对原值。确认缺失标记后再设置 `na`，不要把所有错误都当作缺失。
- **选对输入格式。** CSV、TSV、TXT 及其 gzip 文件和 Parquet 可延迟读取。XLSX 需要先普通读取后再转换，选列也不能保证只解压选中列。无法在内存中打开的工作簿，建议从上游直接导出文本或 Parquet。Parquet 自带类型和缺失值信息，不接受 `sep`、`comment` 或 `na`。

## 3、数据输出

<!-- example: write -->
```r
export(df, "result.xlsx", sheet = "var")
export(df, "result.csv")
export(df, "result.tsv")
export(df, "result.txt")
export(df, "result.parquet")
export(list(var = df, id83 = df1), "WES.xlsx")
```

<!-- example: style -->
```r
export(df, "styled.xlsx", font = "Arial", font_size = 12, align = "left")
```

XLSX默认统一Times New Roman、11磅、居中、NA留空、冻结首行、三线表。格式参数不适用于文本/Parquet。
所有格式默认不覆盖，`overwrite = TRUE` 才备份并替换**整个文件**，不是仅替换一个sheet。

<!-- example: query_export -->
```r
export(q_base, "query.parquet", collect = TRUE)
```

对延迟对象 `collect = TRUE` 是执行许可。Parquet直接调用Polars写入结果，不先转R表格；默认zstd压缩，可用 `compression = "snappy"`。CSV/TSV/XLSX仍需要物化结果，不承诺恒定内存。查询中的排序/连接也可能用较多内存；不要把“延迟”理解为不做磁盘读取或无限内存容量。

## 4、数据处理

下面先对普通 `import()` 得到的tibble使用Tidy；已有清洗、填充、长宽转换不再增加同名包装函数。示例的rep1/rep2/rep3是**同单位的三次重复测量**，不是混合不同量纲求行均值。

### 4.1 先清洗：缺失值、重复记录、异常值

<!-- example: clean -->
```r
clean <- df |>
  distinct() |>
  mutate(note = na_if(trimws(note), "")) |>
  replace_na(list(note = "未记录"))

complete <- clean |> drop_na(rep1, rep2, rep3)
flagged <- clean |> flag_iqr(rep1, .by = treatment)
```

`replace_na()`仅填指定注释列，不把缺失测量值填0。`drop_na()`是明确删除缺失记录，与填补不是同一操作。`flag_iqr()`只标记、不删行；`iqr_outlier = NA` 表示未判定，要结合 `iqr_reason` 查看，不能当作正常值。`distinct()`在此只去整行完全重复记录。

### 4.2 每行求均值/标准差，追加结果列

<!-- example: row_stats -->
```r
by_row <- clean |> mutate_row_stats(c(rep1, rep2, rep3))
export(by_row, "row_stats.xlsx", collect = TRUE)
```

新增 `row_n`、`row_mean`、`row_sd`，原列和原行不变。默认忽略NA/NaN；全部缺失时均值/SD为NA，只有一个有效值时SD为NA。任何Inf使该行均值/SD为NA。SD为样本标准差（n−1）；`na_rm = FALSE` 不忽略缺失；`prefix = "repeat"` 可改前缀。本函数返回Polars LazyFrame，并拒绝覆盖已有同名列。

### 4.3 每列或按组统计；把列统计广播到每一行

<!-- example: column_stats -->
```r
summary <- clean |> summarise_numeric(c(rep1, rep2, rep3), .by = treatment)
export(summary, "summary.xlsx", collect = TRUE)

with_stats <- clean |>
  mutate(rep1_mean = mean(rep1, na.rm = TRUE),
         rep1_sd = sd(rep1, na.rm = TRUE), .by = treatment)
```

第一种缩减成每组一行，包含计数/均值/中位数/SD/Q1/Q3/IQR；第二种保留原始行，在每行显示所在组的列均值/SD。这与“同一行多列求平均”不同。

### 4.4 在表尾追加均值行、标准差行

<!-- example: append_rows -->
```r
mean_row <- clean |>
  summarise(Sample_ID = "Mean", across(c(rep1, rep2, rep3), ~ mean(.x, na.rm = TRUE)))
sd_row <- clean |>
  summarise(Sample_ID = "SD", across(c(rep1, rep2, rep3), ~ sd(.x, na.rm = TRUE)))
report <- bind_rows(clean, mean_row, sd_row)
```

这是面向阅读的结果表，不再作为原始观测参加统计。汇总行未给出的treatment/note等列为NA；没有自动对字符串、ID或不同量纲混合求平均。全缺失时普通R均值可为NaN，导出按缺失处理。

### 4.5 同一段筛选代码也能处理大文件

接着第 1 节的 `quick_file` 和 `score_samples()`，把普通表换成文件查询。安装兼容的 polars 和 tidypolars 后，`import(..., lazy = TRUE)` 会加载 tidypolars 的方法。仍然只需 `library(evanxlsx)`。如果只装了 polars，仍能使用第 2 节的原生写法。

<!-- example: direct_lazy -->
```r
quick_query <- import(quick_file, lazy = TRUE, protect_ids = TRUE,
                      types = c(rep1 = "double", rep2 = "double"))
lazy_scores <- score_samples(quick_query)
group_stats <- lazy_scores |>
  group_by(treatment) |>
  summarise(n_samples = n(), avg_value = mean(avg)) |>
  ungroup() |>
  arrange(treatment)

small_stats <- collect(group_stats)
print(small_stats)
```

`lazy_scores` 和 `group_stats` 仍然是查询。最后一步只取回两行。A 组有 2 份样本，均值为 4。B 组有 1 份样本，均值为 7。

| 写法 | 适用场景 |
|---|---|
| `collect(group_stats)` | 执行查询并取得 R 的 tibble，适合已缩小的结果。带有长整型编号时可用 `collect(q, int64 = "character")` |
| `group_stats$collect()` | 执行查询并取得 Polars DataFrame |
| `export(lazy_scores, "scores.parquet", collect = TRUE)` | 将大结果直接写为 Parquet，无需先转成 R 表 |

tidypolars 只能翻译部分 dplyr 表达式。第 1 节列出的函数可用于普通 R 表，使用延迟查询时应按具体操作确认支持情况。例如，批量读取大文件建议用 `import(paths, combine = TRUE, lazy = TRUE)`。若需严格检查，下面的写法会临时关闭自动回退到 R 的选项，并将不支持的参数视为错误。代码沿用第 2 节的 `q_base`。

<!-- example: lazy_process -->
```r
lazy_summary <- local({
  old <- options(tidypolars_unknown_args = "error", tidypolars_fallback_to_r = FALSE)
  on.exit(options(old))
  q_base |>
    filter(rep1 > 0) |>
    summarise_numeric(c(rep1, rep2), .by = treatment)
})
export(lazy_summary, "lazy_summary.parquet", collect = TRUE)
```

加载 tidypolars 后，普通 tibble 仍按 R 的方式处理。延迟分析从 `import(..., lazy = TRUE)` 开始。本包的汇总和行统计将 NaN 和 null 视为缺失，其他 Tidy 函数的处理方式可能不同。对延迟输入执行 `separate_strict()` 或 `assert_unique_keys()` 时，需要显式指定 `collect = TRUE`。如果已使用 `group_by()`，请先 `ungroup()` 再用本包函数的 `.by` 分组。

### 4.6 大文件拆列与长宽转换

下面把[第 1 节的样本表](#reshape)写成压缩文件。读自己的文件时替换路径即可。此处用 `separate_strict()` 按固定字符拆列。拆分出的字段数不符合预期时会报错，避免批次或样本编号错位。

<!-- example: lazy_reshape -->
```r
shape_file <- tempfile(fileext = ".tsv.gz")
export(sample_wide, shape_file)
shape_query <- import(shape_file, lazy = TRUE,
                      types = c(label = "character", rep1 = "double", rep2 = "double"))

long_query <- shape_query |>
  mutate(label = str_replace_all(label, "-", "_")) |>
  separate_strict(label, into = c("batch", "Sample_ID"), sep = "_",
                  remove = TRUE, collect = TRUE) |>
  replace_na(list(note = "unrecorded")) |>
  pivot_longer(c(rep1, rep2), names_to = "replicate", values_to = "value")

wide_query <- long_query |>
  assert_unique_keys(c(batch, Sample_ID, replicate), collect = TRUE) |>
  pivot_wider(names_from = replicate, values_from = value) |>
  select(batch, Sample_ID, note, rep1, rep2) |>
  arrange(batch, Sample_ID)

# 本例只返回 3 行。大结果可以直接导出 Parquet
small_wide <- collect(wide_query)
```

- 两处 `collect = TRUE` 分别允许检查拆分字段数和重复键。检查会执行查询，返回值仍可继续用于延迟处理。字段数检查不验证编号是否符合正则表达式。
- tidypolars 0.19.0 的 `pivot_wider()` 会先读取 `names_from` 列的不同取值来确定新列名。这里仅生成 `rep1` 和 `rep2` 两列。如果按上万个样本编号展开，可能生成上万列，建议保留长表。不同读取方式的输出顺序可能不同，比较前可显式选列和排序。
- 普通表可以直接用 `separate()`。本机用 tidypolars 0.19.0 搭配 Polars 1.16.0 在延迟查询上调用它时，结果正确，但上游会提示 `list$to_struct()` 的旧参数已弃用。上面的严格拆列示例不使用该参数。

[English](README.en.md) · [函数参数](man) · [0.7.0 验收记录](validation/STATUS_0.7.0.md)
