# evanxlsx

One `import()` and one `export()` for XLSX, TXT, TSV, CSV and Parquet. [中文](README.md)

## 1. Installation

```r
install.packages("remotes")
remotes::install_github("lianglunping/evanxlsx", dependencies = NA, upgrade = "never")
library(evanxlsx)
```

Check `packageVersion("evanxlsx")` before using the 0.6.0 batch and gzip features. Install Polars (>= 1.16.0, < 2.0.0) separately for Parquet, native lazy queries and line-prefix comments. The optional statistics need rlang/tidyselect; compose Tidy verbs with tidypolars. No installation occurs during data operations. Use the [pinned installation commands](README.md#install-polars) in a fresh R session for Polars 1.16.0 and tidypolars 0.19.0. Polars 2.x is outside the supported range.

### Direct access to table operations in 0.6.2

After `library(evanxlsx)`, use `vroom()`, 25 dplyr functions, five tidyr functions
and two stringr functions directly. These four packages are required dependencies.
See `?table_verbs` for the full list.
Use `stats::filter()` for time series. The original vroom reader uses its own
column types and missing values. Use `import()` for identifier protection.

```r
scores <- data.frame(id = c("001", "002"), x = c(2, 4)) |>
  filter(x > 2) |>
  mutate(doubled = x * 2) |>
  select(id, doubled)
```

With compatible optional tidypolars installed, a lazy import registers
methods without attaching another package. Supported verbs stay lazy until
execution. `collect(q)` returns a tibble and `q$collect()` a Polars DataFrame.
Only collect results that fit in memory. For exact wide integer columns use
`collect(q, int64 = "character")` or declare identifiers as text at import.

### Reshape tables and clean labels

```r
x <- data.frame(label = c("A-001", "A_002"), note = c("ok", NA),
                rep1 = c(2, 4), rep2 = c(4, NA))
stopifnot(all(str_detect(x$label, "^[AB][_-][0-9]{3}$")))
long <- x |>
  mutate(label = str_replace_all(label, "-", "_")) |>
  separate(label, into = c("batch", "Sample_ID"), sep = "_") |>
  replace_na(list(note = "unrecorded")) |>
  pivot_longer(c(rep1, rep2), names_to = "replicate", values_to = "value")
observed <- drop_na(long, value)
wide <- pivot_wider(long, names_from = replicate, values_from = value)
```

The four-row long table keeps one missing measurement. Only the annotation
is filled. Use the original long table to reconstruct both rows. On lazy
inputs, tidypolars may scan distinct values to determine output columns
before a wide pivot. With tidypolars 0.19.0 and Polars 1.16.0, lazy
`separate()` can trigger an upstream deprecation warning. For a fixed
delimiter and strict field counts, see the [worked example](README.md#reshape).

## 2. Input

### Choosing a reader in 0.7.0

Check the installed version first. The GitHub default branch may predate 0.7.0.
A local source archive can be installed with
`install.packages("evanxlsx_0.7.0.tar.gz", repos = NULL, type = "source")`
after installing the required dependencies.

```r
x <- import("data.tsv", lazy = "auto", protect_ids = TRUE)
preview <- if (inherits(x, "polars_lazy_frame")) {
  as.data.frame(x$head(5)$collect())
} else {
  head(x, 5)
}
```

With the default `lazy = FALSE`, a single ordinary text input gives a tibble.
Below 100 MB the default reader is readr. From 100 MB it is vroom, usually
with deferred character parsing. Keep the source unchanged while it is in use.
Pin `engine = "readr"` or `"vroom"` with the default lazy setting to reproduce a
specific read. Use `lazy = TRUE` to plan a Polars query regardless of size.

With `lazy = "auto"`, a batch switches to Polars at an estimated 5,000 MB or
earlier if available memory is limited. The optional ps package supplies a
memory estimate. The full-table budget is one quarter of available memory,
adjusted for column selection and halved for stacking multiple inputs.
If memory is unknown, the threshold is at most 1,000 MB. These are heuristics.
Gzip uses the larger of four times its size and its final size field, which
can wrap at 4 GiB. Parquet uses four times its size. For known large or highly
compressed inputs, choose `lazy = TRUE` explicitly. Adjust the limits with
`options(evanxlsx.vroom_mb = 100, evanxlsx.lazy_mb = 5000)`.
Use `quiet = TRUE` to suppress reader messages. Choose explicit types for
identifiers and important measurements across backends.

XLSX stays eager with openxlsx2. Parquet and line-prefix comments require Polars.
If a lazy scan needs Polars and it is missing, import stops.
See the [decision rules](README.md#auto-import) and [benchmark](validation/STATUS_0.7.0.md).

### Basic input

```r
df <- import("data.xlsx", sheet = "var")
df <- import("data.csv", cols = c("Sample_ID", "rep1"),
             types = c(Sample_ID = "character", rep1 = "double"))
df <- import("data.tsv", comment = "#")
q <- import("data.parquet", lazy = TRUE)
```

Ordinary imports return tibbles; native lazy text/Parquet imports return Polars LazyFrames. XLSX rejects lazy=TRUE rather than materializing first. Types: character, double/numeric, integer, logical, date. `text_cols` remains a shortcut for identifiers. Names or positive positions select/reorder columns; XLSX selection is not a sparse-memory guarantee. `comment` uses Polars to skip prefix comment records, without truncating hashes within data fields. Automatic type inference is backend-specific: declare important types. Metadata/schema inference still reads data; lazy does not mean zero I/O. Parquet uses stored nulls and schemas, not textual separators or missing tokens.

### Batch input and identifier protection

Use `sheet = NULL` to read all worksheets as a named list, or `sheet = c("B", "A")` to select and order them. The literal name `"all"` refers to that one worksheet. A file vector also yields a list. To stack inputs, use `combine = TRUE` with matching column names, order and types. The optional `id` column records sheet names, explicit file labels or basenames. Read and write .csv.gz, .tsv.gz or .txt.gz directly.

Use `protect_ids = TRUE` to keep id and code columns as text, including separated suffixes such as Sample_ID. Explicit types take precedence. For other identifiers use `text_cols`. Numeric Excel cells cannot recover lost leading zeros. Invalid named Excel conversions report the column, data row and original value.

### Working with a large result

```r
pl <- polars::pl
q <- import(c(A = "a.tsv.gz", B = "b.tsv.gz"), lazy = TRUE,
            combine = TRUE, id = "batch",
            types = c(Sample_ID = "character", value = "double"))
q$collect_schema()
detail <- q$filter(pl$col("value")$is_finite())
preview <- as.data.frame(detail$head(5)$collect())
export(detail, "detail.parquet", collect = TRUE)
saved <- import("detail.parquet", lazy = TRUE)
stats <- summarise_numeric(saved, value, .by = batch)
small <- as.data.frame(stats$collect())
export(small, "summary.xlsx")
```

Inspect the plan with `q$explain()`. Limit rows before collecting. Files must stay available until the original query finishes. Each execution may repeat a scan. Saving a Parquet intermediate lets later queries read that file directly. Text compression, grouping, sorting and joins can still require substantial memory. See the [worked example with expected values](README.md#lazy-guide).

## 3. Output

```r
export(df, "result.xlsx", sheet = "var")
export(df, "result.tsv")
export(df, "result.csv")
export(df, "result.txt")
export(df, "result.parquet")
export(list(var = df, id83 = df1), "WES.xlsx")
export(q, "query.parquet", collect = TRUE)
```

Styled Excel defaults remain. Every format refuses overwrite unless explicitly permitted and backed up. Overwrite replaces the whole file, not one sheet. Parquet uses a native sink (default zstd), not an intermediate R frame. Query execution still costs I/O and memory; CSV/TSV/XLSX export materializes results.

## 4. Processing

Clean first using explicit `distinct()`, `replace_na()` or `drop_na()` policies; do not automatically fill missing measurements with zero. `flag_iqr()` marks without deleting observations.

```r
by_row <- df |> mutate_row_stats(c(rep1, rep2, rep3))
by_group <- df |> summarise_numeric(c(rep1, rep2, rep3), .by = treatment)
```

Row statistics append row_n, row_mean and row_sd and return a LazyFrame. Replicates must have comparable units. Null/NaN are missing; an infinity invalidates that row's mean/SD; sample SD requires two finite values. `na_rm=FALSE` propagates missingness. Prefix collisions are errors, not overwrites. For ordinary tibbles, use `mutate(mean=mean(x), .by=group)` to broadcast column statistics and `bind_rows()` with explicit summary rows for presentation. Such summary rows are not raw observations.

Use tidypolars on lazy inputs for supported filter/mutate/pivot operations, not an automatic arbitrary-R translator. See the Chinese README for fully executed cleaning, broadcasting, appended rows and lazy examples; see version-specific validation for tested limits.
