# ROBO-zinrdljp: the near-miss matching is shared with the User-agent check.
# These pins hold validation_near_miss_key()'s output over a key table, as it
# stood before the shared helper; the refactor must leave every output
# unchanged. Keys of the ROBO-klmjfsvd fixtures, the spellings of the
# dispatch notes, and the edge inputs (non-ASCII, empty, over 10,000 bytes).

nmk_pins <- list(
  "User-agnet" = "user-agent", "USER-AGNET" = "user-agent",
  "Usr-agent" = "user-agent", "User--agent" = "user-agent",
  "user_agent" = "user-agent", "Usr-agnt" = "user-agent",
  "Allwo" = "allow", "Alow" = "allow", "//Allow" = "allow",
  "Disaloow" = "disallow", "DISALLOOW" = "disallow", "Disallw" = "disallow",
  "Dsalow" = "disallow", "/Disallow" = "disallow", "Disavow" = "disallow",
  "///Disallow" = "disallow", "1Disallow" = "disallow", "Deny" = "disallow",
  "DENY" = "disallow",
  "isallow" = "disallow", "Dallow" = NULL, "Sallow" = NULL, "Iallow" = NULL,
  "Callow" = "allow", "Hallow" = "allow", "deny" = "disallow",
  "/Deny" = NULL,
  "Allow" = "allow", "allow" = "allow", "Disallow" = "disallow",
  "DISALLOW" = "disallow", "User-agent" = "user-agent",
  "Usr-agt" = NULL, "Dsalw" = NULL, "Denyall" = NULL, "Foo" = NULL,
  "Agent" = NULL, "Alwo" = NULL, "a" = NULL
)

test_that("validation_near_miss_key() output is pinned over a key table", {
  for (key in names(nmk_pins)) {
    expect_identical(validation_near_miss_key(key), nmk_pins[[key]],
                     label = key)
  }
})

test_that("non-ASCII keys are NULL, built at run time", {
  # Built with intToUtf8(), so no non-ASCII name or literal sits in the
  # source: R would translate such a name to the native encoding (see the
  # ROBO-klmjfsvd fixtures).
  keys <- c(
    intToUtf8(c(0x44, 0x69, 0x73, 0x0430, 0x6c, 0x6c, 0x6f, 0x77)),
    intToUtf8(c(0x200b, 0x44, 0x69, 0x73, 0x61, 0x6c, 0x6c, 0x6f, 0x77)),
    paste0("Disallow", intToUtf8(0x00a0))
  )
  for (key in keys) {
    expect_null(validation_near_miss_key(key))
  }
})

test_that("the edge keys: empty, over 10,000 bytes, leading slashes", {
  expect_null(validation_near_miss_key(""))
  expect_null(validation_near_miss_key(strrep("a", 10001L)))
  # Past the length guard, the leading non-letters are still stripped first.
  expect_identical(
    validation_near_miss_key(paste0(strrep("/", 10000L), "Allow")),
    "allow"
  )
})

# The shared match, by its own settings (the key check uses the defaults
# except for its budgets).
test_that("fold_separators drops -, _, . and spaces from both sides", {
  expect_identical(
    validation_near_miss("Chatgpt_user", "ChatGPT-User", budget = 0L,
                         fold_separators = TRUE),
    "ChatGPT-User"
  )
  expect_identical(
    validation_near_miss("Chatgpt.user", "ChatGPT-User", budget = 0L,
                         fold_separators = TRUE),
    "ChatGPT-User"
  )
  expect_identical(
    validation_near_miss("OAI SearchBot", "OAI-SearchBot", budget = 0L,
                         fold_separators = TRUE),
    "OAI-SearchBot"
  )
  expect_null(validation_near_miss("Chatgpt_user", "ChatGPT-User",
                                   budget = 0L))
})

test_that("first_char keeps a near miss with another first byte out", {
  expect_identical(
    validation_near_miss("xAI-SearchBot", "OAI-SearchBot", budget = 1L,
                         fold_separators = TRUE),
    "OAI-SearchBot"
  )
  expect_null(validation_near_miss("xAI-SearchBot", "OAI-SearchBot",
                                   budget = 1L, fold_separators = TRUE,
                                   first_char = TRUE))
})

test_that("an adjacent swap is one edit, so budget 1 takes it", {
  expect_identical(validation_near_miss("Bingbto", "bingbot", budget = 1L),
                   "bingbot")
  expect_null(validation_near_miss("Bingbto", "bingbot", budget = 0L))
})

test_that("a scalar budget applies to every target", {
  expect_identical(
    validation_near_miss("Alow", c("allow", "disallow", "user-agent"),
                         budget = 1L),
    "allow"
  )
})

test_that("a first_char never counts a value folded to nothing", {
  expect_null(validation_near_miss("---", c("a", "bb2"),
                                   fold_separators = TRUE, first_char = TRUE))
})

test_that("a first_char never counts an empty value", {
  expect_null(validation_near_miss("", c("a", "bb2"), first_char = TRUE))
})

test_that("a first_char never counts a target folded to nothing", {
  expect_null(validation_near_miss("a", "---", fold_separators = TRUE,
                                   first_char = TRUE))
})


test_that("a value in range of two targets resembles neither", {
  targets <- c("allow", "disallow")
  expect_null(validation_near_miss("Dallow", targets, budget = c(1L, 2L)))
  expect_identical(
    validation_near_miss("Callow", targets, budget = c(1L, 2L)),
    "allow"
  )
})

test_that("an invalid UTF-8 value is NULL, not an error", {
  # Built at run time, so no non-ASCII literal sits in the source. Without the
  # guard, chartr() fails on it in a UTF-8 locale; budget 1 takes it otherwise.
  invalid <- rawToChar(as.raw(c(0x61, 0x6c, 0x6c, 0x6f, 0x77, 0xff)))
  expect_null(validation_near_miss(invalid, "allow", budget = 1L))
})

test_that("a latin1-marked value is NULL, before any folding", {
  # Without the guard, a UTF-8 locale reads it as two bytes past "allow", so
  # budget 2 takes it (a C locale escapes it instead and misses the budget).
  latin1 <- rawToChar(as.raw(c(0x61, 0x6c, 0x6c, 0x6f, 0x77, 0xe9)))
  Encoding(latin1) <- "latin1"
  expect_null(validation_near_miss(latin1, "allow", budget = 2L))
})

test_that("a non-ASCII dash in a User-agent is NULL, not a near miss", {
  perplexity <- paste0("Perplexity", intToUtf8(0x2011), "User")
  expect_null(validation_near_miss(perplexity, "Perplexity-User", budget = 3L,
                                   fold_separators = TRUE))
})

test_that("a value out of the length budget never reaches the distance", {
  seen <- new.env()
  seen$calls <- 0L
  local_mocked_bindings(
    validation_osa_distance = function(a, b) {
      seen$calls <- seen$calls + 1L
      99L
    },
    .package = "robotstxtr"
  )
  # The mock is in effect: an in-range value reaches it once.
  expect_null(validation_near_miss("allow", "allow", budget = 1L))
  expect_identical(seen$calls, 1L)
  targets <- c("allow", "disallow", "user-agent")
  expect_null(validation_near_miss(strrep("a", 10001L), targets,
                                   budget = c(1L, 2L, 2L)))
  expect_identical(seen$calls, 1L)
})
