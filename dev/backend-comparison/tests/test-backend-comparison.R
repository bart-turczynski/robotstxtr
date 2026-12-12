# The page design/backend-comparison.md against its inputs, the checks of
# build.R on changed copies of them, and the paths the design pages name.
# Run by run.R.

b_root <- normalizePath(testthat::test_path("..", "..", ".."))
b <- new.env(parent = globalenv())
sys.source(file.path(b_root, "dev", "backend-comparison", "build.R"), envir = b)

b_inputs <- c(
  b$BC_PAGE, b$BC_LEDGER, b$BC_IMPACT,
  file.path(b$BC_REPLAY, c("changes.tsv", "manifest.dcf")),
  file.path(b$BC_VENDOR, c("robotstxtbing", "robotstxtyandex"),
            "MANIFEST.dcf"),
  "inst/NOTICE"
)

# A copy of the inputs in a new directory.
b_copy <- function(env = parent.frame()) {
  root <- withr::local_tempdir(.local_envir = env)
  for (path in b_inputs) {
    to <- file.path(root, path)
    dir.create(dirname(to), recursive = TRUE, showWarnings = FALSE)
    file.copy(file.path(b_root, path), to)
  }
  root
}

# Rewrites the lines of one copied file with `change`, which must change them.
b_edit <- function(root, path, change) {
  file <- file.path(root, path)
  old <- readLines(file, encoding = "UTF-8")
  new <- change(old)
  stopifnot(!identical(old, new))
  writeLines(enc2utf8(new), file, useBytes = TRUE)
}

# Sets one field of one inventory row.
b_set <- function(root, id, column, value) {
  b_edit(root, b$BC_LEDGER, function(lines) {
    fields <- strsplit(lines, "\t", fixed = TRUE)
    row <- which(vapply(fields, `[[`, character(1L), 2L) == id)
    fields[[row]][[match(column, fields[[1L]])]] <- value
    vapply(fields, paste, character(1L), collapse = "\t")
  })
}

b_check <- function(root) {
  out <- utils::capture.output(status <- b$bc_main("--check", root))
  list(status = status, out = paste(out, collapse = " "))
}

test_that("the committed page is current", {
  expect_identical(b_check(b_root)$status, 0L)
})

test_that("a rebuild repairs a stale block and leaves the prose alone", {
  root <- b_copy()
  page <- file.path(root, b$BC_PAGE)
  before <- readBin(page, "raw", file.size(page))
  b_edit(root, b$BC_PAGE, function(x) sub("^\\| All \\|.*", "| stale |", x))
  expect_identical(b_check(root)$status, 1L)
  utils::capture.output(b$bc_main(character(), root))
  expect_identical(readBin(page, "raw", file.size(page)), before)
})

test_that("a changed evidence kind makes the check name the block", {
  root <- b_copy()
  b_set(root, "ed-01-bing", "evidence_kind", "local-library+tester-served")
  got <- b_check(root)
  expect_identical(got$status, 1L)
  expect_match(got$out, "stale block: matrix", fixed = TRUE)
})

test_that("a bad inventory row stops the build", {
  bad <- list(
    c("ed-12", "disposition", "fixed", "unknown disposition"),
    c("ed-12", "evidence_kind", "rumor", "unknown evidence_kind"),
    c("ed-12", "engine", "duckduckgo", "unknown engine"),
    c("ed-12", "evidence_label", "INFERRED", "does not fit"),
    c("ed-12", "evidence_date", "soon", "evidence_date"),
    c("ed-12", "row_id", "ed-11", "is twice"),
    c("utw-cyrillic", "evidence_kind", "local-library+tester-submitted",
      "a substituted token"),
    c("ed-12", "next_action", "none\textra", "17 fields, not 16")
  )
  for (case in bad) {
    root <- b_copy()
    b_set(root, case[[1L]], case[[2L]], case[[3L]])
    expect_error(b_check(root), case[[4L]], fixed = TRUE)
  }
})

test_that("the change table adds up to the replay's manifest", {
  path <- file.path(b$BC_REPLAY, "changes.tsv")
  # One leg of a class; then one cause renamed, which keeps every count.
  root <- b_copy()
  b_edit(root, path, function(x) {
    x[-grep("yandex-stack-end", x, fixed = TRUE)[[1L]]]
  })
  expect_error(b_check(root), "changed_legs", fixed = TRUE)
  root <- b_copy()
  b_edit(root, path, function(x) {
    sub("bing-inert-non-ascii", "other", x, fixed = TRUE)
  })
  expect_error(b_check(root), "does not explain: other", fixed = TRUE)
  root <- b_copy()
  b_edit(root, path, function(x) {
    sub("yandex-escape", "yandex-non-ascii", x, fixed = TRUE)
  })
  expect_error(b_check(root), "mechanisms", fixed = TRUE)
  # One leg of a cell that changed on two legs moved to a cell of its own: the
  # legs and the causes still add up, the cells do not.
  root <- b_copy()
  b_edit(root, path, function(x) {
    at <- grep("\ttw-b-01345\t", x, fixed = TRUE)
    stopifnot(length(at) > 1L)
    x[[at[[1L]]]] <- sub("tw-b-01345", "tw-b-99999", x[[at[[1L]]]],
                         fixed = TRUE)
    x
  })
  expect_error(b_check(root), "changed_cells", fixed = TRUE)
})

