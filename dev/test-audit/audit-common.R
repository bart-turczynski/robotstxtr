# Shared by the test-audit generators (ROBO-ackuvkaa): where the package
# root is, the provenance header every artifact starts with, and a CSV
# writer whose output is byte-identical on a rerun at the same commit.
#
# Each generator sources this file and is run as
#   Rscript dev/test-audit/<generator>.R <output directory> [...]

audit_script_dir <- function() {
  args <- commandArgs(trailingOnly = FALSE)
  file <- sub("^--file=", "", grep("^--file=", args, value = TRUE))
  if (length(file) != 1L) {
    stop("run this file with Rscript, not source()", call. = FALSE)
  }
  dirname(normalizePath(file, mustWork = TRUE))
}

audit_root <- function(script_dir) {
  root <- normalizePath(file.path(script_dir, "..", ".."), mustWork = TRUE)
  desc <- file.path(root, "DESCRIPTION")
  if (!file.exists(desc) ||
        !identical(unname(read.dcf(desc, "Package")[1L, 1L]), "robotstxtr")) {
    stop("not a robotstxtr checkout: ", root, call. = FALSE)
  }
  root
}

audit_outdir <- function(args) {
  if (length(args) < 1L || !nzchar(args[[1L]])) {
    stop("usage: Rscript <generator>.R <output directory> [...]",
         call. = FALSE)
  }
  dir.create(args[[1L]], recursive = TRUE, showWarnings = FALSE)
  normalizePath(args[[1L]], mustWork = TRUE)
}

audit_git <- function(root, ...) {
  out <- suppressWarnings(
    system2("git", c("-C", shQuote(root), ...), stdout = TRUE, stderr = FALSE)
  )
  if (length(out)) out else ""
}

# The paths whose untracked files change what a generator measures: a new
# test file or helper runs, a new R/ or src/ file is built.
audit_input_paths <- c("tests", "R", "src", "inst", "DESCRIPTION", "NAMESPACE")

# One line per fact, each starting with `# `: the commit (with `+dirty` when
# the tree differs from it: a tracked change anywhere, or an untracked file
# under audit_input_paths), R and the named package versions, and the
# environment variables that decide which tests run. No timestamp, so a
# rerun at the same commit writes the same bytes.
audit_header <- function(root, artifact, packages = character(),
                         extra = character()) {
  sha <- audit_git(root, "rev-parse", "HEAD")
  dirty <- c(
    audit_git(root, "status", "--porcelain", "--untracked-files=no"),
    audit_git(root, "status", "--porcelain", "--untracked-files=all", "--",
              audit_input_paths)
  )
  if (any(nzchar(dirty))) {
    sha <- paste0(sha, "+dirty")
  }
  env_vars <- c("ROBOTSTXTR_TEST_SUITE", "ROBOTSTXTR_SLOW_TESTS",
                "ROBOTSTXTR_TIMING", "NOT_CRAN")
  env <- Sys.getenv(env_vars, unset = NA)
  env_text <- paste0(env_vars, "=", ifelse(is.na(env), "<unset>", env))
  pkgs <- vapply(packages, function(p) {
    paste0(p, " ", as.character(utils::packageVersion(p)))
  }, character(1L))
  c(
    paste0("# ", artifact),
    paste0("# commit: ", sha),
    paste0("# ", R.version.string),
    if (length(pkgs)) paste0("# packages: ", toString(pkgs)),
    paste0("# env: ", paste(env_text, collapse = " ")),
    if (length(extra)) paste0("# ", extra)
  )
}

# CSV, UTF-8, LF line ends, every field double-quoted, rows in the order
# given (sort first with method = "radix" so the locale cannot reorder them).
write_audit_csv <- function(data, path, header) {
  quote_field <- function(x) {
    x <- as.character(x)
    x[is.na(x)] <- ""
    paste0("\"", gsub("\"", "\"\"", x, fixed = TRUE), "\"")
  }
  cols <- lapply(data, quote_field)
  rows <- if (nrow(data)) do.call(paste, c(cols, sep = ",")) else character()
  lines <- c(header, paste(quote_field(names(data)), collapse = ","), rows)
  con <- file(path, open = "wb")
  on.exit(close(con))
  writeLines(enc2utf8(lines), con, sep = "\n", useBytes = TRUE)
  message("wrote ", path, " (", nrow(data), " rows)")
  invisible(path)
}
