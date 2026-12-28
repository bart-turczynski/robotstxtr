# Default displays hold no URL, caller text or error text (#25). Every input
# below carries a marker built on "leak", and no display may show one. The
# objects are built offline: a scripted server at the ssrfr boundary, or
# supplied text.

skip_on_cran()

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

# Messages name a file or document by its row (#83).

leak_big <- paste0("User-agent: *\nDisallow: /a\n#", strrep("x", 500001L))

leak_compare <- function(...) {
  robots_compare_documents(..., tokens = "Claude-User", urls = leak_url,
                           derive_probes = FALSE)
}

test_that("the claude refusal warning gives evidence rows, not source ids", {
  local_fake_ssrfr(function(req) {
    small <- grepl("small", req$url, fixed = TRUE)
    fake_response(200L, body = if (small) "" else leak_big)
  })
  engine <- function(urls) {
    w <- expect_warning(
      x <- robots_evaluate_url_v1(urls, robots_product_token = "Claude-User",
                                  reader = "claude"),
      class = "robotstxtr_claude_host_refused"
    )
    refused <- x$evidence$source_id %in%
      x$results$source_id[!is.na(x$results$policy_note)]
    list(message = conditionMessage(w), rows = which(refused))
  }
  one <- engine(c("https://small.example/", leak_url, leak_url))
  expect_identical(one$rows, 2L)
  expect_match(
    one$message,
    "host of the robots.txt file in evidence row 2 (500,029 bytes), over its",
    fixed = TRUE
  )
  two <- engine(c(leak_url, "https://small.example/", "https://leak2.example"))
  expect_identical(two$rows, c(1L, 3L))
  expect_match(
    two$message,
    paste("hosts of the robots.txt files in evidence rows 1 (500,029 bytes),",
          "3 (500,029 bytes), over its"),
    fixed = TRUE
  )
  text <- expect_warning(
    robots_evaluate_text_v1(leak_big, leak_url, "Claude-User",
                            reader = "claude", source_id = "leaksource"),
    "evidence row 1 (500,029 bytes)", fixed = TRUE,
    class = "robotstxtr_claude_host_refused"
  )
  expect_no_match(c(one$message, two$message, conditionMessage(text)), "leak")
})

test_that("a comparison's claude warning gives document rows, not IDs", {
  docs <- data.frame(
    document_id = c("leakdoc1", "leakdoc2", "leakdoc3", "leakdoc4"),
    text = c(leak_big, "User-agent: *\n", leak_big, paste0(leak_big, "y")),
    order = 1:4
  )
  w <- expect_warning(leak_compare(docs, readers = "claude"),
                      class = "robotstxtr_claude_host_refused")
  expect_match(
    conditionMessage(w),
    paste("so the claude cells of document rows 1, 3 (500,029 bytes);",
          "document row 4 (500,030 bytes) read that policy outcome"),
    fixed = TRUE
  )
  expect_no_match(conditionMessage(w), "leak")
})

test_that("the unordered warning gives document rows, not sets or hosts", {
  local_fake_ssrfr(function(req) fake_response(200L, body = "User-agent: *\n"))
  unordered <- function(url, set) {
    n <- length(url)
    docs <- data.frame(document_id = paste0("leakdoc", seq_len(n)), url = url,
                       comparison_set = set)
    w <- expect_warning(
      leak_compare(docs, readers = "google", max_requests = 10,
                   pairs = data.frame(from_document_id = "leakdoc1",
                                      to_document_id = "leakdoc2")),
      class = "robotstxtr_recurrence_unordered"
    )
    expect_no_match(conditionMessage(w), "leak|https?:")
    conditionMessage(w)
  }
  expect_identical(
    unordered(rep(leak_url, 2L), "leakset"),
    paste("body_returning was not computed for the set and scope of document",
          "row 1: its documents have no usable order (a missing or tied",
          "`order`).")
  )
  # The sets sort against the rows, which come in input order all the same.
  expect_identical(
    unordered(rep(leak_url, 4L), c("leakz", "leakz", "leaka", "leaka")),
    paste("body_returning was not computed for the sets and scopes of",
          "document rows 1, 3: their documents have no usable order (a",
          "missing or tied `order`).")
  )
})

