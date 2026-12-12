# Execute the actual four-section README in a new directory.
local({
  root <- normalizePath(".")
  text <- readLines("README.md", encoding="UTF-8",warn=FALSE)
  stopifnot(identical(grep("^## ",text,value=TRUE),c(
    "## 1、包的安装","## 2、数据读取","## 3、数据输出","## 4、数据处理")))
  work <- tempfile("quickstart-",tmpdir=file.path(root,"validation")); dir.create(work,recursive=TRUE)
  old <- setwd(work); on.exit(setwd(old),add=TRUE)
  d <- data.frame(Sample_ID=sprintf("%03d",1:8), treatment=rep(c("A","B"),each=4),
    rep1=c(1,2,3,4,5,6,7,8),rep2=c(2,3,NA,5,6,7,8,9),rep3=c(3,4,5,6,7,8,9,10),
    note=c(" Rice ","",NA,"NA","Test","Test","Test","Test"))
  d1 <- data.frame(category=c("DEL","INS"),count=c(3,2))
  evanxlsx::export(list(var=d,id83=d1),"data.xlsx")
  for(ext in c("csv","tsv","txt","parquet")) evanxlsx::export(d,paste0("data.",ext))
  writeLines(c("# metadata",readLines("data.tsv")),"annotated.tsv",useBytes=TRUE)
  env <- new.env(parent=globalenv())
  marks <- grep("^<!-- example:",text)
  results <- data.frame(example=character(),status=character())
  for(i in marks) {
    stopifnot(text[i+1L]=="```r")
    end <- i+1L+which(text[seq.int(i+2L,length(text))]=="```")[1]
    eval(parse(text=text[seq.int(i+2L,end-1L)]),envir=env)
    results <- rbind(results,data.frame(example=text[i],status="PASS"))
    write.csv(results,"examples.csv",row.names=FALSE)
  }
  detail <- evanxlsx::import(env$detail_file)
  checked <- evanxlsx::import(file.path(env$folder, "summary.xlsx"))
  checked <- checked[order(checked$treatment), ]
  stopifnot(nrow(results)==22L,
    identical(env$auto_preview$Sample_ID,sprintf("%03d",1:5)),
    identical(env$auto_preview$value,11:15),
    identical(env$lazy_preview,env$auto_preview),
    identical(as.data.frame(env$fixed_readr),as.data.frame(env$fixed_vroom)),
    identical(env$fixed_vroom$Sample_ID,sprintf("%03d",1:8)),
    identical(env$prepared$Sample_ID, c("001","002","003")),
    identical(env$prepared$note, c("ok","unrecorded","ok")),
    nrow(env$sample_long) == 6L, nrow(env$observed) == 5L,
    identical(as.data.frame(env$restored), env$prepared),
    inherits(env$long_query,"polars_lazy_frame"), inherits(env$wide_query,"polars_lazy_frame"),
    identical(as.data.frame(env$small_wide), env$prepared),
    !any(c("package:dplyr", "package:vroom", "package:tidyr", "package:stringr", "package:tidypolars") %in% search()),
    identical(env$scores$Sample_ID, c("0003","0002","0001")),
    identical(env$scores$avg, c(7,5,3)),
    inherits(env$lazy_scores, "polars_lazy_frame"),
    inherits(env$group_stats, "polars_lazy_frame"),
    identical(env$small_stats$treatment, c("A","B")),
    all(env$small_stats$n_samples == c(2,1)),
    identical(env$small_stats$avg_value, c(4,7)),
    identical(names(env$sheets), c("var", "id83")),
    identical(names(env$selected), c("id83", "var")),
    identical(env$joined$batch, rep(c("A","B"), each=nrow(d))),
    inherits(env$q_base, "polars_lazy_frame"), inherits(env$q_csv, "polars_lazy_frame"),
    inherits(env$detail, "polars_lazy_frame"), inherits(env$by_treatment, "polars_lazy_frame"),
    identical(env$preview$Sample_ID, c("0001","0002","0003")),
    env$n_kept$n == 3,
    identical(detail$Sample_ID, c("0001","0004","0005")),
    identical(detail$batch, c("first","second","second")),
    all(detail$row_n == 2), all(detail$row_mean == c(3,7,9)),
    identical(checked$treatment, c("A","B")), all(checked$row_mean__n_valid == c(1,2)),
    all(checked$row_mean__mean == c(3,8)), is.na(checked$row_mean__sd[1]),
    abs(checked$row_mean__sd[2] - sqrt(2)) < 1e-12,
    identical(env$picked$Sample_ID,d$Sample_ID),
    identical(env$annotated$Sample_ID,d$Sample_ID),
    inherits(env$q,"polars_lazy_frame"),
    nrow(env$report)==nrow(d)+2L)
  means <- tail(env$report,2)$rep1
  stopifnot(isTRUE(all.equal(means,c(mean(d$rep1),sd(d$rep1)))),
    identical(unname(openxlsx2::wb_get_sheet_names(openxlsx2::wb_load("WES.xlsx"))),c("var","id83")))
  y <- evanxlsx::import("row_stats.xlsx")
  target <- rowMeans(d[c("rep1","rep2","rep3")],na.rm=TRUE)
  stopifnot(isTRUE(all.equal(y$row_mean,target,tolerance=1e-12)))
  writeLines(env$lazy_summary$explain(),"query_plan.txt")
  writeLines("PASS","STATUS.txt")
})
