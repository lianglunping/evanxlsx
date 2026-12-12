# MB are decimal. These are routing estimates, never an allocation guarantee.
.io_memory_mb <- function() {
  if (!requireNamespace("ps", quietly = TRUE)) return(NA_real_)
  avail <- tryCatch(ps::ps_system_memory()$avail, error = function(e) NULL)
  if (length(avail) != 1L || !is.finite(avail) || avail < 0) return(NA_real_)
  as.numeric(avail) / 1e6
}

.io_estimate <- function(file, format, size) {
  if (format == "parquet") return(4 * size)
  if (!grepl("[.]gz$", file, ignore.case = TRUE)) return(size)
  # The gzip footer stores only the last member's size modulo 2^32.
  # Do not use it alone to classify a large stream as small.
  estimate <- 4 * size
  if (size < 18) return(estimate)
  con <- file(file, "rb")
  on.exit(close(con))
  seek(con, where = -4, origin = "end")
  tail <- as.numeric(readBin(con, "raw", 4L))
  if (length(tail) == 4L) estimate <- max(estimate, sum(tail * 256^(0:3)))
  estimate
}

.io_projection <- function(path, format, sep, cols) {
  if (is.null(cols) || !format %in% c("csv", "tsv", "txt")) return(1)
  # Inspect at most 64 KiB for simple headers. Complex cases get no discount.
  delimiter <- charToRaw(.io_sep(format, sep))
  con <- if (grepl("[.]gz$", path, ignore.case = TRUE)) gzfile(path,"rb") else file(path,"rb")
  on.exit(close(con))
  bytes <- readBin(con, "raw", 65536L)
  end <- match(as.raw(10L), bytes)
  if (is.na(end) || end <= 1L) return(1)
  header <- bytes[seq_len(end-1L)]
  if (any(header %in% as.raw(c(0L,34L)))) return(1)
  min(1, length(cols) / (1 + sum(header == delimiter)))
}

.io_route <- function(mb, selected, available, combine, lazy, vroom_mb, lazy_mb) {
  # Indexing, decompression and parsing still cost memory after projection.
  weight <- 0.6 + 0.4 * selected
  reserve <- if (combine) 2 else 1
  budget <- if (is.na(available)) 1000 else available / (4 * weight * reserve)
  threshold <- min(lazy_mb, budget)
  scan <- if (identical(lazy, "auto")) mb >= threshold else lazy
  list(text = if (mb >= vroom_mb) "vroom" else "readr", lazy = scan,
       threshold = threshold)
}