test_that("errors about a document give its row, not its ID", {
  fails <- function(id, order, class) {
    docs <- data.frame(document_id = id, text = "User-agent: *\n",
                       order = order)
    err <- expect_error(leak_compare(docs, readers = "google"), class = class)
    expect_no_match(conditionMessage(err), "leak")
    conditionMessage(err)
  }
  ids <- c("leakdoc1", "leakdoc2", "leakdoc3")
  expect_match(
    fails(ids, c(1, NA, 2), "robotstxtr_ambiguous_order"),
    paste("^Ambiguous order: document row 2 shares its comparison set and",
          "scope with another document and has no `order`\\.")
  )
  expect_match(fails(ids, c(1, 2, 1), "robotstxtr_ambiguous_order"),
               "document row 3 shares .* has a tied `order`\\.")
  expect_match(
    fails(c("leakdoc1", "leakdoc2", "leakdoc1"), 1:3,
          "robotstxtr_invalid_documents"),
    "`document_id` on row 3 repeats an earlier row.", fixed = TRUE
  )
})

test_that("an ssrfr defect keeps its text in the error's detail field", {
  local_fake_ssrfr(function(req) {
    stop(structure(class = c("ssrfr_error", "error", "condition"),
                   list(message = paste("defect at", req$url), call = NULL)))
  })
  err <- expect_error(robots_fetch(leak_url),
                      class = "robotstxtr_acquisition_error")
  expect_identical(
    conditionMessage(err),
    paste("ssrfr refused the acquisition request. Its own message is in the",
          "error's `detail` field.")
  )
  expect_match(err$detail, "leakhost.example/robots.txt", fixed = TRUE)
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

test_that("the hint names the destination tables a call added", {
  x <- leak_objects()
  last <- function(x) {
    grep("^URLs and other", capture.output(print(x)), value = TRUE)
  }
  expect_match(last(x$fetches), "$destinations, $destination_map",
               fixed = TRUE)
  expect_match(
    last(x$validation_url),
    "$destination_documents, $destination_diagnostics, $destination_map",
    fixed = TRUE
  )
  expect_no_match(last(x$decisions), "destination")
  expect_match(capture.output(print(x$fetches)),
               "To print $robots or $destinations without the files: x$robots[",
               fixed = TRUE, all = FALSE)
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

test_that("the hint for a table with files prints no file (#147)", {
  file <- paste0("User-agent: *\n", strrep("# 0123456789\n", 39000L))
  local_fake_ssrfr(function(req) fake_response(200L, body = file))
  urls <- c("https://a.test/", "https://b.test/")
  objects <- list(
    robots = robots_fetch(urls),
    # nolint next: duplicate_argument_linter. The name is the table's.
    robots = allowed_by_robots_url(urls, "examplebot"),
    evidence = robots_evaluate_text_v1(
      file, urls, "examplebot", "google", "google"
    ),
    observations = robots_compare_fetches(urls, max_requests = 2L),
    documents = robots_compare_documents(
      data.frame(document_id = c("a", "b"), url = urls, order = 1:2),
      tokens = "examplebot", readers = "google", max_requests = 2L
    )
  )
  for (i in seq_along(objects)) {
    x <- objects[[i]]
    table <- names(objects)[[i]]
    hint <- grep("^To print", capture.output(print(x)), value = TRUE)
    expect_length(hint, 1L)
    expect_match(hint, paste0("$", table, " without"), fixed = TRUE)
    shown <- capture.output(
      print(eval(str2lang(sub("^.*the files: ", "", hint))))
    )
    expect_lt(sum(nchar(shown)), 20000L)
  }
  # No file, no such line.
  refused <- robots_fetch("http://127.0.0.1/")
  expect_no_match(capture.output(print(refused)), "To print")
})

test_that("a result with a table taken out says so when shown (#147)", {
  local_fake_ssrfr(function(req) fake_response(200L, body = "User-agent: *\n"))
  fetches <- robots_fetch("https://a.test/")
  x <- fetches
  x$robots <- NULL
  expect_identical(format(x), "<robots_fetches>: 1 input, no $robots table")
  shown <- capture.output(print(x))
  expect_match(shown, "see [$]map$", all = FALSE)
  expect_no_match(shown, "To print")
  # Every table of every object, one at a time and all together.
  for (x in leak_objects()) {
    for (table in c(as.list(names(x)), list(names(x)))) {
      cut <- x
      cut[table] <- NULL
      class(cut) <- class(x)
      expect_no_error(capture.output(print(cut), str(cut)))
      expect_length(format(cut), 1L)
    }
  }
})
