# A scripted server at the ssrfr boundary. The acquisition module reaches
# ssrfr only through acquire_prepare_hop() and acquire_fetch();
# local_fake_ssrfr() replaces those two, so a test drives the real hop loop,
# redirect rules and translation tables with no network and no DNS.
#
# What the fake keeps from ssrfr, so the loop sees what it would see live:
# - every hop is checked by ssrfr itself, through ssrf_inspect_url() under
#   the policy production built: scheme, userinfo, port, parse, address
#   literals, metadata names, and the downgrade of an https hop's redirect
#   (lifted by the policy's `allow_downgrade`, as ssrfr lifts it). A name is
#   not resolved, so "http://a/" passes.
# - a relative Location is resolved against the previous hop (WHATWG), and
#   the fragment dropped, as ssrfr's binding `url` is.
# - a 3xx past the policy's `max_redirects` is the "redirect-limit" refusal;
#   then more header fields than `max_header_fields` is a
#   "response-too-large" failure (`check = "header"`); a body over
#   `max_response_size` the same failure (`check = "decoded-bytes"`), unless
#   the policy's `truncate_body` keeps a 2xx body's first bytes as a response
#   marked `truncated`; and more than one Location field the
#   "protocol-error" failure with `check = "location"` (ssrfr under libcurl
#   older than 8.18; the loopback wire tests see whichever is linked).
#
# The handler is `function(req)`. `req` holds only what production chose:
# `req$url`, the URL of the hop production prepared, and `req$user_agent`,
# the User-Agent of the policy production built. It carries no method and no
# header fields: what goes on the wire (method, Authorization, Cookie,
# userinfo, cache validators) is asserted on a loopback webfakes server only,
# never on a value this fake would have to make up. The handler returns
# fake_response(), fake_failure() or fake_refusal().

fake_ascii_lower <- function(x) {
  chartr("ABCDEFGHIJKLMNOPQRSTUVWXYZ", "abcdefghijklmnopqrstuvwxyz", x)
}

fake_response <- function(status_code = 200L, url = NULL, headers = list(),
                          body = raw()) {
  if (is.null(body)) {
    body <- raw()
  }
  if (is.character(body)) {
    body <- charToRaw(paste(body, collapse = ""))
  }
  headers <- unlist(headers)
  if (is.null(headers)) {
    headers <- character()
  }
  names(headers) <- fake_ascii_lower(names(headers))
  structure(
    list(status = as.integer(status_code), headers = headers, body = body),
    class = "ssrfr_response"
  )
}

fake_outcome <- function(token, hop, detail, class) {
  structure(
    c(token, list(
      hop = as.integer(hop), host = NA_character_, address = NA_character_,
      url = NA_character_, detail = detail
    )),
    class = c(class, "ssrfr_outcome")
  )
}

fake_failure <- function(cause, ..., hop = 1L) {
  fake_outcome(list(cause = cause), hop, list(...), "ssrfr_failure")
}

fake_refusal <- function(code, ..., hop = 1L) {
  fake_outcome(list(code = code), hop, list(...), "ssrfr_refusal")
}

fake_prepare_hop <- function(url, policy, from = NULL) {
  base <- if (is.null(from)) NULL else from$url
  hop <- if (is.null(from)) 1L else from$hop + 1L
  inspection <- ssrfr::ssrf_inspect_url(url, policy, base = base)
  if (!is.na(inspection$code)) {
    return(fake_refusal(inspection$code, hop = hop))
  }
  target <- if (is.null(base)) {
    url
  } else {
    rurl::resolve_url(url, base, url_standard = "whatwg", output = "serialized")
  }
  state <- new.env(parent = emptyenv())
  state$status <- NULL
  state$location <- NULL
  state$location_count <- NULL
  structure(
    list(
      hop = hop, url = sub("#.*$", "", target), policy = policy, state = state
    ),
    class = "ssrfr_binding"
  )
}

fake_too_large <- function(res, binding) {
  fake_failure(
    "response-too-large",
    check = "decoded-bytes", limit = "max_response_size",
    status = res$status, observed_bytes = length(res$body),
    hop = binding$hop
  )
}

fake_fetch <- function(binding, handler) {
  res <- handler(list(
    url = binding$url, user_agent = binding$policy$user_agent
  ))
  if (inherits(res, "ssrfr_outcome")) {
    res$hop <- binding$hop
    return(res)
  }
  binding$state$status <- res$status
  if (res$status >= 300L && res$status <= 399L &&
        binding$hop - 1L >= binding$policy$max_redirects) {
    return(fake_refusal("redirect-limit", hop = binding$hop))
  }
  if (length(res$headers) > binding$policy$max_header_fields) {
    binding$state$status <- NULL
    return(fake_failure(
      "response-too-large",
      check = "header", limit = "max_header_fields", hop = binding$hop
    ))
  }
  limit <- binding$policy$max_response_size
  truncating <- isTRUE(binding$policy$truncate_body)
  if (length(res$body) > limit) {
    if (!truncating || res$status < 200L || res$status > 299L) {
      return(fake_too_large(res, binding))
    }
    res$observed_bytes <- as.numeric(length(res$body))
    res$body <- res$body[seq_len(limit)]
    res$truncated <- TRUE
  }
  locations <- unname(res$headers[names(res$headers) == "location"])
  binding$state$location_count <- length(locations)
  if (length(locations) == 1L) {
    binding$state$location <- locations[[1L]]
  }
  if (length(locations) > 1L) {
    return(fake_failure(
      "protocol-error", check = "location", hop = binding$hop
    ))
  }
  if (truncating && is.null(res$truncated)) {
    res$truncated <- FALSE
    res$observed_bytes <- as.numeric(length(res$body))
  }
  res
}