test_that("every other guard of the build stops it with its own message", {
  # file, text on one line, its replacement, the message
  cases <- list(
    c(b$BC_LEDGER, "inventory/1\ted-12\t", "inventory/2\ted-12\t",
      "inventory row ed-12: schema backend-evidence-inventory/2"),
    c(b$BC_LEDGER, "\ted-12\tmismatch-class", "\ted-12\tother",
      "inventory row ed-12: unknown row_kind other"),
    c(b$BC_LEDGER, "schema\trow_id", "schema\tid",
      "backend-evidence-inventory.tsv: the header is not the expected"),
    c(b$BC_IMPACT, "surface\t", "area\t",
      "impact.tsv: the header is not the expected"),
    c(b$BC_IMPACT, "Validator\t", "Google matcher\t",
      "impact.tsv: surface twice"),
    c(b$BC_IMPACT, "\tno decision\t", "\t\t", "impact.tsv: an empty field"),
    c(b$BC_IMPACT, "\tnot measured\t", "\tnone\t",
      "impact.tsv: unknown effect: none"),
    c(b$BC_PAGE, "<!-- generated: open -->", "<!-- generated -->",
      "block open needs one start and one end marker"),
    c(b$BC_PAGE, "<!-- end: open -->", "<!-- end: matrix -->",
      "block open needs one start and one end marker")
  )
  for (case in cases) {
    root <- b_copy()
    b_edit(root, case[[1L]], function(x) {
      at <- grep(case[[2L]], x, fixed = TRUE)[[1L]]
      x[[at]] <- sub(case[[2L]], case[[3L]], x[[at]], fixed = TRUE)
      x
    })
    expect_error(b_check(root), case[[4L]], fixed = TRUE)
  }
  expect_error(b$bc_main("--chekc", b_root), "unknown argument: --chekc",
               fixed = TRUE)
})

test_that("a vendored library the replay did not run stops the build", {
  vendored <- function(x) file.path(b$BC_VENDOR, x, "MANIFEST.dcf")
  cases <- list(
    c(vendored("robotstxtbing"), "payload.22ba1b6", "payload.32ba1b6",
      "vendored bing"),
    c(vendored("robotstxtyandex"), "payload.4cd80fe", "payload.5cd80fe",
      "vendored yandex"),
    c("inst/NOTICE", "22b355ff", "32b355ff", "vendored google"),
    c(b$BC_IMPACT, "commit dd5063b", "commit dd5063c", "the new Bing backend")
  )
  for (case in cases) {
    root <- b_copy()
    b_edit(root, case[[1L]],
           function(x) sub(case[[2L]], case[[3L]], x, fixed = TRUE))
    expect_error(b_check(root), case[[4L]], fixed = TRUE)
  }
})

# --- Paths named in the pages -----------------------------------------------

# The relative links of a page, and the paths in its inline code that start at
# the package root or are a bare test file, without those that exist: a tracked
# file or folder, or a pattern that matches one.
b_missing <- function(text, tracked) {
  text <- paste(text, collapse = "\n")
  found <- function(pattern) {
    regmatches(text, gregexpr(pattern, text, perl = TRUE))[[1L]]
  }
  links <- sub("#.*$", "", found("(?<=\\]\\()[^):]+(?=\\))"))
  links <- links[nzchar(links)]
  up <- startsWith(links, "../")
  links <- ifelse(up, substring(links, 4L), file.path("design", links))
  code <- found(paste0(
    "(?<=`)(?:R|src|inst|tests|dev|design|data-raw)/[^` ]+(?=`)"
  ))
  bare <- found("(?<=`)test-[^`/ ]+\\.R(?=`)")
  paths <- unique(c(links, code, if (length(bare) > 0L) {
    file.path("tests", "testthat", bare)
  }))
  exists <- vapply(paths, function(p) {
    any(grepl(utils::glob2rx(p), tracked)) ||
      any(startsWith(tracked, paste0(sub("/$", "", p), "/")))
  }, logical(1L))
  paths[!exists]
}

b_tracked <- system2("git", c("-C", shQuote(b_root), "ls-files"),
                     stdout = TRUE)
b_pages <- c("backend-comparison.md", "engine-disagreements.md",
             "backend-alignment.md")

test_that("every path the pages name exists", {
  for (page in b_pages) {
    text <- readLines(file.path(b_root, "design", page), encoding = "UTF-8")
    expect_identical(b_missing(text, b_tracked), character(), label = page)
  }
})

test_that("a deleted file and a broken link are found", {
  text <- c("see `tests/testthat/test-precedence-ties-kbrzbccu.R`",
            "and [a page](no-such-page.md#part), `test-gone.R`",
            "but `inst/yandex-corpus/bodies/*.bin` and `dev/union-replay/`")
  expect_setequal(b_missing(text, b_tracked), c(
    "tests/testthat/test-precedence-ties-kbrzbccu.R", "design/no-such-page.md",
    "tests/testthat/test-gone.R"
  ))
})
