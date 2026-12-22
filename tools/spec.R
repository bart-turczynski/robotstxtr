# Developer CLI. Keep selection, rendering and verification next to replay.py.
spec_main <- function(args) {
  if (!file.exists("tools/spec_cli.py")) {
    stop("Run Rscript tools/spec.R from the repository root.", call. = FALSE)
  }
  python <- Sys.which("python3")
  if (!nzchar(python)) stop("Install Python 3.9+ to run tools/spec.R.")
  rscript <- file.path(R.home("bin"), "Rscript")
  system2(python, c("-B", "tools/spec_cli.py", shQuote(c(rscript, args))))
}

# Called by the verifier only after it has validated the selected requests.
# Compile in a fresh source copy so neither old objects nor the installed
# package can influence the replay. Keep build output off the wire.
spec_adapter <- function() {
  path <- commandArgs(trailingOnly = TRUE)[[1L]]
  Sys.setenv(MAKEFLAGS = "-j1")
  pkgload::load_all(
    path, quiet = TRUE, helpers = FALSE, attach_testthat = FALSE
  )
  source("tests/spec/adapter.R", local = TRUE)
  replay_main()
}

if (sys.nframe() == 0L) {
  quit(status = spec_main(commandArgs(trailingOnly = TRUE)))
}
