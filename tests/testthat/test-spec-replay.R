skip_if_not_installed("jsonlite")
source(file.path(spec_dir(), "adapter.R"), local = TRUE)

pilot <- spec_read_json(file.path(spec_dir(), "families",
                                  "group-boundaries.json"))
mutations <- spec_read_json(file.path(spec_dir(), "replay-mutations.json"))

pilot_fields <- function(reader) {
  c("decision", "reason", "group_token", "matched_line",
    if (reader != "rfc9309") "groups")
}

pilot_key <- function(case) paste(case$variant, case$reader, sep = ":")

pilot_check_body <- function(body, family) {
  path <- tempfile("pilot-body-")
  on.exit(unlink(path))
  writeBin(body, path)
  if (getRversion() >= "4.5.0") {
    stopifnot(identical(spec_sha256_file(path), family$sha256))
  } else {
    # Older tools has only MD5. Pin the same fixture without a new dependency.
    stopifnot(identical(unname(tools::md5sum(path)),
                        "38bee17c5ea1f3767cb13f73b731ecf4"))
  }
}

# Pin the scope independently of the response stream. Validate all assertions
# before constructing even the first request.
pilot_requests <- function(family) {
  readers <- c("bing", "google", "rfc9309")
  variants <- c("original", "adjacent", "public", "public-adjacent")
  ids <- vapply(family$cases, pilot_key, character(1L))
  stopifnot(
    family$version == "1", family$recipe == "rfc3986",
    identical(vapply(family$variants, "[[", character(1L), "id"), variants),
    !anyDuplicated(ids),
    setequal(ids, as.vector(outer(variants, readers, paste, sep = ":")))
  )
  for (case in family$cases) {
    fields <- pilot_fields(case$reader)
    stopifnot(
      setequal(names(case), c("variant", "reader", "source", fields)),
      !anyDuplicated(names(case)),
      identical(family$profiles[[case$reader]]$inventory, "groups" %in% fields),
      spec_type_ok(case$decision, "string"),
      case$decision %in% c("allow", "disallow", "non-decision"),
      spec_type_ok(case$reason, "string"), nzchar(case$reason),
      is.null(case$group_token) ||
        (spec_type_ok(case$group_token, "string") && nzchar(case$group_token)),
      is.null(case$matched_line) ||
        (spec_is_integer(case$matched_line) && case$matched_line > 0),
      spec_type_ok(family$evidence[[case$source]], "string")
    )
    if ("groups" %in% fields) {
      stopifnot(spec_is_array(case$groups))
      for (group in case$groups) {
        stopifnot(spec_is_array(group), length(group) > 0L,
                  all(vapply(group, spec_is_integer, logical(1L))),
                  all(unlist(group) > 0))
      }
    }
  }

  inputs <- Filter(function(x) identical(x$id, family$input), spec_read_cases())
  stopifnot(length(inputs) == 1L, !"body_gen" %in% names(inputs[[1L]]))
  input <- inputs[[1L]]
  body <- replay_bytes(input$body_hex)
  pilot_check_body(body, family)
  lf <- which(body == as.raw(10L))
  stopifnot(identical(lf, c(20L, 36L, 50L, 69L)),
            identical(input$user_agent, "bingbot"),
            identical(input$target, "https://example.com/private"))
  lapply(seq_along(ids), function(i) {
    case <- family$cases[[i]]
    edit <- family$variants[[match(case$variant, variants)]]
    bytes <- body
    if ("delete_line" %in% names(edit)) {
      stopifnot(identical(edit$delete_line, 2L))
      bytes <- body[-seq.int(lf[1L] + 1L, lf[2L])]
    }
    list(version = "1", id = paste0("r", i), reader = case$reader,
         token = input$user_agent, recipe = family$recipe,
         url = if (is.null(edit$url)) input$target else edit$url,
         body_hex = paste(as.character(bytes), collapse = ""))
  })
}

pilot_compare <- function(family, requests, actual, trace) {
  ids <- vapply(requests, "[[", character(1L), "id")
  got <- vapply(actual, "[[", character(1L), "id")
  stopifnot(length(ids) > 0L, length(ids) == length(family$cases),
            !anyDuplicated(got), setequal(ids, got))
  errors <- character()
  for (i in seq_along(ids)) {
    case <- family$cases[[i]]
    row <- actual[[match(ids[i], got)]]
    stopifnot(identical(row$version, "1"), !anyDuplicated(names(row)))
    fields <- if (trace) pilot_fields(case$reader) else "decision"
    for (field in fields) {
      if (!field %in% names(row) || !identical(row[[field]], case[[field]])) {
        errors <- c(errors, paste(pilot_key(case), field))
      }
    }
  }
  errors
}

test_that("both replay scopes reject the shared mutations", {
  requests <- pilot_requests(pilot)
  actual <- lapply(requests, function(request) {
    jsonlite::parse_json(replay_json(replay_adapter(request)),
                         simplifyVector = FALSE)
  })
  check <- function(rows, trace) pilot_compare(pilot, requests, rows, trace)
  expect_identical(check(rev(actual), FALSE), character())
  expect_identical(check(rev(actual), TRUE), character())
  expect_error(check(actual[-1L], TRUE))
  expect_error(check(c(actual, actual[1L]), FALSE))
  extra <- actual[[1L]]
  extra$id <- "extra"
  expect_error(check(c(actual, list(extra)), TRUE))

  ids <- vapply(pilot$cases, pilot_key, character(1L))
  i <- match(pilot_key(mutations), ids)
  for (change in mutations$mutations) {
    rows <- actual
    for (key in names(change$set)) rows[[i]][[key]] <- change$set[[key]]
    if (!is.null(change$omit)) rows[[i]][[change$omit]] <- NULL
    expect_identical(length(check(rows, FALSE)) > 0L,
                     change$fails == "decision", info = change$name)
    expect_true(length(check(rows, TRUE)) > 0L, info = change$name)
  }
})

test_that("a missing group is explicit in the replay trace", {
  family <- pilot
  family$cases[[1L]]["group_token"] <- list(NULL)
  expect_length(pilot_requests(family), length(pilot$cases))
  family$cases[[1L]]$group_token <- NULL
  expect_error(pilot_requests(family))
  family$cases[[1L]]$group_token <- ""
  expect_error(pilot_requests(family))
})

test_that("invalid scopes fail before dispatch", {
  bad <- pilot
  bad$cases[[1L]]$decision <- NULL
  expect_error(pilot_requests(bad))
  bad <- pilot
  bad$cases[[1L]]$matched_line <- NULL
  expect_error(pilot_requests(bad))
  bad <- pilot
  bad$cases[[2L]] <- bad$cases[[1L]]
  expect_error(pilot_requests(bad))
  bad$cases <- list()
  expect_error(pilot_requests(bad))
})

test_that("body hex preserves empty and malformed document bytes", {
  expect_identical(replay_bytes(""), raw())
  expect_identical(replay_bytes("00FF800d0a"), as.raw(c(0, 255, 128, 13, 10)))
  for (bad in list(NULL, 10, "a", "0g", "00 ", "ff\n")) {
    expect_error(replay_bytes(bad), "invalid body_hex")
  }
})

test_that("a same-length edit to Crawl-delay invalidates the input pin", {
  body <- replay_bytes(pilot_requests(pilot)[[1L]]$body_hex)
  body[35L] <- charToRaw("1")
  expect_error(pilot_check_body(body, pilot))
})
