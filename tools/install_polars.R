# Used only in CI. Install the same optional package pair as the README.
local({
  options(timeout = max(600, getOption("timeout")))
  # S7 1.x and rlang both export :=, which causes a Polars 1.x import warning.
  if (!length(find.package("S7", quiet = TRUE)) || packageVersion("S7") != "0.2.2") {
    install.packages("https://cran.r-project.org/src/contrib/Archive/S7/S7_0.2.2.tar.gz",
                     repos = NULL, type = "source")
  }
  stopifnot(packageVersion("S7") == "0.2.2")
  snapshot <- "https://production.r-multiverse.org/2026-09-15"
  # The snapshot does not provide binaries for every architecture.
  kind <- if (.Platform$OS.type == "windows") "binary" else "source"
  install.packages("polars", repos = snapshot, dependencies = FALSE, type = kind)
  stopifnot(packageVersion("polars") == "1.16.0")
  remotes::install_github("etiennebacher/tidypolars@e79dda50194dfd00a43d66afedd57072cab2ef54",
                          dependencies = FALSE, upgrade = "never", build_vignettes = FALSE)
  stopifnot(packageVersion("tidypolars") == "0.19.0",
            requireNamespace("polars"), requireNamespace("tidypolars"))
})
