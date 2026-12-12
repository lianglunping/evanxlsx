\name{import_export}
\encoding{UTF-8}
\alias{import}
\alias{export}
\title{Import and Export Common Table Files}
\usage{
import(file, sheet = 1, sep = NULL, text_cols = NULL, na = "",
       cols = NULL, types = NULL, comment = "", lazy = FALSE, ...,
       protect_ids = FALSE, combine = FALSE, id = NULL,
       engine = "auto", quiet = FALSE)
export(x, file, sheet = "Sheet1", sep = NULL, overwrite = FALSE,
       collect = FALSE, na = "", ...)
}
\arguments{
\item{file}{One or more local XLSX, TXT, TSV, CSV or Parquet paths for import, one path for export. Text paths may end in .gz. File names or explicit vector names identify sources.}
\item{x}{One table, or a named list for XLSX. Supported backend queries require collect=TRUE on export.}
\item{sheet}{XLSX sheet name or index on import. For a single workbook, use a vector to select several sheets or NULL for all sheets. Use one sheet per file for multiple workbooks. A single exported table uses this name. A named list supplies sheet names.}
\item{sep}{Text delimiter, default comma for CSV and tab for TXT/TSV.}
\item{text_cols}{Character vector of columns to keep as text, before inference; shorthand for types.}
\item{na}{Text values treated as missing on import, or a single missing marker on text export. Default empty string. Parquet uses native nulls and rejects this text setting.}
\item{cols}{Character vector of column names or positive positions, in desired output order; default all. XLSX reads before subsetting, not a sparse scanner.}
\item{types}{Named character vector: character, double (alias numeric), integer, logical or date. ISO dates for text input. Applies to retained columns. Legacy numeric openxlsx2 type codes still work for XLSX. Inference is not lossless for arbitrary IDs: declare those character. Parquet floating-to-integer casts are refused until explicitly handled upstream.}
\item{protect_ids}{Opt in to treating columns named id or code, those ending in these words after a space, dot, hyphen or underscore (case insensitive), or ending in the Chinese suffix \enc{编号}{bianhao} as text. Explicit named types take precedence. This cannot reconstruct digits lost before import.}
\item{combine}{By default multiple inputs give a named list. Set TRUE to stack in input order. A column name, order or type mismatch then raises an error.}
\item{id}{Optional new source column name with combine = TRUE. Values are input names or basenames for files, worksheet names for multi-sheet selections. Labels must be unique.}
\item{comment}{Literal prefix of text comment records, e.g. \code{"#"}. Empty disables comments. Uses the optional Polars scanner for prefix-only semantics, not readr's inline-comment truncation. Quoted content is parsed by the backend, not filtered by an R line loop.}
\item{lazy}{TRUE returns a native Polars LazyFrame for text/Parquet. Schema lookup can read headers or sample records. XLSX rejects TRUE. FALSE returns a tibble. Use \code{"auto"} to opt in to choosing between these two results for the whole batch.}
\item{engine}{One of \code{"auto"}, \code{"readr"}, \code{"vroom"}, \code{"polars"} or \code{"openxlsx2"}. Explicit readr and vroom require ordinary text and lazy = FALSE. Polars supports text and Parquet. Only openxlsx2 reads XLSX.}
\item{quiet}{Suppress messages about the chosen reader and result type. Errors and warnings still apply.}
\item{overwrite}{FALSE by default; TRUE backs up and replaces a whole file, not a single worksheet.}
\item{collect}{Explicit permission to execute a backend query during export. Parquet uses sink_parquet rather than converting the full query result to R. Text/Excel output still materializes.}
\item{...}{Named backend options: wb_to_df for XLSX import, read_delim or vroom for ordinary text, scan_csv for Polars text, scan_parquet for Parquet; write_xlsx, write_delim or sink_parquet on export. Unsupported options error. Prefer common arguments above; do not mix types with backend schema options.}
}
\value{import returns a tibble or a native Polars LazyFrame. With lazy = "auto", test the result with \code{inherits(x, "polars_lazy_frame")} before previewing. Multiple files, multiple worksheets or sheet=NULL yield a named list unless combine=TRUE. export invisibly returns the output path.}
\description{Two entry points for everyday file I/O with explicit advanced options and no runtime software installation.}
\details{
Ordinary text uses readr below \code{getOption("evanxlsx.vroom_mb", 100)}
decimal MB and vroom from that size. The default lazy = FALSE keeps an eager
table result even for very large inputs. Vroom can defer character parsing.
Keep the source stable until all values have been read.

With lazy = "auto", an estimated batch size at or above
\code{getOption("evanxlsx.lazy_mb", 5000)} MB requests a Polars scan.
Available memory reported by optional ps may lower that threshold. Divide
available MB by four, by the factor 0.6 + 0.4 times the estimated retained
column fraction, and by two for stacking multiple inputs. Without a memory
estimate the threshold is at most 1000 MB. Sizes are summed. Gzip uses
the larger of four times disk size and the final gzip size field. Parquet
uses four times disk size. These estimates can be inaccurate. XLSX alone
always stays eager with lazy = "auto". Import stops if a required scan
is unavailable. Preview a scan with \code{x$head(5)$collect()}.

Lazy text, prefix comments and Parquet require optional
polars >=1.16.0,<2.0.0. Important types should be explicit because inference differs
by backend. Parse errors are errors, possibly deferred until lazy execution.
Parquet has stored schemas and nulls: sep/comment/na do not apply. Lazy native types
are preserved. Eager Parquet conversion uses the existing exact-text policy for
wide integers, Decimal and high-precision temporal columns. Empty strings and empty
Excel cells can collapse together on readback; do not infer lossless R-type round trips.

New import options are appended after the old positional arguments. Existing
readr col_types and XLSX numeric types remain available; contradictory declarations
are errors. Names are selected literally, without interpreting wildcard-like names.
For gzip text, use .csv.gz, .tsv.gz or .txt.gz. A lazy gzip scan may
still decompress considerable input. A lazy batch creates one scan per file.
All inputs share the same import options. Explicitly specify types when a
column is empty in one input or inference differs across files.
XLSX parses declared dates from native dates, Excel serial days or ISO text.
For named types, invalid conversions identify the column and data row.

Excel formatting and file backup/recovery remain unchanged. The Parquet writer
uses a temporary file and the same best-effort single-writer final-copy protection.
Native sinks do not bound memory for all query operators and do not provide a
concurrent-writer lock. Files used by lazy queries must remain available/stable
until execution. Only local file paths are supported.
}
\examples{
x <- data.frame(id = c("001", "002"), value = c(1, NA))
f <- tempfile(fileext = ".csv")
export(x, f)
import(f, cols = c("id", "value"), types = c(id = "character"))
unlink(f)
}
