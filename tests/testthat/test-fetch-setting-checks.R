# The fetch settings as one value (R/fetch-settings.R): the constructor is
# strict, acquire_robots() refuses an incomplete value before any request, and
# each entry point checks its arguments in its own fixed order. The direct
# calls are at the two modules' entry points (design/test-refactor-spec.md,
# "Internal `:::` calls").

fs_values <- function() {
  list(
    timeout = 8, max_bytes = 4096L, fetch_user_agent = "bot/1",
    ssrf_guard = TRUE, safety_level = "strict",
    fetch_allow_ranges = "10.0.0.0/8", redirect_limit = 4L,
    connect_timeout = 2
  )
}

# --- The value ----------------------------------------------------------------

test_that("the constructor needs every argument and returns those fields", {
  values <- fs_values()
  settings <- do.call(new_fetch_settings, values)
  expect_identical(settings, values)
  for (field in names(values)) {
    expect_error(
      do.call(new_fetch_settings, values[names(values) != field]),
      field, fixed = TRUE, info = field
    )
  }
  # The two public NULL defaults become the values the fetch uses.
  values["fetch_user_agent"] <- list(NULL)
  values["connect_timeout"] <- list(NULL)
  settings <- do.call(new_fetch_settings, values)
  expect_match(settings$fetch_user_agent, "^robotstxtr/[0-9.]+$")
  expect_identical(settings$connect_timeout, 3)
  expect_named(settings, names(values))
})

test_that("an incomplete settings value stops before any request", {
  local_no_hop()
  refused <- function(settings, info) {
    expect_error(
      acquire_robots("http://a/robots.txt", settings),
      class = "robotstxtr_acquisition_invariant", info = info
    )
  }
  values <- fs_values()
  for (field in names(values)) {
    refused(values[names(values) != field], paste("without", field))
    null <- values
    null[field] <- list(NULL)
    refused(null, paste("NULL", field))
    twice <- c(values[names(values) != field], values[1L])
    refused(c(values, values[field]), paste("two of", field))
    if (field != "timeout") {
      refused(twice, paste("timeout for", field))
    }
  }
  refused(c(values, list(limit = 1)), "an unknown field")
  refused(unname(values), "no names")
  refused(unlist(values), "not a list")
  refused(NULL, "NULL")

  # No range to reopen is a value, not a gap.
  local_fake_ssrfr(fake_page())
  values$fetch_allow_ranges <- character()
  expect_identical(
    acquire_robots("http://a/robots.txt", values)$fetch_outcome, "fetched"
  )
})

# --- The order of the checks --------------------------------------------------

fs_calls <- list(
  robots_fetch = function(...) robots_fetch("http://a/x", ...),
  allowed_by_robots_url = function(...) {
    allowed_by_robots_url("http://a/x", "examplebot", ...)
  },
  robots_evaluate_url_v1 = function(...) {
    robots_evaluate_url_v1("http://a/x", "examplebot", "google", "google", ...)
  },
  robots_compare_fetches = function(...) {
    robots_compare_fetches("http://a/x", max_requests = 5, ...)
  },
  robots_compare_documents = function(...) {
    robots_compare_documents(
      data.frame(document_id = "a", url = "http://a/x"), "examplebot",
      max_requests = 5, ...
    )
  }
)

# The settings in the order each entry point checks them. The comparison
# functions take no `fetch_user_agent` or `ssrf_guard` of their own.
fs_order <- c("timeout", "redirect_limit", "connect_timeout",
              "fetch_user_agent", "max_bytes", "ssrf_guard", "safety_level",
              "fetch_allow_ranges")
fs_compare_order <- c("timeout", "max_bytes", "safety_level",
                      "fetch_allow_ranges", "redirect_limit",
                      "connect_timeout")
fs_order_of <- function(entry) {
  if (startsWith(entry, "robots_compare")) fs_compare_order else fs_order
}

test_that("the first bad setting in the order is the one reported", {
  local_no_hop()
  bad <- list(
    timeout = -1, redirect_limit = -1, connect_timeout = 0,
    fetch_user_agent = "", max_bytes = 0, ssrf_guard = NA,
    safety_level = "lax", fetch_allow_ranges = "x"
  )
  for (entry in names(fs_calls)) {
    order <- fs_order_of(entry)
    for (i in seq_along(order)) {
      # This one and every later one are bad; all before it are fine.
      expect_error(
        do.call(fs_calls[[entry]], bad[rev(order[i:length(order)])]),
        class = paste0("robotstxtr_invalid_", order[[i]]),
        info = paste(entry, order[[i]])
      )
    }
  }
  # Between the user agent and the byte limit, in every entry point that
  # takes both; the URL and the token are checked where they always were.
  both <- bad[c("max_bytes", "fetch_user_agent")]
  for (entry in names(fs_calls)[1:3]) {
    expect_error(do.call(fs_calls[[entry]], both),
                 class = "robotstxtr_invalid_fetch_user_agent", info = entry)
  }
  v1 <- function(url, token) {
    do.call(robots_evaluate_url_v1,
            c(list(url, token, "google", "google"), both))
  }
  expect_error(v1(5, "examplebot"), class = "robotstxtr_invalid_url_type")
  expect_error(v1("http://a/x", 5),
               class = "robotstxtr_invalid_fetch_user_agent")
})

test_that("a caller's expressions run in the order of the checks", {
  local_fake_ssrfr(fake_page())
  for (entry in names(fs_calls)) {
    seen <- new.env(parent = emptyenv())
    note <- function(name, value) {
      seen$names <- c(seen$names, name)
      value
    }
    order <- fs_order_of(entry)
    args <- lapply(order, function(name) {
      bquote(note(.(name), .(fs_values()[[name]])))
    })
    names(args) <- order
    eval(as.call(c(fs_calls[[entry]], args[rev(order)])))
    expect_identical(seen$names, order, info = entry)
  }
})
