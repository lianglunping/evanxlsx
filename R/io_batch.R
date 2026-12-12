# Decide which individual tables to read before opening their data.
.io_inputs <- function(file, sheet, sheet_given, lazy) {
  if (!is.character(file) || !length(file) || !is.null(dim(file)) ||
      anyNA(file) || any(!nzchar(trimws(file)))) {
    stop("Supply one or more non-empty file paths.", call. = FALSE)
  }
  paths <- path.expand(unname(file))
  bad <- !file.exists(paths) | dir.exists(paths)
  if (any(bad)) stop("Input file does not exist: ", paths[which(bad)[1L]], call. = FALSE)
  formats <- vapply(paths, .io_format, character(1), USE.NAMES = FALSE)
  if (sheet_given && any(formats != "xlsx")) stop("`sheet` is only for XLSX files.", call. = FALSE)
  if (lazy && any(formats == "xlsx")) {
    stop("XLSX has no scan backend; use `lazy = FALSE` or convert to Parquet first.", call. = FALSE)
  }
  multi_sheet <- is.null(sheet) || length(sheet) != 1L
  book <- NULL
  if (multi_sheet) {
    if (length(paths) != 1L) stop("Select one sheet per file, or multiple sheets from one workbook.", call. = FALSE)
    book <- openxlsx2::wb_load(paths)
    nm <- unname(openxlsx2::wb_get_sheet_names(book))
    if (is.null(sheet)) sheet <- seq_along(nm)
    if (is.character(sheet)) sheet <- match(sheet, nm)
    if (!is.numeric(sheet) || !length(sheet) || anyNA(sheet) || anyDuplicated(sheet) ||
        any(!is.finite(sheet) | sheet != trunc(sheet) | sheet < 1 | sheet > length(nm))) {
      stop("Select unique, existing sheet names or positive sheet indices.", call. = FALSE)
    }
    labels <- nm[sheet]
    paths <- rep(paths, length(sheet))
    formats <- rep(formats, length(sheet))
  } else {
    labels <- if (is.null(names(file))) basename(paths) else names(file)
    sheet <- rep(sheet, length(paths))
  }
  if (anyNA(labels) || any(!nzchar(trimws(labels))) || anyDuplicated(labels)) {
    stop("Supply unique, non-empty file labels, e.g. c(A = path1, B = path2).", call. = FALSE)
  }
  list(paths = paths, labels = labels, formats = formats, sheets = sheet, book = book,
       multiple = multi_sheet || length(paths) > 1L)
}

.io_stack <- function(tables, id, lazy) {
  labels <- names(tables)
  schema <- function(x) {
    if (lazy) {
      return(vapply(x$collect_schema(), function(d) format(d, abbreviated = FALSE), character(1)))
    }
    lapply(x, function(v) list(typeof(v), class(v), levels(v), attr(v, "tzone"), attr(v, "units")))
  }
  first <- schema(tables[[1L]])
  if (!is.null(id) && id %in% names(first)) stop("Source column already exists: ", id, call. = FALSE)
  if (lazy) pl <- .io_polars()
  for (i in seq_along(tables)) {
    x <- tables[[i]]
    if (i > 1L) {
      current <- schema(x)
      if (!identical(names(current), names(first))) {
        stop(labels[i], ": columns or their order differ from ", labels[1L], ". Align with cols.", call. = FALSE)
      }
      if (!identical(current, first)) {
        bad <- !mapply(identical, current, first, USE.NAMES = FALSE)
        stop(labels[i], ": types differ from ", labels[1L], " in ", paste(names(first)[bad], collapse = ", "),
             ". Declare matching types before combining.", call. = FALSE)
      }
    }
    if (!is.null(id)) {
      if (lazy) x <- x$with_columns(pl$lit(labels[i])$alias(id))
      else x[[id]] <- rep(labels[i], nrow(x))
      tables[[i]] <- x
    }
  }
  if (length(tables) == 1L) return(tables[[1L]])
  if (lazy) return(do.call(pl$concat, unname(tables)))
  tibble::as_tibble(do.call(rbind, unname(tables)))
}
