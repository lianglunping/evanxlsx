# One benchmark cell per clean R session. Force the requested result, then verify it.
a <- commandArgs(TRUE)
path <- a[1]; mb <- as.integer(a[2]); engine <- a[3]; task <- a[4]
threads <- as.integer(Sys.getenv("POLARS_MAX_THREADS","4"))
project <- c("Sample_ID","batch","pos","depth","alt")
columns <- c(project, "qual","rep1","rep2","annotation")
types <- setNames(c("character", rep("integer",7), "character"), columns)
slim <- task %in% c("five","gzip")
use_pl <- engine %in% c("polars", "scan")
if (use_pl) {
  pl <- polars::pl
  schema <- lapply(types, function(t) if (t=="integer") pl$Int32 else pl$String)
} else if (engine=="fread") {
  library(data.table)
  setDTthreads(threads)
} else {
  loadNamespace("readr")
  loadNamespace("vroom")
}
# Independent reference arithmetic for a 10 MB block repeated mb/10 times.
n <- mb * 2500L
idx <- seq_len(25000L)
copies <- mb / 10
keep <- idx %% 100L >= 95L
if (task=="export") invisible(loadNamespace("readr"))
start <- proc.time()[["elapsed"]]
if (use_pl) {
  reader <- if (engine=="scan") pl$scan_csv else pl$read_csv
  x <- reader(path, separator="\t", schema=schema, infer_schema_files=10L, glob=FALSE)
  if (slim) x <- do.call(x$select,as.list(project))
  if (task %in% c("filter","export")) {
    x <- x$filter(pl$col("alt") >= 95L)
    x <- do.call(x$select, as.list(project))
  }
  if (task=="group") {
    x <- x$group_by("batch")$agg(pl$col("depth")$cast(pl$Float64)$sum()$alias("total"))
  }
  if (engine=="scan") x <- x$collect()
  x <- as.data.frame(x)
} else {
  if (engine=="fread") {
    x <- fread(file=path, sep="\t", header=TRUE, colClasses=types, na.strings="",
               select=if (slim) project else NULL, showProgress=FALSE)
  } else {
    args <- list(file=path, delim="\t", col_types="ciiiiiiic", na="", trim_ws=FALSE,
                 skip_empty_rows=FALSE, num_threads=threads, show_col_types=FALSE, progress=FALSE)
    if (slim) args$col_select <- project
    if (engine=="readr") {
      x <- do.call(readr::read_delim,c(args,list(lazy=FALSE)))
      readr::stop_for_problems(x)
    } else {
      x <- do.call(vroom::vroom,c(args,list(altrep="chr")))
      stopifnot(!nrow(vroom::problems(x,lazy=TRUE)))
    }
  }
  if (task %in% c("filter","export")) {
    if (engine=="fread") x <- x[alt >= 95L, ..project]
    else x <- x[x$alt >= 95L,project]
  }
  if (task=="group") {
    if (engine=="fread") x <- x[, .(total=sum(as.double(depth))), by=batch]
    else {
      v <- rowsum(x$depth, x$batch)
      x <- data.frame(batch=as.integer(rownames(v)),total=as.numeric(v))
    }
  }
}
if (task=="export") {
  dest <- tempfile(fileext=".tsv")
  readr::write_tsv(x,dest,num_threads=threads,progress=FALSE)
} else if (task != "group") {
  # Make character ALTREP columns pay the cost of actually using all strings.
  id_chars <- sum(nchar(x$Sample_ID, type="bytes"))
  if (task=="full") annotation_chars <- sum(nchar(x$annotation, type="bytes"))
}
elapsed <- proc.time()[["elapsed"]] - start
if (task=="export") {
  x <- readr::read_tsv(dest,col_types="ciiii",progress=FALSE,num_threads=threads)
  readr::stop_for_problems(x)
}
if (task=="group") {
  expected <- as.numeric(rowsum(100L + idx %% 97L,idx %% 10L)) * copies
  stopifnot(nrow(x)==10L,all(sort(x$batch)==0:9),all(x$total[order(x$batch)]==expected))
} else {
  rows <- if (task %in% c("filter","export")) idx[keep] else idx
  stopifnot(nrow(x)==length(rows)*copies,identical(names(x), if(task=="full") columns else project),
            identical(x$Sample_ID[c(1,nrow(x))],sprintf("%018d",rows[c(1,length(rows))])),
            sum(x$batch)==sum(rows%%10L)*copies,sum(x$pos)==sum(rows)*copies,
            sum(x$depth)==sum(100L+rows%%97L)*copies, sum(x$alt)==sum(rows%%100L)*copies)
  if (task!="export") stopifnot(id_chars==18*nrow(x))
  if (task=="full") {
    stopifnot(sum(x$qual)==sum(idx%%41)*copies, sum(x$rep1)==sum(idx%%31)*copies,
              sum(is.na(x$rep2))==n/25, sum(x$rep2,na.rm=TRUE)==sum(idx[idx%%25!=0]%%19)*copies,
              annotation_chars==sum(nchar(x$annotation[seq_along(idx)]))*copies,
              startsWith(x$annotation[1],"type=1|"))
  }
}
cat(sprintf("RESULT\t%.6f\t%d\n",elapsed,nrow(x)))
