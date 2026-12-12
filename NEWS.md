# evanxlsx 0.7.0

- Choose readr or vroom for ordinary text by estimated batch size while
  preserving the default tibble result for a single input.
- Add opt-in `lazy = "auto"` to choose Polars scans based on size, available
  memory, column selection and batch combining. The ps package is optional.
- Allow explicit reader selection with `engine` and suppress routing messages
  with `quiet`. Preserve strict numeric parsing even with custom vroom settings.
- Add runnable preview examples and a reproducible comparison of five readers
  across six sizes and six tasks.

# evanxlsx 0.6.2

- Re-export pivot_longer(), pivot_wider(), separate(), drop_na(), replace_na(),
  str_detect() and str_replace_all(). tidyr and stringr are now required.
- Add worked examples for checking sample labels and preserving missing
  measurements when converting between wide and long tables.

# evanxlsx 0.6.1

- Re-export 25 dplyr verbs and helpers plus vroom(). Both packages are now required. Use stats::filter() for time-series filtering.
- Register optional tidypolars methods when preparing lazy imports or data helpers. No packages are attached or installed by those functions.
- Add ordinary and lazy README examples that run with just library(evanxlsx).

# evanxlsx 0.6.0

- Read selected Excel worksheets or all of them with `sheet = NULL`. A worksheet called `all` remains addressable by name.
- Read multiple local files as a named list, or stack compatible tables with `combine = TRUE` and optional source labels via `id`. Lazy stacks remain Polars queries.
- Read and write gzip-compressed CSV, TSV and TXT while retaining overwrite protection.
- Add a tested README walkthrough from lazy scans to filtered Parquet and an Excel summary.

# evanxlsx 0.5.1

- Add opt-in `protect_ids` for common identifier column names. Explicit declarations win.
- Validate named XLSX conversions, handle ISO strings and native dates and identify invalid cells.
- Reject invalid column selections consistently across readers.

# evanxlsx 0.5.0

- Keep two IO entry points; add cols, named types, prefix-only comment and lazy import options.
- Support Parquet import/export using the optional Polars backend; native lazy scans are not fake in-memory frames.
- Prefix comments intentionally use Polars semantics, not readr inline truncation. XLSX refuses lazy reads.
- Add only mutate_row_stats() for row-wise replicate means/SD; reuse existing cleaning and column-summary verbs.
- Reorganize the four-section README: missing/outlier handling first, then row/column summaries and presentation rows.
- Existing styled Excel export and statistical helpers remain unchanged; new tests cover real file scans.

# evanxlsx 0.4.0

- Introduce import()/export() for XLSX, TXT, TSV and CSV by extension.
- Reuse readr/openxlsx2, preserve sheet formatting and file backup/recovery.
- Readme has four entry sections: installation, input, output, processing.

# evanxlsx 0.3.1

- Binary rescaling for existing mean and SD calculations reduces demonstrated intermediate overflow/underflow.
- Add an installed complete workflow example, without a new public workflow API.

# evanxlsx 0.3.0

- Add optional summarise_numeric(), flag_iqr(), separate_strict(), assert_unique_keys().

# evanxlsx 0.2.1

- Fix literal temporal selection and improve rowname warnings, formatting isolation and file recovery.

## Earlier versions

Full historical release notes and validation records remain in Git history.
