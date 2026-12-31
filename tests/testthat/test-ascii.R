# ascii_lower() gives what chartr() gives, in time in line with the length of
# the text (#231). The tests of sitemapr's R/ascii.R.

skip_on_cran()

ascii_chartr <- function(x, from = LETTERS, to = letters) {
  chartr(paste(from, collapse = ""), paste(to, collapse = ""), x)
}

test_that("only ASCII letters change case", {
  expect_identical(ascii_lower("Text/HTML; Charset=UTF-8"),
                   "text/html; charset=utf-8")
  expect_identical(ascii_lower(paste(LETTERS, collapse = "")),
                   paste(letters, collapse = ""))
  # The Turkish dotless and dotted I among them.
  others <- intToUtf8(c(0xC4, 0x131, 0x130, 0xE4), multiple = TRUE)
  expect_identical(ascii_lower(others), others)
  expect_identical(ascii_lower(c("ICANN", NA)), c("icann", NA))
})

test_that("input that is no text gives what chartr() gives", {
  for (x in list(NULL, character(), NA, NA_character_, 1:3,
                 factor(c("Ab", "C")))) {
    expect_identical(ascii_lower(x), ascii_chartr(x))
  }
  expect_identical(ascii_lower(NULL), character())
})

test_that("a long text gives what chartr() gives", {
  long <- strrep("\u00c4 zZ@[`{\u0130\U1F600", 100)
  latin1 <- strrep("\xc4Zz", 500)
  Encoding(latin1) <- "latin1"
  unmarked <- long
  Encoding(unmarked) <- "unknown"
  x <- c(a = long, b = NA, c = "", d = "Zz", e = latin1, f = long)
  x <- structure(x, class = "text", note = "kept")
  low <- ascii_lower(x)
  up <- ascii_case(x, letters, LETTERS)
  expect_identical(low, ascii_chartr(x))
  expect_identical(up, ascii_chartr(x, letters, LETTERS))
  # identical() reads the same text in two encodings as equal.
  expect_identical(Encoding(low), Encoding(ascii_chartr(x)))
  expect_identical(Encoding(up), Encoding(ascii_chartr(x, letters, LETTERS)))
  expect_identical(ascii_lower(factor(long)), ascii_chartr(long))

  # An unmarked element beside a marked one is an error in some C sessions.
  fold <- function(f, x) tryCatch(f(x), error = conditionMessage)
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(Sys.setlocale("LC_CTYPE", old))
  Sys.setlocale("LC_CTYPE", "C")
  expect_identical(fold(ascii_lower, c(long, unmarked)),
                   fold(ascii_chartr, c(long, unmarked)))
  Sys.setlocale("LC_CTYPE", old)

  # Text that chartr() refuses is refused still.
  invalid <- paste0(strrep("Z", 2000), "\xff")
  Encoding(invalid) <- "UTF-8"
  expect_error(ascii_lower(c(long, invalid)))
  expect_error(ascii_lower(paste0(long, "\uffff")))
})

test_that("a long text outside ASCII changes case in linear time", {
  long <- function(n) strrep("\u00fcA", n)
  expect_identical(expect_linear_time(ascii_lower, long, 2e5),
                   strrep("\u00fca", 2e5))
})
