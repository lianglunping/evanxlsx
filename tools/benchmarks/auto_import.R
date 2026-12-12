# Exercise the installed package at the default thresholds on a high-memory host.
# Uses about 5.1 GB of temporary disk and synthetic data only.
suppressPackageStartupMessages(library(evanxlsx))
stopifnot(packageVersion("evanxlsx") >= "0.7.0",
          is.null(getOption("evanxlsx.vroom_mb")), is.null(getOption("evanxlsx.lazy_mb")))
idx <- seq_len(20000L)
block <- charToRaw(paste0(sprintf("%018d\t%02d\t%s\n",idx,idx %% 10L,strrep("x",477)),
                         collapse=""))
stopifnot(length(block) == 10000000L)
read_sample <- function(mb, engine) {
  path <- tempfile(pattern = paste0("sample_", mb, "_"), fileext = ".tsv")
  con <- file(path, "wb")
  tryCatch({
    writeBin(charToRaw("Sample_ID\tvalue\tannotation\n"), con)
    for (i in seq_len(mb / 10)) writeBin(block, con)
  }, finally = close(con))
  stopifnot(file.size(path) == mb * 1e6 + 27)
  note <- capture.output(
    x <- import(path, lazy = "auto", cols = c("Sample_ID", "value"),
                types = c(value = "integer"), protect_ids = TRUE),
    type = "message")
  cat(note, sep = "\n")
  stopifnot(any(grepl(paste0(engine, " -> "), note, fixed = TRUE)))
  if (engine == "polars") {
    stopifnot(inherits(x, "polars_lazy_frame"))
    pl <- polars::pl
    a <- as.data.frame(x$head(3)$collect())
    counts <- as.data.frame(x$filter(pl$col("value") == 7L)$select(pl$len()$alias("n"))$collect())
    stopifnot(counts$n == mb * 200)
  } else {
    stopifnot(inherits(x, "tbl_df"), nrow(x) == mb * 2000, sum(x$value == 7L) == mb * 200)
    a <- as.data.frame(head(x, 3))
  }
  stopifnot(identical(a$Sample_ID, sprintf("%018d",1:3)), identical(a$value,1:3))
  cat(sprintf("PASS %d MB, %d input rows, %d rows retained\n", mb, mb*2000, mb*200))
}
read_sample(10, "readr")
read_sample(100, "vroom")
read_sample(5000, "polars")
