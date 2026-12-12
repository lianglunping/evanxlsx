test_that("protect_ids applies before lazy or comment-based type inference", {
  f <- tempfile(fileext = ".csv")
  d <- data.frame(Sample_ID = c("0001", "0002"),
                  code = c("123456789012345678", "123456789012345679"),
                  x = c(1.25, 2.25))
  export(d, f)
  for (lazy in c(TRUE, FALSE)) {
    z <- import(f, lazy = lazy, comment = "#", protect_ids = TRUE)
    if (lazy) z <- z$collect()
    expect_equal(as.data.frame(z), d)
    expect_error(import(f, lazy = lazy, comment = "#", cols = c(1, 1)), "cols")
  }
  q <- import(f, lazy = TRUE, protect_ids = TRUE, cols = c(3, 1),
              types = c(Sample_ID = "integer"))
  expect_identical(as.data.frame(q$collect())$Sample_ID, 1:2)
})
