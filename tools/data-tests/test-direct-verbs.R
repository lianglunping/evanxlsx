test_that("re-exported verbs on a gzip scan remain lazy through grouping", {
  f <- tempfile(fileext = ".tsv.gz")
  d <- data.frame(Sample_ID = c("0001", "0002", "0003", "0004"),
                  treatment = c("A", "A", "B", "B"), rep1 = c(2,4,6,8), rep2 = c(4,6,8,NA))
  export(d, f)
  old <- options(tidypolars_unknown_args = "error", tidypolars_fallback_to_r = FALSE)
  on.exit(options(old), add = TRUE)
  process <- function(x) {
    x |> filter(!is.na(rep2)) |> mutate(avg = (rep1 + rep2) / 2) |>
      select(Sample_ID, treatment, avg) |> arrange(desc(avg))
  }
  ref <- process(import(f, protect_ids = TRUE))
  q <- import(f, lazy = TRUE, protect_ids = TRUE, types = c(rep1 = "double", rep2 = "double"))
  out <- process(q)
  expect_s3_class(out, "polars_lazy_frame")
  by_group <- out |> group_by(treatment) |>
    summarise(n_samples = n(), avg_value = mean(avg)) |> ungroup() |> arrange(treatment)
  expect_s3_class(by_group, "polars_lazy_frame")
  moved <- paste0(f, ".saved")
  stopifnot(file.rename(f, moved))
  on.exit(if (file.exists(moved)) file.rename(moved, f), add = TRUE)
  expect_error(collect(by_group))
  stopifnot(file.rename(moved, f))
  expect_equal(as.data.frame(collect(out)), as.data.frame(ref))
  expect_identical(collect(out)$Sample_ID, c("0003", "0002", "0001"))
  result <- collect(by_group)
  expect_s3_class(result, "tbl_df")
  expect_equal(result$n_samples, c(2,1))
  expect_equal(result$avg_value, c(4,7))
})
