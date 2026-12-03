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
  "Agent" = NULL, "Alwo" = NULL, "a" = NULL,
  "Disаllow" = NULL, "​Disallow" = NULL, "Disallow " = NULL
)

test_that("validation_near_miss_key() output is pinned over a key table", {
  for (key in names(nmk_pins)) {
    expect_identical(validation_near_miss_key(key), nmk_pins[[key]],
                     label = key)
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
