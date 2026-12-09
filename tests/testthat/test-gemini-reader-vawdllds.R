# Gemini's user fetcher (ROBO-vawdllds): GoogleAgent-URLContext, bound by a
# `Google-Extended` group, else `*` (agent-view-research rendering/google.md,
# "Which robots.txt group binds Gemini's fetcher", and
# access-and-blocklists/robots-bindings/bindings.tsv's gemini rows).
#
# Every body is synthetic, on example.com, rebuilt from the probe shapes the
# record names (rl266, rl124, rl279 to rl282, rl96, and news-ai-access's
# own-site file of 2026-11-20); the lab files are not in this repository.

gm_url <- c("https://example.com/dc/x", "https://example.com/ok/x")

# The probe shapes, each with `Disallow: /dc/` in the group under test.
gm_shapes <- list(
  a = "User-agent: Google-Extended\nDisallow: /dc/\n",
  b = "User-agent: *\nDisallow: /dc/\n",
  c = "User-agent: GoogleAgent-URLContext\nDisallow: /dc/\n",
  d = "User-agent: Google-Agent\nDisallow: /dc/\n",
  e = "User-agent: Google\nDisallow: /dc/\n",
  f = "User-agent: google-extended\nDisallow: /dc/\n",
  g = paste0(
    "User-agent: GoogleAgent-URLContext\nDisallow: /ok/\n\n",
    "User-agent: Google-Extended\nDisallow: /dc/\n"
  ),
  h = "User-agent: OAI-SearchBot\nUser-agent: Claude-User\nDisallow: /dc/\n"
)

# What the plain google reading of the `Google-Extended` token gives on
# each shape: the decision on `/dc/x` and `/ok/x`, and the group that
# decided. `*` is the group token where no group names the token, a `*`
# group or not (exact_else_wildcard).
gm_expected <- list(
  a = list(c("disallow", "allow"), "Google-Extended"),
  b = list(c("disallow", "allow"), "*"),
  c = list(c("allow", "allow"), "*"),
  d = list(c("allow", "allow"), "*"),
  e = list(c("allow", "allow"), "*"),
  f = list(c("disallow", "allow"), "Google-Extended"),
  g = list(c("disallow", "allow"), "Google-Extended"),
  h = list(c("allow", "allow"), "*")
)

gm_google <- function(body) {
  robots_evaluate_text_v1(
    body, gm_url, "Google-Extended", "google", "google",
    url_normalization = "none"
  )$results
}

test_that("the plain google reading of Google-Extended on the probe shapes", {
  for (k in names(gm_shapes)) {
    r <- gm_google(gm_shapes[[k]])
    expect_identical(r$url_decision, gm_expected[[k]][[1L]], info = k)
    expect_identical(r$group_token, rep(gm_expected[[k]][[2L]], 2L),
                     info = k)
    expect_identical(r$group_selection, rep("exact_else_wildcard", 2L),
                     info = k)
  }
})

test_that("gemini is not a reader yet", {
  expect_error(
    robots_evaluate_text_v1(gm_shapes$a, gm_url, reader = "gemini"),
    class = "robotstxtr_invalid_reader"
  )
  expect_false("gemini" %in% engine_readers_ids_v1())
  expect_false("gemini" %in% agent_preset_ids_v1())
})

test_that("the encoded `/` note of the agent readers is pinned", {
  behaviors <- robots_engine_contract_v1()$readers$behaviors
  note <- behaviors$note[behaviors$behavior == "encoded_slash_in_path"]
  expect_identical(note, rep(paste(
    "an encoded `/` in the path (`%2f`, also in `%2e%2e%2f` and",
    "`..%2f`) is not decoded; only its hex digits are uppercased"
  ), 2L))
})