local_fake_ssrfr <- function(handler, env = parent.frame()) {
  testthat::local_mocked_bindings(
    acquire_prepare_hop = function(url, policy, request = NULL, from = NULL) {
      fake_prepare_hop(url, policy, from)
    },
    acquire_fetch = function(binding) fake_fetch(binding, handler),
    .package = "robotstxtr",
    .env = env
  )
}

# A handler that serves `routes` (a list of handlers keyed by the URL
# production requests) and records each requested URL in `seen$urls`. A URL
# with no route is an error, so a request production should not make fails
# the test that made it.
fake_router <- function(routes) {
  seen <- new.env(parent = emptyenv())
  seen$urls <- character()
  handler <- function(req) {
    seen$urls <- c(seen$urls, req$url)
    route <- routes[[req$url]]
    if (is.null(route)) {
      stop(sprintf("unexpected request URL in the fake: %s", req$url))
    }
    route(req)
  }
  list(handler = handler, seen = seen)
}

# Handlers for fake_router(): a redirect, and a response.
fake_moved <- function(to, status = 301L, ...) {
  headers <- list(Location = to, ...)
  force(status)
  function(req) fake_response(status, headers = headers)
}

fake_page <- function(body = "user-agent: *\ndisallow: /private\n",
                      status = 200L, headers = list()) {
  force(body)
  force(status)
  force(headers)
  function(req) fake_response(status, headers = headers, body = body)
}

# Replace the fetch half of the boundary with one that fails the test, while
# ssrfr itself still prepares (and so judges) every hop: for targets refused
# before any connection.
local_no_fetch <- function(env = parent.frame()) {
  testthat::local_mocked_bindings(
    acquire_fetch = function(binding) stop("must not fetch: ", binding$url),
    .package = "robotstxtr", .env = env
  )
}

# The whole boundary closed: not even a hop may be prepared, which is where
# ssrfr would resolve a name.
local_no_hop <- function(env = parent.frame()) {
  testthat::local_mocked_bindings(
    acquire_prepare_hop = function(url, ...) stop("must not prepare: ", url),
    .package = "robotstxtr", .env = env
  )
  local_no_fetch(env = env)
}

# A real server on 127.0.0.1, fetched through the real ssrfr. A test opens it
# with the public `fetch_allow_ranges = wire_ranges`; nothing is mocked.
# `routes` is keyed by path: each a list of `status`, `headers` (a name may
# repeat) and `body` (a string or raw bytes). Any other path answers 404.
# `requests()` gives what the server received, in order: each a list of
# `method`, `path`, `query` and `headers` (names in lower case).
wire_ranges <- "127.0.0.0/8"

local_wire_server <- function(routes, env = parent.frame()) {
  testthat::skip_if_not_installed("webfakes")
  log_dir <- tempfile("wire-log-")
  dir.create(log_dir)
  app <- webfakes::new_app()
  app$locals$routes <- routes
  app$locals$log_dir <- log_dir
  app$all(webfakes::new_regexp("^/"), function(req, res) {
    locals <- req$app$locals
    seen <- length(list.files(locals$log_dir))
    saveRDS(
      list(method = req$method, path = req$path,
           query = req$query_string, headers = req$headers),
      file.path(locals$log_dir, sprintf("%05d.rds", seen + 1L))
    )
    route <- locals$routes[[req$path]]
    if (is.null(route)) {
      return(res$set_status(404L)$send("no such route"))
    }
    res$set_status(if (is.null(route$status)) 200L else route$status)
    for (i in seq_along(route$headers)) {
      res$add_header(names(route$headers)[[i]], route$headers[[i]])
    }
    res$send(if (is.null(route$body)) "" else route$body)
  })
  # A busy machine can miss the few seconds the server's R session gets to
  # start, so a failed start is tried again, twice.
  process <- NULL
  for (attempt in 1:3) {
    process <- tryCatch(
      webfakes::local_app_process(app, .local_envir = env),
      error = function(e) if (attempt == 3L) stop(e) else NULL
    )
    if (!is.null(process)) break
  }
  list(
    url = function(path) process$url(path),
    authority = sprintf("127.0.0.1:%d", as.integer(process$get_port())),
    requests = function() {
      files <- sort(list.files(log_dir, full.names = TRUE), method = "radix")
      lapply(files, function(file) {
        req <- readRDS(file)
        names(req$headers) <- fake_ascii_lower(names(req$headers))
        req
      })
    }
  )
}
