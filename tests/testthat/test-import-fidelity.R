test_that("identifier protection preserves leading zeros and distinct long identifiers", {
  d <- data.frame(Sample_ID = c("0001", "0002"), code = c("123456789012345678", "123456789012345679"),
                  value = c(1.5, 2.5), acid = c(1, 2))
  for (ext in c("csv", "tsv", "txt", "xlsx")) {
    f <- tempfile(fileext = paste0(".", ext))
    export(d, f)
    y <- import(f, protect_ids = TRUE)
    expect_identical(y$code, d$code)
    expect_identical(y$Sample_ID, d$Sample_ID)
    expect_equal(y$value, d$value)
    expect_equal(y$acid, d$acid)
    z <- import(f, protect_ids = TRUE, cols = c("value", "Sample_ID"),
                types = c(Sample_ID = "integer"))
    expect_identical(z$Sample_ID, 1:2)
  }
})

test_that("Excel distinguishes text dates, stored dates, invalid values and missing cells", {
  f <- tempfile(fileext = ".xlsx")
  d <- data.frame(iso = c("2024-02-29", NA), day = as.Date(c("2024-02-29", NA)),
                  flag = c("TRUE", "pending"), amount = c("1.5", "not measured"),
                  bad_date = c("2024-02-30", NA), code = c("0001", "0002"))
  export(d, f)
  x <- import(f, types = c(iso = "date", day = "date"), text_cols = "code")
  expect_identical(x$iso, d$day)
  expect_identical(x$day, d$day)
  expect_identical(x$code, d$code)
  expect_error(import(f, types = c(flag = "logical")), "flag.*row 2.*pending")
  expect_error(import(f, types = c(amount = "double")), "amount.*row 2.*not measured")
  expect_error(import(f, types = c(bad_date = "date")), "bad_date.*row 1.*2024-02-30")
  z <- import(f, types = c(amount = "double", flag = "logical"), na = c("", "not measured", "pending"))
  expect_identical(z$flag, c(TRUE, NA))
  expect_identical(z$amount, c(1.5, NA_real_))
  expect_s3_class(z$day, "Date")
})

test_that("cols rejects duplicates, empty, zero, negatives and renamed selectors everywhere", {
  for (ext in c("csv", "xlsx")) {
    f <- tempfile(fileext = paste0(".", ext))
    export(data.frame(x = 1, y = 2), f)
    for (bad in list(c(1, 1), c("x", "x"), 0, -1L, 1.5, NA, TRUE,
                     character(), c(renamed = "x"), "")) {
      expect_error(import(f, cols = bad), "cols")
    }
    expect_identical(names(import(f, cols = c(2L, 1L))), c("y", "x"))
  }
})
