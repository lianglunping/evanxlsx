test_that("one million gzip records filter to Parquet and a two-row summary", {
  path <- tempfile(fileext = ".tsv.gz")
  dest <- tempfile(fileext = ".parquet")
  # Build a bounded-size block at a time. Never construct a million-row R table.
  con <- gzfile(path, "wt")
  tryCatch({
    writeLines("Sample_ID\tgroup\tx\tunused", con)
    for (block in 0:49) {
      i <- block * 20000L + seq_len(20000L)
      writeLines(sprintf("%018d\t%s\t%d\tother", i, ifelse(i %% 2L == 0L, "B", "A"), i %% 10L), con)
    }
  }, finally = close(con))
  pl <- polars::pl
  q <- import(path, lazy = TRUE, protect_ids = TRUE,
              cols = c("Sample_ID","group","x"), types = c(x = "double"))
  detail <- q$filter(pl$col("x") >= 6)
  expect_s3_class(detail, "polars_lazy_frame")
  expect_identical(names(detail$collect_schema()), c("Sample_ID", "group", "x"))
  expect_identical(as.data.frame(detail$head(2)$collect())$Sample_ID, sprintf("%018d", 6:7))
  export(detail, dest, collect = TRUE)
  saved <- import(dest, lazy = TRUE)
  stats <- summarise_numeric(saved, x, .by = group)
  result <- as.data.frame(stats$collect())
  result <- result[order(result$group), ]
  expect_identical(result$group, c("A", "B"))
  expect_equal(result$x__n_valid, c(200000, 200000))
  expect_equal(result$x__mean, c(8, 7))
  expect_equal(result$x__sd, rep(sqrt(200000/199999), 2))
  expect_identical(as.data.frame(saved$tail(1)$collect())$Sample_ID, sprintf("%018d", 999999L))
})
