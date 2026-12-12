test_that("lazy text cleanup, reshape and missing-value checks retain source records", {
  old <- options(tidypolars_unknown_args = "error", tidypolars_fallback_to_r = FALSE)
  on.exit(options(old), add = TRUE)
  d <- data.frame(label = c("A-001", "A_002", "B-003", "invalid"),
                  note = c("ok", NA, "ok", "bad"), rep1 = c(2,4,6,7), rep2 = c(4,NA,8,9))
  f <- tempfile(fileext = ".csv.gz")
  export(d, f)
  q <- import(f, lazy = TRUE, types = c(rep1 = "double", rep2 = "double")) |>
    filter(str_detect(label, "^[AB][_-][0-9]{3}$")) |>
    mutate(label = str_replace_all(label, "-", "_")) |>
    replace_na(list(note = "unrecorded"))
  long <- q |> pivot_longer(c(rep1, rep2), names_to = "replicate", values_to = "value")
  present <- long |> drop_na(value)
  expect_s3_class(present, "polars_lazy_frame")
  expect_equal(nrow(collect(present)), 5L)
  expect_equal(nrow(collect(long)), 6L)
  result <- long |> pivot_wider(names_from = replicate, values_from = value) |>
    arrange(label) |> select(label, note, rep1, rep2)
  expect_s3_class(result, "polars_lazy_frame")
  got <- collect(result)
  expect_identical(got$label, c("A_001", "A_002", "B_003"))
  expect_identical(got$note, c("ok", "unrecorded", "ok"))
  expect_identical(got$rep1, d$rep1[1:3])
  expect_identical(got$rep2, d$rep2[1:3])
})
