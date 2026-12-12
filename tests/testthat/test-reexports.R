test_that("common verbs are the original functions, including tidy evaluation", {
  verbs <- c("mutate", "filter", "select", "rename", "arrange", "desc", "distinct",
             "group_by", "ungroup", "summarise", "summarize", "count", "n", "across",
             "all_of", "starts_with", "if_else", "case_when", "coalesce", "na_if",
             "left_join", "inner_join", "bind_rows", "pull", "collect")
  for (verb in verbs) {
    expect_identical(getExportedValue("evanxlsx", verb), getExportedValue("dplyr", verb))
  }
  expect_identical(evanxlsx::vroom, vroom::vroom)
  expect_false("vroom_write" %in% getNamespaceExports("evanxlsx"))
})

test_that("read, filter, derive and summarise work with protected sample labels", {
  f <- tempfile(fileext = ".csv")
  d <- data.frame(id = c("001", "002", "003"), g = c("A", "A", "B"),
                  rep1 = c(1,3,5), rep2 = c(3,5,NA))
  export(d, f)
  direct <- vroom(f, delim = ",", col_types = "ccdd", na = "", show_col_types = FALSE)
  expect_identical(direct$id, d$id)
  tab <- import(f, protect_ids = TRUE) |>
    filter(!is.na(rep2)) |>
    mutate(avg = (rep1 + rep2) / 2, tag = if_else(avg >= 4, "high", "low")) |>
    select(id, g, avg, tag) |>
    arrange(desc(avg))
  expect_identical(tab$id, c("002", "001"))
  expect_identical(tab$tag, c("high", "low"))
  grouped <- tab |> group_by(g) |> summarise(total = n(), avg = mean(avg)) |> ungroup()
  expect_identical(grouped$total, 2L)
  expect_equal(grouped$avg, 3)
  cols <- c("rep1","rep2")
  result <- d |> mutate(across(starts_with("rep"), ~ .x * 2)) |> select(all_of(cols))
  expect_equal(result$rep1, d$rep1 * 2)
  expect_equal(result$rep2, d$rep2 * 2)
})

test_that("shape and string functions use the original tidyr and stringr interfaces", {
  for (verb in c("pivot_longer", "pivot_wider", "separate", "drop_na", "replace_na")) {
    expect_identical(getExportedValue("evanxlsx", verb), getExportedValue("tidyr", verb))
  }
  for (verb in c("str_detect", "str_replace_all")) {
    expect_identical(getExportedValue("evanxlsx", verb), getExportedValue("stringr", verb))
  }
})

test_that("sample labels and missing values survive a long-wide round trip", {
  x <- data.frame(label = c("A-001", "A_002", "B-003"), note = c("ok", NA, "ok"),
                  rep1 = c(2,4,6), rep2 = c(4,NA,8))
  expect_identical(str_detect(c(x$label, "invalid", NA), "^[AB][_-][0-9]{3}$"),
                   c(TRUE, TRUE, TRUE, FALSE, NA))
  split <- x |>
    mutate(label = str_replace_all(label, "-", "_")) |>
    separate(label, into = c("batch", "Sample_ID"), sep = "_") |>
    replace_na(list(note = "unrecorded"))
  expect_identical(split$Sample_ID, c("001","002","003"))
  expect_identical(split$note, c("ok","unrecorded","ok"))
  long <- split |> pivot_longer(c(rep1, rep2), names_to = "replicate", values_to = "value")
  expect_equal(nrow(long), 6L)
  expect_equal(nrow(drop_na(long, value)), 5L)
  wide <- long |> pivot_wider(names_from = replicate, values_from = value)
  expect_identical(as.data.frame(wide), split)
})