.io_plan <- function(inputs, engine, lazy, combine, cols, sep, comment, dots, quiet) {
  paths <- inputs$paths
  formats <- inputs$formats
  excel <- formats == "xlsx"
  text <- formats %in% c("csv", "tsv", "txt")
  adaptive <- identical(lazy, "auto")
  if (any(excel) && !engine %in% c("auto","openxlsx2")) stop("XLSX requires openxlsx2.", call. = FALSE)
  if (engine == "openxlsx2" && !all(excel)) stop("openxlsx2 reads XLSX only.", call. = FALSE)
  if (engine %in% c("readr","vroom")) {
    if (!all(text)) stop("Parquet requires Polars.", call. = FALSE)
    if (nzchar(comment)) stop("A comment prefix requires Polars.", call. = FALSE)
    if (!identical(lazy, FALSE)) stop("Use lazy = FALSE for readr or vroom.", call. = FALSE)
  }
  if ("source" %in% names(dots) || ("glob" %in% names(dots) && !identical(dots$glob, FALSE))) {
    stop("Use file paths, not source or glob overrides.", call. = FALSE)
  }
  if (all(excel)) {
    if (!quiet && (adaptive || engine != "auto")) {
      message(if (is.null(inputs$book) && length(paths)>1L) paste(length(paths), "workbooks") else basename(paths[1]),
              " | openxlsx2 -> ", if (inputs$multiple && !combine) "list of tibbles" else "tibble",
              " (XLSX cannot be scanned lazily)")
    }
    return(list(readers=rep("openxlsx2",length(paths)), lazy=FALSE))
  }
  sizes <- file.size(paths)
  if (any(!is.finite(sizes))) stop("Cannot determine input file size.", call. = FALSE)
  estimates <- vapply(seq_along(paths), function(i) {
    .io_estimate(paths[i], formats[i], sizes[i])
  }, numeric(1))
  mb <- sum(estimates) / 1e6
  selected <- 1
  available <- NA_real_
  if (adaptive) {
    available <- .io_memory_mb()
    if (!is.null(cols) && !nzchar(comment) && !length(dots) && mb > 0) {
      fractions <- vapply(seq_along(paths), function(i) {
        .io_projection(paths[i], formats[i], sep, cols)
      }, numeric(1))
      selected <- sum(fractions * estimates) / sum(estimates)
    }
  }
  vroom_mb <- if (engine == "auto" && any(text)) getOption("evanxlsx.vroom_mb", 100) else 100
  lazy_mb <- if (adaptive) getOption("evanxlsx.lazy_mb", 5000) else 5000
  .check_number(vroom_mb, "evanxlsx.vroom_mb", 0, Inf)
  .check_number(lazy_mb, "evanxlsx.lazy_mb", 0, Inf)
  route <- .io_route(mb, selected, available, combine && inputs$multiple,
                     lazy, vroom_mb, lazy_mb)
  scan <- route$lazy
  if (scan && any(excel)) {
    stop("Cannot mix XLSX with lazy scans. Read the workbook separately.", call. = FALSE)
  }
  readers <- rep(if (engine == "auto") route$text else engine, length(paths))
  # Preserve readr's legacy handling of its deprecated quoted_na argument.
  if (engine == "auto" && "quoted_na" %in% names(dots)) readers[text] <- "readr"
  readers[excel] <- "openxlsx2"
  readers[formats == "parquet" | (text & (scan | nzchar(comment)))] <- "polars"
  bad <- intersect(names(dots), c("n_max","col_types","col_select","guess_max","skip","locale","quoted_na"))
  if (any(readers == "polars") && length(bad)) {
    stop("Unsupported Polars options: ", paste(bad, collapse=", "),
         ". Use common arguments or explicitly select an eager reader.", call. = FALSE)
  }
  if (!quiet && (adaptive || engine != "auto" || any(readers == "vroom"))) {
    file_label <- if (length(paths) == 1L) basename(paths) else paste(length(paths), "inputs")
    kind <- if (scan) "LazyFrame" else "tibble"
    many <- inputs$multiple && !combine
    if (many) kind <- paste0("list of ", kind, "s")
    message(file_label, " | ", format(sum(sizes)/1e6, digits=3), " MB",
            if (any(grepl("[.]gz$",paths,ignore.case=TRUE))) " (gzip included)" else "",
            " | ", paste(unique(readers), collapse="+"), " -> ", kind,
            if (adaptive) sprintf(" | estimated %.2f MB, lazy at %.2f MB", mb, route$threshold) else "",
            if (scan) paste0("\nPreview: q", if (many) "[[1]]" else "", "$head(5)$collect()") else "")
  }
  list(readers=readers, lazy=scan)
}

.io_vroom <- function(args) {
  if (any(c("altrep", ".name_repair") %in% names(args))) {
    stop("The vroom reader controls altrep and .name_repair.", call. = FALSE)
  }
  args$lazy <- NULL
  args$.name_repair <- args$name_repair
  args$name_repair <- NULL
  if (is.null(args$guess_max)) args$guess_max <- if (is.null(args$n_max)) 1000L else min(1000L,args$n_max)
  # Defer strings only. Parsing errors in typed numeric columns must be visible now.
  # vroom can add deferred numeric readers from the process environment even
  # when the selector is "chr". In that case force parsing without changing it.
  keys <- c("NUMERICS", "CHR", "DBL", "INT", "BIG_INT", "LGL", "FCT", "NUM", "DTTM", "DATE", "TIME")
  custom_altrep <- any(!is.na(Sys.getenv(paste0("VROOM_USE_ALTREP_", keys), unset = NA_character_)))
  lazy_problems <- "lazy" %in% names(formals(vroom::problems))
  args$altrep <- if (custom_altrep || !lazy_problems) FALSE else "chr"
  x <- do.call(vroom::vroom, args)
  problems <- if (lazy_problems) vroom::problems(x, lazy = TRUE) else vroom::problems(x)
  if (nrow(problems)) {
    stop(sprintf("%d parsing failure(s). First at row %s, column %s.",
                 nrow(problems), problems$row[1], problems$col[1]), call. = FALSE)
  }
  x
}
