test_that("routing has explicit boundaries and reacts to memory, selection and stacking", {
  plan <- function(mb, available=40000, selected=1, combine=FALSE, lazy="auto") {
    .io_route(mb, selected, available, combine, lazy, 100, 5000)
  }
  expect_identical(plan(99)$text, "readr")
  expect_identical(plan(100)$text, "vroom")
  expect_false(plan(4999)$lazy)
  expect_true(plan(5000)$lazy)
  expect_false(plan(10000, lazy=FALSE)$lazy)
  expect_true(plan(1, lazy=TRUE)$lazy)
  expect_true(plan(1200, available=4000)$lazy)
  expect_false(plan(1200, available=4000, selected=0.2)$lazy)
  expect_true(plan(600, available=4000, combine=TRUE)$lazy)
  expect_true(plan(1000, available=NA_real_)$lazy)
})

test_that("requested readers preserve types, selection order, literal text and diagnostics", {
  x <- data.frame(Sample_ID=c("0001","0002"), code=c("123456789012345678","123456789012345679"),
                  value=c(1.5,2.5), n=1:2, day=as.Date(c("2026-01-01",NA)),
                  note=c("NA","quoted, text\nnext line"))
  for (ext in c(".csv",".tsv.gz",".txt")) {
    f <- tempfile(fileext=ext)
    export(x,f)
    for (engine in c("vroom","readr")) {
      z <- import(f, engine=engine, quiet=TRUE, protect_ids=TRUE,
                  types=c(n="integer",day="date", value="double"))
      expect_s3_class(z,"tbl_df")
      expect_identical(as.data.frame(z), x)
      y <- import(f, engine=engine, quiet=TRUE, cols=c(3,1),
                  types=c(Sample_ID="character", value="double"))
      expect_identical(names(y), c("value","Sample_ID"))
      expect_identical(y$Sample_ID, x$Sample_ID)
      expect_error(import(f, engine=engine, quiet=TRUE, cols="missing"))
    }
  }
  f <- tempfile(fileext=".csv")
  writeLines(c("x","1","oops"),f)
  expect_error(suppressWarnings(import(f,engine="vroom",quiet=TRUE, types=c(x="double"))), "parsing")
  expect_error(import(f,engine="vroom",lazy=TRUE), "lazy")
  expect_error(import(f,engine="readr",comment="#"), "comment")
  expect_error(import(f,engine="unknown"), "engine")
  expect_error(import(f,lazy="yes"), "lazy")
  expect_error(import(f,quiet=1), "quiet")
  expect_error(import(f,engine="vroom",quiet=TRUE,altrep=TRUE), "altrep")
})

test_that("default stays eager and quiet only suppresses route messages", {
  f <- tempfile(fileext=".csv")
  writeLines(c("code,x","0001,42"),f)
  old <- options(evanxlsx.vroom_mb=0,evanxlsx.lazy_mb=0)
  on.exit(options(old),add=TRUE)
  expect_message(x <- import(f,protect_ids=TRUE), "vroom")
  expect_s3_class(x, "tbl_df")
  expect_identical(x$code,"0001")
  expect_no_message(y <- import(f,quiet=TRUE))
  expect_s3_class(y, "tbl_df")
  expect_message(import(f,engine="readr"),"readr")
  expect_error(import(f,engine="vroom",lazy="auto"),"lazy")
  options(evanxlsx.lazy_mb=NA_real_)
  expect_error(import(f,lazy="auto"), "lazy_mb")
})

test_that("XLSX remains on its native reader and incompatible requests stop early", {
  f <- tempfile(fileext=".xlsx")
  export(data.frame(x=2),f)
  expect_message(y <- import(f,lazy="auto"),"openxlsx2")
  expect_s3_class(y,"tbl_df")
  expect_error(import(f,engine="readr"),"XLSX")
  expect_error(import(f,engine="polars"),"XLSX")
  expect_error(import(f,lazy=TRUE),"no scan")
  expect_s3_class(import(f,engine="openxlsx2",quiet=TRUE),"tbl_df")
})

test_that("metadata estimates account for compressed size, header and requested columns", {
  f <- tempfile(fileext=".tsv.gz")
  x <- data.frame(a=1:500,b=2,c=3,d=4,note=strrep("A",128))
  export(x,f)
  bytes <- length(readBin(gz <- gzfile(f,"rb"),"raw",n=1e6))
  close(gz)
  expect_equal(.io_estimate(f,"tsv",file.size(f)), max(bytes,4*file.size(f)))
  expect_equal(.io_projection(f,"tsv",NULL,c("a","d")), 2/5)
  expect_equal(.io_projection(f,"tsv",NULL,NULL), 1)
  expect_equal(.io_estimate("mock.parquet","parquet",200),800)
})

test_that("vroom environment options cannot defer invalid declared measurements", {
  before <- Sys.getenv("VROOM_USE_ALTREP_DBL", unset=NA_character_)
  on.exit(if (is.na(before)) Sys.unsetenv("VROOM_USE_ALTREP_DBL") else
    Sys.setenv(VROOM_USE_ALTREP_DBL = before), add=TRUE)
  Sys.setenv(VROOM_USE_ALTREP_DBL="true")
  f <- tempfile(fileext=".tsv")
  writeLines(c("sample\tvalue","A\t1.5","B\toops"), f)
  expect_error(suppressWarnings(import(f, types=c(value="double"), engine="vroom",
                                       quiet=TRUE)), "parsing failure.*row 3")
})

test_that("quoted headers get no selection discount and multiple sheets keep their order", {
  f <- tempfile(fileext=".csv")
  writeLines(c('"a,b",c,d', '1,2,3'),f)
  expect_identical(.io_projection(f,"csv",NULL,"c"),1)
  expect_identical(names(import(f, engine="vroom", cols=c("d","a,b"), quiet=TRUE)),c("d","a,b"))
  g <- tempfile(fileext=".xlsx")
  export(list(B=data.frame(x=1), A=data.frame(x=2)),g)
  expect_message(x <- import(g,sheet=NULL,lazy="auto"),"openxlsx2")
  expect_identical(names(x),c("B","A"))
  expect_equal(import(g,sheet=NULL,combine=TRUE,quiet=TRUE)$x,1:2)
})

test_that("automatic vroom keeps shape errors and readr-specific compatibility", {
  f <- tempfile(fileext=".csv")
  old <- options(evanxlsx.vroom_mb=0)
  on.exit(options(old),add=TRUE)
  writeLines(c("x,y", "1,2", "3"),f)
  expect_error(suppressWarnings(import(f, quiet=TRUE)), "parsing failure.*row 3")
  # On Windows the failed parse may still hold a memory mapping on f.
  header <- tempfile(fileext=".csv")
  writeLines("x,y",header)
  empty <- import(header, quiet=TRUE)
  expect_identical(names(empty),c("x","y"))
  expect_identical(nrow(empty),0L)
  inputs <- .io_inputs(f,1,FALSE,FALSE)
  plan <- .io_plan(inputs,"auto",FALSE,FALSE,NULL,NULL,"",list(quoted_na=TRUE),TRUE)
  expect_identical(plan$readers,"readr")
})
