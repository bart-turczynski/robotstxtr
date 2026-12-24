# Default displays hold no URL, caller text or error text (#25). Every input
# below carries a marker built on "leak", and no display may show one. The
# objects are built offline: a scripted server at the ssrfr boundary, or
# supplied text.

leak_url <-
  "https://leakuser:leakpass@leakhost.example/leakpath?leakquery=1#leakfrag"

leak_objects <- function() {
  local_fake_ssrfr(function(req) {
    if (endsWith(req$url, "/robots.txt")) {
      return(fake_response(302L, headers = list(
        Location = "https://leaktarget.example/leakhop?leakhopquery=1#leakend"
      )))
    }
    fake_response(200L, headers = list("Content-Type" = "text/leaktype"),
                  body = "User-agent: *\nDisallow: /leakrule\nleakfield: x\n")
  })
  body <- "User-agent: leakbot\nDisallow: /leakpath\nleakfield: x\n"
  # An invalid URL, a repeated origin and more rows than a preview shows.
  urls <- c(leak_url, "leakinvalid", paste0(leak_url, 1:10))
  fetches <- robots_fetch(urls, destination_robots = TRUE)
  out <- list(
    fetches = fetches,
    decisions = allowed_by_robots_url(urls, "leakbot"),
    supplied = allowed_by_robots_text(body, urls, "leakbot"),
    engine = robots_evaluate_text_v1(
      body, urls, robots_product_token = "leakbot",
      robots_policy_ruleset = "google", matcher_backend = "google",
      source_id = "leaksource"
    ),
    engine_url = robots_evaluate_url_v1(
      urls, robots_product_token = "leakbot",
      robots_policy_ruleset = "google", matcher_backend = "google"
    ),
    comparison = robots_compare_fetches(
      data.frame(url = c(leak_url, "leakinvalid"),
                 label = c("leaklabel1", "leaklabel2"),
                 fetch_user_agent = "leakagent"),
      max_requests = 10
    ),
    validation = robots_validate_text(body, source_id = "leaksource"),
    validation_url = robots_validate_url(urls, destination_robots = TRUE),
    documents = robots_compare_documents(
      data.frame(
        document_id = c("leakdoc1", "leakdoc2", "leakdoc3"),
        text = c(body, "User-agent: leakbot\nDisallow: /leakother\n", NA),
        url = c(NA, NA, leak_url), order = c(1, 2, NA),
        comparison_set = c("leakset", "leakset", "leakset2"),
        label = "leaklabel", fetch_user_agent = "leakagent"
      ),
      tokens = "leakbot", readers = "google", urls = leak_url,
      max_requests = 10
    )
  )
  # An error text the package does not write today, in every table that has
  # the column.
  lapply(out, function(x) {
    for (name in names(x)) {
      if (is.data.frame(x[[name]]) && "error_message" %in% names(x[[name]])) {
        x[[name]]$error_message <- rep("leakerror", nrow(x[[name]]))
      }
    }
    x
  })
}

test_that("no default display shows a URL, caller text or an error text", {
  objects <- leak_objects()
  for (name in names(objects)) {
    x <- objects[[name]]
    before <- serialize(x, NULL)
    # The fixture is live: the object does hold the markers.
    expect_match(paste(capture.output(print.default(unclass(x))),
                       collapse = "\n"), "leak", info = name)
    shown <- list(
      print = capture.output(returned <- withVisible(print(x))),
      format = format(x),
      str = capture.output(str(x)),
      summary = capture.output(print(summary(x))),
      list = capture.output(print(list(a = x, b = list(x)))),
      str_list = capture.output(str(list(a = x, b = list(x))))
    )
    for (how in names(shown)) {
      expect_gt(sum(nchar(shown[[how]])), 0L)
      expect_no_match(shown[[how]], "leak|https?:", ignore.case = TRUE,
                      info = paste(name, how))
    }
    expect_length(shown$format, 1L)
    expect_identical(shown$print[[1L]], shown$format)
    expect_identical(shown$str, paste0(" ", shown$format))
    expect_true(shown$format %in% shown$list)
    expect_match(shown$print, "not shown; see $", fixed = TRUE, all = FALSE)
    # Printing returns the object invisibly and changes nothing in it.
    expect_false(returned$visible)
    expect_identical(returned$value, x)
    expect_identical(serialize(x, NULL), before)
  }
})

test_that("the values stay readable and serializable", {
  x <- leak_objects()
  expect_identical(x$fetches$map$url[[1L]], leak_url)
  expect_identical(x$decisions$results$url[[1L]], leak_url)
  expect_match(x$fetches$robots$effective_url, "leaktarget")
  expect_identical(x$engine$evidence$source_id, "leaksource")
  expect_identical(x$comparison$observations$label,
                   c("leaklabel1", "leaklabel2"))
  expect_identical(x$documents$documents$document_id,
                   c("leakdoc1", "leakdoc2", "leakdoc3"))
  expect_identical(unserialize(serialize(x, NULL)), x)
  # A subset is a plain list: raw access, as `?robots_display` says.
  expect_type(head(x$fetches, 1L), "list")
  expect_null(attr(head(x$fetches, 1L), "class"))
})

test_that("a refusal note names its source by evidence row", {
  body <- paste0("User-agent: *\nDisallow: /a\n#", strrep("x", 500001L))
  expect_warning(
    x <- robots_evaluate_text_v1(
      body, leak_url, robots_product_token = "Claude-User",
      reader = "claude", source_id = "leaksource"
    ),
    class = "robotstxtr_claude_host_refused"
  )
  expect_match(x$results$policy_note, "refuses every URL")
  shown <- capture.output(print(x))
  expect_match(shown, "^Note \\(evidence row 1\\): Claude's API refuses",
               all = FALSE)
  expect_no_match(shown, "leak")
})

test_that("an empty result displays its header", {
  none <- character()
  objects <- list(
    robots_fetch(none), allowed_by_robots_text("", none, "bot"),
    robots_validate_url(none),
    robots_compare_fetches(data.frame(url = none), max_requests = 1),
    robots_compare_documents(
      data.frame(document_id = none, text = none), tokens = "bot"
    )
  )
  for (x in objects) {
    expect_identical(capture.output(print(x)), format(x))
  }
})

test_that("the last line names the destination tables a call added", {
  x <- leak_objects()
  last <- function(x) utils::tail(capture.output(print(x)), 1L)
  expect_match(last(x$fetches), "$destinations, $destination_map",
               fixed = TRUE)
  expect_match(
    last(x$validation_url),
    "$destination_documents, $destination_diagnostics, $destination_map",
    fixed = TRUE
  )
  expect_no_match(last(x$decisions), "destination")
})

test_that("an element a caller added to a comparison is not displayed", {
  x <- robots_compare_documents(
    data.frame(document_id = "a", text = "User-agent: *\n"), tokens = "bot"
  )
  plain <- capture.output(print(x))
  x$leaknote <- "leaktext"
  x$leaktable <- data.frame(leak = 1)
  expect_identical(capture.output(print(x)), plain)
})
